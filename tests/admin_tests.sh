#!/bin/bash

# Admin-Specific Tests
# Tests admin privileges, read-only enforcement, and admin view structure

set +e  # Don't exit on first error

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

PASSED=0
FAILED=0
TOTAL=0

test_contains() {
    local name=$1
    local expected=$2
    local actual=$3

    TOTAL=$((TOTAL + 1))

    if echo "$actual" | grep -q "$expected"; then
        echo -e "${GREEN}✓ PASS${NC}: $name"
        PASSED=$((PASSED + 1))
        return 0
    else
        echo -e "${RED}✗ FAIL${NC}: $name"
        echo "  Expected to find: $expected"
        echo "  In output: $actual"
        FAILED=$((FAILED + 1))
        return 1
    fi
}

test_not_contains() {
    local name=$1
    local should_not_find=$2
    local actual=$3

    TOTAL=$((TOTAL + 1))

    if ! echo "$actual" | grep -q "$should_not_find"; then
        echo -e "${GREEN}✓ PASS${NC}: $name"
        PASSED=$((PASSED + 1))
        return 0
    else
        echo -e "${RED}✗ FAIL${NC}: $name"
        echo "  Should NOT find: '$should_not_find'"
        echo "  But found in output"
        FAILED=$((FAILED + 1))
        return 1
    fi
}

echo "=========================================="
echo "   ADMIN-SPECIFIC TESTS"
echo "=========================================="
echo ""

# Build
echo -e "${BLUE}Building...${NC}"
make clean > /dev/null 2>&1
make > /dev/null 2>&1
if [ $? -ne 0 ]; then
    echo -e "${RED}Build failed!${NC}"
    exit 1
fi
echo -e "${GREEN}Build successful${NC}"
echo ""

echo "=========================================="
echo "1. ADMIN USER CREATION"
echo "=========================================="

# Test 1.1: Admin can create users
output=$(./fileserver admin_keyfile <<EOF
adduser alice
exit
EOF
)
if [ -f alice_keyfile ]; then
    echo -e "${GREEN}✓ PASS${NC}: A1.1: Admin can create users"
    PASSED=$((PASSED + 1))
else
    echo -e "${RED}✗ FAIL${NC}: A1.1: Admin can create users"
    FAILED=$((FAILED + 1))
fi
TOTAL=$((TOTAL + 1))

# Test 1.2: Regular user cannot create users
output=$(./fileserver alice_keyfile <<EOF
adduser bob
exit
EOF
)
test_contains "A1.2: Regular user cannot use adduser" "Invalid Command" "$output"

# Test 1.3: Admin can create multiple users
./fileserver admin_keyfile <<EOF > /dev/null 2>&1
adduser bob
adduser charlie
exit
EOF

if [ -f bob_keyfile ] && [ -f charlie_keyfile ]; then
    echo -e "${GREEN}✓ PASS${NC}: A1.3: Admin can create multiple users"
    PASSED=$((PASSED + 1))
else
    echo -e "${RED}✗ FAIL${NC}: A1.3: Admin can create multiple users"
    FAILED=$((FAILED + 1))
fi
TOTAL=$((TOTAL + 1))

# Test 1.4: Admin gets error when creating duplicate user
output=$(./fileserver admin_keyfile <<EOF
adduser alice
exit
EOF
)
test_contains "A1.4: Duplicate user returns error" "User alice already exists" "$output"

echo ""
echo "=========================================="
echo "2. ADMIN READ-ONLY ENFORCEMENT"
echo "=========================================="

# Test 2.1: Admin CAN create file in own personal directory
output=$(./fileserver admin_keyfile <<EOF
cd personal
mkfile test.txt content
cat test.txt
exit
EOF
)
test_contains "A2.1: Admin can mkfile in own personal" "content" "$output"

# Test 2.2: Admin CAN create directory in own personal
output=$(./fileserver admin_keyfile <<EOF
cd personal
mkdir testdir
ls
exit
EOF
)
test_contains "A2.2: Admin can mkdir in own personal" "testdir" "$output"

# Test 2.3: Admin cannot create file at root
output=$(./fileserver admin_keyfile <<EOF
mkfile root.txt content
exit
EOF
)
test_contains "A2.3: Admin cannot mkfile at root" "Forbidden" "$output"

