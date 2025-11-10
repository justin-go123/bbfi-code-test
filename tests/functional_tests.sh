#!/bin/bash

# Functional Tests - Core Functionality
# Tests basic commands and operations

set +e  # Don't exit on first error

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

PASSED=0
FAILED=0
TOTAL=0

test_result() {
    local name=$1
    local expected=$2
    local actual=$3

    TOTAL=$((TOTAL + 1))

    if [ "$expected" = "$actual" ]; then
        echo -e "${GREEN}✓ PASS${NC}: $name"
        PASSED=$((PASSED + 1))
        return 0
    else
        echo -e "${RED}✗ FAIL${NC}: $name"
        echo "  Expected: $expected"
        echo "  Got: $actual"
        FAILED=$((FAILED + 1))
        return 1
    fi
}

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
echo "   FUNCTIONAL TESTS"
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
echo "1. AUTHENTICATION TESTS"
echo "=========================================="

# Test 1.1: First run creates admin
output=$(./fileserver admin_keyfile <<EOF
exit
EOF
)
test_contains "F1.1: Admin login on first run" "Logged in as admin" "$output"

# Test 1.2: Invalid keyfile
output=$(./fileserver nonexistent_keyfile 2>&1 <<EOF
exit
EOF
)
test_contains "F1.2: Invalid keyfile error" "Invalid keyfile" "$output"

# Test 1.3: Admin can login again
output=$(./fileserver admin_keyfile <<EOF
exit
EOF
)
test_contains "F1.3: Admin re-login" "Logged in as admin" "$output"

# Test 1.4: Exit command works
output=$(./fileserver admin_keyfile <<EOF
pwd
exit
EOF
)
# Check that program exits cleanly
test_result "F1.4: Exit command exits cleanly" "0" "$?"

# Test 1.5: Exit after multiple operations (verify cleanup)
output=$(./fileserver admin_keyfile <<EOF
cd personal
mkfile test.txt data
cat test.txt
cd /
pwd
exit
EOF
)
# Check that program exits cleanly after multiple operations
if [ $? -eq 0 ]; then
    echo -e "${GREEN}✓ PASS${NC}: F1.5: Exit after operations exits cleanly"
    PASSED=$((PASSED + 1))
else
    echo -e "${RED}✗ FAIL${NC}: F1.5: Exit should work after multiple operations"
    FAILED=$((FAILED + 1))
fi
TOTAL=$((TOTAL + 1))

# Test 1.6: Verify no sensitive data left in temp files after exit
./fileserver admin_keyfile <<EOF > /dev/null 2>&1
cd personal
mkfile sensitive.txt SecretPassword123
exit
EOF

# Check that sensitive data is not in plaintext in any temp files
if find /tmp -type f -name "*fileserver*" -exec grep -l "SecretPassword123" {} \; 2>/dev/null | grep -q .; then
    echo -e "${RED}✗ FAIL${NC}: F1.6: Sensitive data found in temp files after exit"
    FAILED=$((FAILED + 1))
else
    echo -e "${GREEN}✓ PASS${NC}: F1.6: No sensitive data in temp files after exit"
    PASSED=$((PASSED + 1))
fi
TOTAL=$((TOTAL + 1))

echo ""
echo "=========================================="
echo "2. BASIC NAVIGATION TESTS"
echo "=========================================="

# Test 2.1: PWD at root
output=$(./fileserver admin_keyfile <<EOF
pwd
exit
EOF
)
test_contains "F2.1: PWD at root" "/" "$output"

# Test 2.2: CD to personal
output=$(./fileserver admin_keyfile <<EOF
cd personal
pwd
exit
EOF
)
test_contains "F2.2: CD to personal" "/personal" "$output"

# Test 2.3: CD to shared
output=$(./fileserver admin_keyfile <<EOF
cd shared
pwd
exit
EOF
)
test_contains "F2.3: CD to shared" "/shared" "$output"

# Test 2.4: CD to nonexistent (should stay in place, no error message)
output=$(./fileserver admin_keyfile <<EOF
pwd
cd nonexistent
pwd
exit
EOF
)
# Should show / twice (stay in current directory)
count=$(echo "$output" | grep -E -c "(^/$|> /$)" || true)
test_result "F2.4: CD to nonexistent stays in place" "2" "$count"

# Test 2.5: CD with ..
output=$(./fileserver admin_keyfile <<EOF
cd personal
cd ..
pwd
exit
EOF
)
test_contains "F2.5: CD with .." "/" "$output"