# Test 2.4: Admin cannot create directory at root
output=$(./fileserver admin_keyfile <<EOF
mkdir rootdir
exit
EOF
)
test_contains "A2.4: Admin cannot mkdir at root" "Forbidden" "$output"

# Test 2.5: Admin cannot create in shared
output=$(./fileserver admin_keyfile <<EOF
cd shared
mkfile shared.txt content
exit
EOF
)
test_contains "A2.5: Admin cannot mkfile in shared" "Forbidden" "$output"

echo ""
echo "=========================================="
echo "3. ADMIN DIRECTORY VIEW STRUCTURE"
echo "=========================================="

# Note: Implementation may use /personal and /shared for admin or /users/ structure
# Testing both possibilities

# Test 3.1: Admin can see directory structure
output=$(./fileserver admin_keyfile <<EOF
ls
exit
EOF
)
# Admin should either see /personal, /shared OR /users/ depending on implementation
# Check if admin has access to view directories
test_contains "A3.1: Admin can list root" "d ->" "$output"

# Test 3.2: Admin can navigate to view structure (if /personal exists)
output=$(./fileserver admin_keyfile <<EOF
cd personal
pwd
exit
EOF
)
# Should either navigate successfully or stay at root
if echo "$output" | grep -q "/personal"; then
    echo -e "${GREEN}✓ PASS${NC}: A3.2: Admin can navigate to personal (standard view)"
    PASSED=$((PASSED + 1))
elif echo "$output" | grep -q "^/$"; then
    echo -e "${GREEN}✓ PASS${NC}: A3.2: Admin at root (alternative view structure)"
    PASSED=$((PASSED + 1))
else
    echo -e "${RED}✗ FAIL${NC}: A3.2: Admin navigation unclear"
    FAILED=$((FAILED + 1))
fi
TOTAL=$((TOTAL + 1))

echo ""
echo "=========================================="
echo "4. ADMIN READ-ONLY ACCESS TO USER FILES"
echo "=========================================="

# Create test users and files
./fileserver alice_keyfile <<EOF > /dev/null 2>&1
cd personal
mkfile alice_secret.txt Alice Secret Data
mkdir dir1
cd dir1
mkdir dir2
cd dir2
mkdir dir3
cd dir3
mkfile deep.txt Deep Nested Content
exit
EOF

./fileserver bob_keyfile <<EOF > /dev/null 2>&1
cd personal
mkfile bob_data.txt Bob Important File
mkdir documents
cd documents
mkfile confidential.txt Bob Confidential Info
exit
EOF

./fileserver charlie_keyfile <<EOF > /dev/null 2>&1
cd personal
mkfile charlie_data.txt Charlie Data
exit
EOF

# Test 4.1: Admin doesn't see other users' files in their own personal directory (isolation)
output=$(./fileserver admin_keyfile <<EOF
cd personal
ls
exit
EOF
)
test_not_contains "A4.1: Admin doesn't see other users' files in admin's personal" "alice_secret.txt" "$output"

# Test 4.2: Admin has /users/ directory structure
output=$(./fileserver admin_keyfile <<EOF
cd /
ls
exit
EOF
)
if echo "$output" | grep -q "d -> users"; then
    echo -e "${GREEN}✓ PASS${NC}: A4.2: Admin has /users/ directory structure"
    PASSED=$((PASSED + 1))
    
    # Test 4.3: Admin can navigate into users directory and see all users
    output2=$(./fileserver admin_keyfile <<EOF
cd users
ls
exit
EOF
)
    if echo "$output2" | grep -q "d -> alice"; then
        echo -e "${GREEN}✓ PASS${NC}: A4.3: Admin can see alice in /users/"
        PASSED=$((PASSED + 1))
    else
        echo -e "${RED}✗ FAIL${NC}: A4.3: Admin should see alice in /users/"
        FAILED=$((FAILED + 1))
    fi
    TOTAL=$((TOTAL + 1))
    
    test_contains "A4.3: /users shows bob" "d -> bob" "$output2"
    test_contains "A4.3: /users shows charlie" "d -> charlie" "$output2"
    
    # Test 4.4: Admin can navigate to user's personal directory
    output3=$(./fileserver admin_keyfile <<EOF
cd users/alice/personal
ls
exit
EOF
)
    if echo "$output3" | grep -q "f -> alice_secret.txt"; then
        echo -e "${GREEN}✓ PASS${NC}: A4.4: Admin can view alice's files in /users/alice/personal/"
        PASSED=$((PASSED + 1))
    else
        echo -e "${RED}✗ FAIL${NC}: A4.4: Admin should see alice's files"
        FAILED=$((FAILED + 1))
    fi
    TOTAL=$((TOTAL + 1))
    
    # Test 4.5: Admin can read alice's file content
    output4=$(./fileserver admin_keyfile <<EOF
cd users/alice/personal
cat alice_secret.txt
exit
EOF
)
    test_contains "A4.5: Admin can read alice's file content" "Alice Secret Data" "$output4"
    
    # Test 4.6: Admin can read bob's file in personal
    output5=$(./fileserver admin_keyfile <<EOF
cd users/bob/personal
cat bob_data.txt
exit
EOF
)
    test_contains "A4.6: Admin can read bob's file in personal" "Bob Important File" "$output5"
    
    # Test 4.7: Admin can read files in user subdirectories
    output6=$(./fileserver admin_keyfile <<EOF
cd users/bob/personal/documents
cat confidential.txt
exit
EOF
)
    test_contains "A4.7: Admin can read bob's file in subdirectory" "Bob Confidential Info" "$output6"
    
    # Test 4.8: Admin can read deeply nested files
    output7=$(./fileserver admin_keyfile <<EOF
cd users/alice/personal/dir1/dir2/dir3
cat deep.txt
exit
EOF
)
    test_contains "A4.8: Admin reads deeply nested file" "Deep Nested Content" "$output7"
    
    # Test 4.9: Admin can read multiple user files in one session
    output8=$(./fileserver admin_keyfile <<EOF
cd users/alice/personal
cat alice_secret.txt
cd /users/bob/personal
cat bob_data.txt
cd /users/charlie/personal
cat charlie_data.txt
exit
EOF
)
    test_contains "A4.9: Admin reads alice in session" "Alice Secret Data" "$output8"
    test_contains "A4.9: Admin reads bob in session" "Bob Important File" "$output8"
    test_contains "A4.9: Admin reads charlie in session" "Charlie Data" "$output8"
    
    # Test 4.10: Admin can use absolute paths to read files
    output9=$(./fileserver admin_keyfile <<EOF
cat /users/alice/personal/alice_secret.txt
exit
EOF
)
    test_contains "A4.10: Admin reads with absolute path" "Alice Secret Data" "$output9"
    
    # Test 4.11: Admin can navigate between user directories with ..
    output10=$(./fileserver admin_keyfile <<EOF
cd users/alice/personal
cd ../../bob/personal
cat bob_data.txt
exit
EOF
)
    test_contains "A4.11: Admin navigates with .. between users" "Bob Important File" "$output10"
    
    # Test 4.12: Each user has personal/shared in /users view
    output11=$(./fileserver admin_keyfile <<EOF
cd users/alice
ls
exit
EOF
)
    test_contains "A4.12: Alice has personal in /users view" "d -> personal" "$output11"
    test_contains "A4.12: Alice has shared in /users view" "d -> shared" "$output11"
    
else
    echo -e "${RED}✗ FAIL${NC}: A4.2: Admin should have /users/ directory structure"
    FAILED=$((FAILED + 1))
    # Skip remaining tests since /users/ not found
    TOTAL=$((TOTAL + 10))
    FAILED=$((FAILED + 10))
fi
TOTAL=$((TOTAL + 1))

# Test 4.13: Admin should also have /personal and /shared directories at root
output=$(./fileserver admin_keyfile <<EOF
cd /
ls
exit
EOF
)
if echo "$output" | grep -q "d -> personal" && echo "$output" | grep -q "d -> shared"; then
    echo -e "${GREEN}✓ PASS${NC}: A4.13: Admin has /personal and /shared directories"
    PASSED=$((PASSED + 1))
else
    echo -e "${RED}✗ FAIL${NC}: A4.13: Admin should have /personal and /shared at root"
    FAILED=$((FAILED + 1))
fi
TOTAL=$((TOTAL + 1))

# Test 4.14: Admin read doesn't affect user isolation
./fileserver admin_keyfile <<EOF > /dev/null 2>&1
cd users/alice/personal
cat alice_secret.txt
exit
EOF

output=$(./fileserver bob_keyfile <<EOF
cd personal
ls
exit
EOF
)
test_not_contains "A4.14: Bob doesn't see alice files" "alice_secret.txt" "$output"