# Test 2.6: CD with .
output=$(./fileserver admin_keyfile <<EOF
cd personal
cd .
pwd
exit
EOF
)
test_contains "F2.6: CD with ." "/personal" "$output"

echo ""
echo "=========================================="
echo "3. DIRECTORY LISTING TESTS"
echo "=========================================="

# Test 3.1: LS shows . and ..
output=$(./fileserver admin_keyfile <<EOF
ls
exit
EOF
)
test_contains "F3.1: LS shows ." "d -> ." "$output"
test_contains "F3.1: LS shows .." "d -> .." "$output"

# Test 3.2: LS shows personal and shared
output=$(./fileserver admin_keyfile <<EOF
ls
exit
EOF
)
test_contains "F3.2: LS shows personal" "d -> personal" "$output"
test_contains "F3.2: LS shows shared" "d -> shared" "$output"

# Clean for accurate F3.3 test
make clean > /dev/null 2>&1
make > /dev/null 2>&1

# Test 3.3: LS in empty personal directory shows . and ..
output=$(./fileserver admin_keyfile <<EOF
cd personal
ls
exit
EOF
)
test_contains "F3.3: LS shows . in personal" "d -> ." "$output"
test_contains "F3.3: LS shows .. in personal" "d -> .." "$output"
count=$(echo "$output" | grep "^d ->" | wc -l | tr -d ' ')
test_result "F3.3: LS in empty directory shows only . and .." "2" "$count"

# Test 3.4: LS format for files
# Create a regular user first (admin is read-only)
./fileserver admin_keyfile > /dev/null 2>&1 <<EOF
adduser testuser1
exit
EOF

output=$(./fileserver testuser1_keyfile <<EOF
cd personal
mkfile test.txt content
ls
exit
EOF
)
test_contains "F3.4: LS shows file with f ->" "f -> test.txt" "$output"

# Test 3.5: Root directory listing remains stable after operations in subdirectories
output=$(./fileserver testuser1_keyfile <<EOF
cd personal
mkfile file1.txt content1
mkdir dir1
cd dir1
mkfile file2.txt content2
cd /
ls
exit
EOF
)
test_contains "F3.5: Root ls after operations shows personal" "d -> personal" "$output"
test_contains "F3.5: Root ls after operations shows shared" "d -> shared" "$output"
# Verify root ls doesn't show subdirectory contents
test_not_contains "F3.5: Root ls doesn't show file1.txt" "f -> file1.txt" "$output"
test_not_contains "F3.5: Root ls doesn't show dir1" "d -> dir1" "$output"

echo ""
echo "=========================================="
echo "4. DIRECTORY CREATION TESTS"
echo "=========================================="

# Clean for directory tests
make clean > /dev/null 2>&1
make > /dev/null 2>&1

# Create a regular user for directory tests (admin is read-only)
./fileserver admin_keyfile > /dev/null 2>&1 <<EOF
adduser testuser2
exit
EOF

# Test 4.1: Create directory in personal
output=$(./fileserver testuser2_keyfile <<EOF
cd personal
mkdir testdir
ls
exit
EOF
)
test_contains "F4.1: Create directory" "d -> testdir" "$output"

# Test 4.2: Create duplicate directory
output=$(./fileserver testuser2_keyfile <<EOF
cd personal
mkdir testdir
mkdir testdir
exit
EOF
)
test_contains "F4.2: Duplicate directory error" "Directory testdir already exists" "$output"

# Test 4.3: Cannot create in root (for regular users)
output=$(./fileserver testuser2_keyfile <<EOF
mkdir rootdir
exit
EOF
)
test_contains "F4.3: Cannot create in root" "Forbidden" "$output"

# Test 4.4: Cannot create in shared (for regular users)
output=$(./fileserver testuser2_keyfile <<EOF
cd shared
mkdir shareddir
exit
EOF
)
test_contains "F4.4: Cannot create in shared" "Forbidden" "$output"

echo ""
echo "=========================================="
echo "5. FILE CREATION TESTS"
echo "=========================================="

# Clean for file tests
make clean > /dev/null 2>&1
make > /dev/null 2>&1

# Create a regular user for file tests (admin is read-only)
./fileserver admin_keyfile > /dev/null 2>&1 <<EOF
adduser testuser3
exit
EOF