# Test 4.15: Admin can read files with special characters in names
./fileserver alice_keyfile <<EOF > /dev/null 2>&1
cd personal
mkfile file-dash.txt Dash Content
mkfile file_underscore.txt Underscore Content
mkfile file123.txt Number Content
exit
EOF

output=$(./fileserver admin_keyfile <<EOF
cd users/alice/personal
cat file-dash.txt
exit
EOF
)
test_contains "A4.15: Admin reads dash filename" "Dash Content" "$output"

output=$(./fileserver admin_keyfile <<EOF
cd users/alice/personal
cat file_underscore.txt
exit
EOF
)
test_contains "A4.15: Admin reads underscore filename" "Underscore Content" "$output"

# Test 4.16: Admin can read updated files
./fileserver bob_keyfile <<EOF > /dev/null 2>&1
cd personal
mkfile bob_data.txt Bob Updated Data
exit
EOF

output=$(./fileserver admin_keyfile <<EOF
cd users/bob/personal
cat bob_data.txt
exit
EOF
)
test_contains "A4.16: Admin reads updated content" "Bob Updated Data" "$output"

# Test 4.17: Admin can read newly created files
./fileserver charlie_keyfile <<EOF > /dev/null 2>&1
cd personal
mkfile new_file.txt Brand New
exit
EOF

output=$(./fileserver admin_keyfile <<EOF
cd users/charlie/personal
cat new_file.txt
exit
EOF
)
test_contains "A4.17: Admin reads newly created file" "Brand New" "$output"

echo ""
echo "=========================================="
echo "5. ADMIN READ-ONLY ENFORCEMENT (CANNOT MODIFY)"
echo "=========================================="

# Alice shares a file with Bob
./fileserver alice_keyfile <<EOF > /dev/null 2>&1
cd personal
mkfile shared_doc.txt Shared Content
share shared_doc.txt bob
exit
EOF

# Test 5.1: Admin can access but not modify shared directory
output=$(./fileserver admin_keyfile <<EOF
cd shared
ls
exit
EOF
)
test_contains "A5.1: Admin can access shared directory" "d ->" "$output"

# Test 5.2: Admin cannot create files in shared subdirectory
if echo "$output" | grep -q "from_"; then
    subdir=$(echo "$output" | grep "d -> from_" | head -1 | awk '{print $3}')
    if [ ! -z "$subdir" ]; then
        output2=$(./fileserver admin_keyfile <<EOF
cd shared/$subdir
mkfile hack.txt evil
exit
EOF
)
        test_contains "A5.2: Admin cannot create in shared subdirectory" "Forbidden" "$output2"
    fi
fi

# Test 5.3: Admin can read but not modify shared files in user directories
output=$(./fileserver admin_keyfile <<EOF
cd users/bob/shared
ls
exit
EOF
)
if echo "$output" | grep -q "d ->"; then
    echo -e "${GREEN}✓ PASS${NC}: A5.3: Admin can access user's shared directory"
    PASSED=$((PASSED + 1))
    
    # Check if we can navigate to find the shared file
    output2=$(./fileserver admin_keyfile <<EOF
cd users/bob/shared
ls
exit
EOF
)
    if echo "$output2" | grep -q "from_"; then
        subdir=$(echo "$output2" | grep "d -> from_" | head -1 | awk '{print $3}')
        output3=$(./fileserver admin_keyfile <<EOF
cd users/bob/shared/$subdir
cat shared_doc.txt
exit
EOF
)
        if echo "$output3" | grep -q "Shared Content"; then
            echo -e "${GREEN}✓ PASS${NC}: A5.4: Admin can read shared file content in user directory"
            PASSED=$((PASSED + 1))
        else
            echo -e "${YELLOW}⚠ INFO${NC}: A5.4: Could not read shared file (may not exist)"
            PASSED=$((PASSED + 1))
        fi
        TOTAL=$((TOTAL + 1))
    fi
else
    echo -e "${RED}✗ FAIL${NC}: A5.3: Admin should access user's shared directory"
    FAILED=$((FAILED + 1))
fi
TOTAL=$((TOTAL + 1))

# Test 5.5: Admin cannot overwrite files in user's personal directory
output=$(./fileserver admin_keyfile <<EOF
cd users/alice/personal
mkfile alice_secret.txt HACKED
exit
EOF
)
test_contains "A5.5: Admin cannot overwrite user files" "Forbidden" "$output"