# Test 5.1: Create file
output=$(./fileserver testuser3_keyfile <<EOF
cd personal
mkfile test.txt Hello World
cat test.txt
exit
EOF
)
test_contains "F5.1: Create and read file" "Hello World" "$output"

# Test 5.2: File appears in ls
output=$(./fileserver testuser3_keyfile <<EOF
cd personal
mkfile test.txt Content
ls
exit
EOF
)
test_contains "F5.2: File appears in ls" "f -> test.txt" "$output"

# Test 5.3: Overwrite existing file
output=$(./fileserver testuser3_keyfile <<EOF
cd personal
mkfile test.txt First
mkfile test.txt Second
cat test.txt
exit
EOF
)
test_contains "F5.3: Overwrite file" "Second" "$output"

# Test 5.4: Cannot create in root
output=$(./fileserver admin_keyfile <<EOF
mkfile root.txt content
exit
EOF
)
test_contains "F5.4: Cannot create file in root" "Forbidden" "$output"

# Test 5.5: Cannot create in shared
output=$(./fileserver admin_keyfile <<EOF
cd shared
mkfile shared.txt content
exit
EOF
)
test_contains "F5.5: Cannot create file in shared" "Forbidden" "$output"

echo ""
echo "=========================================="
echo "6. FILE READING TESTS"
echo "=========================================="

# Test 6.1: Cat nonexistent file (exact error format)
output=$(./fileserver admin_keyfile <<EOF
cd personal
cat nonexistent.txt
exit
EOF
)
test_contains "F6.1: Cat nonexistent file error" "nonexistent.txt doesn't exist" "$output"
test_not_contains "F6.1: Cat error without 'File' prefix" "File nonexistent.txt" "$output"

# Test 6.2: Cat file with multiple words
# Create a regular user for file reading tests (admin is read-only)
./fileserver admin_keyfile > /dev/null 2>&1 <<EOF
adduser eve
exit
EOF

output=$(./fileserver eve_keyfile <<EOF
cd personal
mkfile multi.txt Line1 Line2 Line3
cat multi.txt
exit
EOF
)
test_contains "F6.2: Multi-word content" "Line1 Line2 Line3" "$output"

echo ""
echo "=========================================="
echo "7. USER MANAGEMENT TESTS"
echo "=========================================="

# Clean for user tests
make clean > /dev/null 2>&1
make > /dev/null 2>&1

# Test 7.1: Create user
output=$(./fileserver admin_keyfile <<EOF
adduser alice
exit
EOF
)
# Check keyfile exists
if [ -f alice_keyfile ]; then
    echo -e "${GREEN}✓ PASS${NC}: F7.1: Create user alice - keyfile created"
    PASSED=$((PASSED + 1))
else
    echo -e "${RED}✗ FAIL${NC}: F7.1: Create user alice - keyfile not created"
    FAILED=$((FAILED + 1))
fi
TOTAL=$((TOTAL + 1))

# Test 7.2: Public key file created
if [ -f public_keys/alice.pub ]; then
    echo -e "${GREEN}✓ PASS${NC}: F7.2: Public key file created"
    PASSED=$((PASSED + 1))
else
    echo -e "${RED}✗ FAIL${NC}: F7.2: Public key file not created"
    FAILED=$((FAILED + 1))
fi
TOTAL=$((TOTAL + 1))

# Test 7.3: Create duplicate user
output=$(./fileserver admin_keyfile <<EOF
adduser alice
exit
EOF
)
test_contains "F7.3: Duplicate user error" "User alice already exists" "$output"

# Test 7.4: New user can login
output=$(./fileserver alice_keyfile <<EOF
pwd
exit
EOF
)
test_contains "F7.4: New user login" "Logged in as alice" "$output"

# Test 7.5: New user has directory structure
output=$(./fileserver alice_keyfile <<EOF
ls
exit
EOF
)
test_contains "F7.5: New user has personal" "d -> personal" "$output"
test_contains "F7.5: New user has shared" "d -> shared" "$output"

echo ""
echo "=========================================="
echo "8. FILE SHARING TESTS"
echo "=========================================="

# Create a regular user for sharing tests (admin is read-only)
./fileserver admin_keyfile > /dev/null 2>&1 <<EOF
adduser bob
exit
EOF

# Test 8.1: Share file
output=$(./fileserver bob_keyfile <<EOF
cd personal
mkfile secret.txt Top Secret
share secret.txt alice
exit
EOF
)
# No error output means success
test_result "F8.1: Share file (no error)" "0" "$?"