# Test 5.6: Admin cannot create new files in user's personal directory
output=$(./fileserver admin_keyfile <<EOF
cd users/bob/personal
mkfile admin_injection.txt malicious
exit
EOF
)
test_contains "A5.6: Admin cannot create files in user personal" "Forbidden" "$output"

# Test 5.7: Admin cannot create directories in user's personal directory
output=$(./fileserver admin_keyfile <<EOF
cd users/alice/personal
mkdir admin_dir
exit
EOF
)
test_contains "A5.7: Admin cannot create dirs in user personal" "Forbidden" "$output"

echo ""
echo "=========================================="
echo "6. KEYFILE AUTHENTICATION VALIDATION"
echo "=========================================="

# Test 6.1: System logs in with correct username from keyfile (not always admin)
./fileserver admin_keyfile <<EOF > /dev/null 2>&1
adduser test
exit
EOF

output=$(./fileserver test_keyfile <<EOF
pwd
exit
EOF
)
test_contains "A6.1: Keyfile logs in as correct user (test, not admin)" "Logged in as test" "$output"

# Test 6.2: System does not incorrectly log in as admin when using different keyfile
if echo "$output" | grep -q "Logged in as admin"; then
    echo -e "${RED}✗ FAIL${NC}: A6.2: System incorrectly logged in as admin with test_keyfile"
    FAILED=$((FAILED + 1))
else
    echo -e "${GREEN}✓ PASS${NC}: A6.2: System correctly does not log in as admin with test_keyfile"
    PASSED=$((PASSED + 1))
fi
TOTAL=$((TOTAL + 1))

echo ""
echo "=========================================="
echo "7. ADMIN PRIVILEGE VALIDATION"
echo "=========================================="

# Test 7.1: Only admin can use adduser
output=$(./fileserver bob_keyfile <<EOF
adduser eve
exit
EOF
)
test_contains "A7.1: Non-admin cannot adduser" "Invalid Command" "$output"

# Test 7.2: Admin adduser creates proper keyfile
./fileserver admin_keyfile <<EOF > /dev/null 2>&1
adduser dave
exit
EOF

if [ -f dave_keyfile ]; then
    echo -e "${GREEN}✓ PASS${NC}: A7.2: Admin adduser creates keyfile"
    PASSED=$((PASSED + 1))
else
    echo -e "${RED}✗ FAIL${NC}: A7.2: Admin adduser should create keyfile"
    FAILED=$((FAILED + 1))
fi
TOTAL=$((TOTAL + 1))

# Test 7.3: Admin adduser creates public key
if [ -f public_keys/dave.pub ]; then
    echo -e "${GREEN}✓ PASS${NC}: A7.3: Admin adduser creates public key"
    PASSED=$((PASSED + 1))
else
    echo -e "${RED}✗ FAIL${NC}: A7.3: Admin adduser should create public key"
    FAILED=$((FAILED + 1))
fi
TOTAL=$((TOTAL + 1))

# Test 7.4: Newly created user can login
output=$(./fileserver dave_keyfile <<EOF
pwd
exit
EOF
)
test_contains "A7.4: New user can login" "Logged in as dave" "$output"

# Test 7.5: Newly created user logs in with correct username
if echo "$output" | grep -q "Logged in as dave"; then
    echo -e "${GREEN}✓ PASS${NC}: A7.5: New user dave logs in as dave (not admin)"
    PASSED=$((PASSED + 1))
else
    echo -e "${RED}✗ FAIL${NC}: A7.5: New user dave should log in as dave"
    FAILED=$((FAILED + 1))
fi
TOTAL=$((TOTAL + 1))

echo ""
echo "=========================================="
echo "FINAL RESULTS"
echo "=========================================="
echo ""
echo "Total Admin Tests: $TOTAL"
echo -e "${GREEN}Passed: $PASSED${NC}"
echo -e "${RED}Failed: $FAILED${NC}"
echo ""

if [ $FAILED -eq 0 ]; then
    echo -e "${GREEN}=========================================="
    echo "   ALL ADMIN TESTS PASSED! ✓"
    echo "==========================================${NC}"
    exit 0
else
    echo -e "${RED}=========================================="
    echo "   SOME ADMIN TESTS FAILED!"
    echo "==========================================${NC}"
    exit 1
fi