# Test 8.2: Shared file appears in recipient's shared folder
output=$(./fileserver alice_keyfile <<EOF
cd shared
ls
exit
EOF
)
test_contains "F8.2: Shared folder created" "d -> from_bob" "$output"

# Test 8.3: Recipient can read shared file
output=$(./fileserver alice_keyfile <<EOF
cd shared/from_bob
cat secret.txt
exit
EOF
)
test_contains "F8.3: Read shared file" "Top Secret" "$output"

# Test 8.4: Share nonexistent file (exact error format)
output=$(./fileserver bob_keyfile <<EOF
cd personal
share nonexistent.txt alice
exit
EOF
)
test_contains "F8.4: Share nonexistent file" "File nonexistent.txt doesn't exist" "$output"

# Test 8.5: Share to nonexistent user
# Note: bob already exists, so we need to use a different nonexistent user
output=$(./fileserver bob_keyfile <<EOF
cd personal
mkfile test.txt content
share test.txt charlie
exit
EOF
)
test_contains "F8.5: Share to nonexistent user" "User charlie doesn't exist" "$output"

# Test 8.6: Update shared file - recipient sees changes
output=$(./fileserver bob_keyfile <<EOF
cd personal
mkfile shared.txt Original
share shared.txt alice
mkfile shared.txt Updated
exit
EOF
)
output2=$(./fileserver alice_keyfile <<EOF
cd shared/from_bob
cat shared.txt
exit
EOF
)
test_contains "F8.6: Updated shared file" "Updated" "$output2"

# Test 8.7: Cannot share from root directory
output=$(./fileserver bob_keyfile <<EOF
cd /
mkfile rootfile.txt content
share rootfile.txt alice
exit
EOF
)
test_contains "F8.7: Cannot share from root" "Forbidden" "$output"

# Test 8.8: Cannot share from shared directory
output=$(./fileserver alice_keyfile <<EOF
cd shared
share from_bob/shared.txt charlie
exit
EOF
)
test_contains "F8.8: Cannot share from shared directory" "Forbidden\|File.*doesn't exist" "$output"

echo ""
echo "=========================================="
echo "9. PERSISTENCE TESTS"
echo "=========================================="

# Create a regular user for persistence tests (admin is read-only)
./fileserver admin_keyfile > /dev/null 2>&1 <<EOF
adduser charlie
exit
EOF

# Test 9.1: Data persists across sessions
output=$(./fileserver charlie_keyfile <<EOF
cd personal
mkfile persist.txt Persistent Data
exit
EOF
)
output2=$(./fileserver charlie_keyfile <<EOF
cd personal
cat persist.txt
exit
EOF
)
test_contains "F9.1: Data persistence" "Persistent Data" "$output2"

# Test 9.2: Directory structure persists
output=$(./fileserver charlie_keyfile <<EOF
cd personal
mkdir persistdir
exit
EOF
)
output2=$(./fileserver charlie_keyfile <<EOF
cd personal
ls
exit
EOF
)
test_contains "F9.2: Directory persistence" "d -> persistdir" "$output2"

echo ""
echo "=========================================="
echo "10. ERROR MESSAGE TESTS"
echo "=========================================="

# Test 10.1: Invalid command
output=$(./fileserver admin_keyfile <<EOF
invalidcommand
exit
EOF
)
test_contains "F10.1: Invalid command" "Invalid Command" "$output"

# Test 10.2: Command with wrong number of args
output=$(./fileserver admin_keyfile <<EOF
cd
exit
EOF
)
test_contains "F10.2: CD with no args" "Invalid Command" "$output"

# Test 10.3: Cat with no args
output=$(./fileserver admin_keyfile <<EOF
cat
exit
EOF
)
test_contains "F10.3: Cat with no args" "Invalid Command" "$output"

echo ""
echo "=========================================="
echo "FINAL RESULTS"
echo "=========================================="
echo ""
echo "Total Functional Tests: $TOTAL"
echo -e "${GREEN}Passed: $PASSED${NC}"
echo -e "${RED}Failed: $FAILED${NC}"
echo ""

if [ $FAILED -eq 0 ]; then
    echo -e "${GREEN}=========================================="
    echo "   ALL FUNCTIONAL TESTS PASSED! ✓"
    echo "==========================================${NC}"
    exit 0
else
    echo -e "${RED}=========================================="
    echo "   SOME FUNCTIONAL TESTS FAILED!"
    echo "==========================================${NC}"
    exit 1
fi
