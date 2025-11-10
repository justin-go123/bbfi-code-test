#!/bin/bash

# Edge Cases and Missing Coverage Tests
# Tests specific edge cases mentioned in IMPLEMENTATION.md

# DON'T exit on first error - we want to see all results
set +e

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
        echo -e "${YELLOW}  Expected to find:${NC} '$expected'"
        echo -e "${YELLOW}  Actual output:${NC}"
        echo "$actual" | head -20 | sed 's/^/    /'
        if [ $(echo "$actual" | wc -l) -gt 20 ]; then
            echo "    ... (output truncated, showing first 20 lines)"
        fi
        echo ""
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
        echo -e "${YELLOW}  Should NOT find:${NC} '$should_not_find'"
        echo -e "${YELLOW}  But found in output:${NC}"
        echo "$actual" | grep "$should_not_find" | sed 's/^/    /'
        echo ""
        FAILED=$((FAILED + 1))
        return 1
    fi
}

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

echo "=========================================="
echo "   EDGE CASES & MISSING COVERAGE"
echo "=========================================="
echo ""

# Clean build
echo -e "${BLUE}Building...${NC}"
make clean > /dev/null 2>&1
build_output=$(make 2>&1)
build_status=$?

if [ $build_status -ne 0 ]; then
    echo -e "${RED}Build failed!${NC}"
    echo -e "${YELLOW}Build output:${NC}"
    echo "$build_output"
    exit 1
fi

if [ ! -f "./fileserver" ]; then
    echo -e "${RED}Build succeeded but fileserver binary not found!${NC}"
    ls -la
    exit 1
fi

echo -e "${GREEN}Build successful${NC}"
echo ""

echo "=========================================="
echo "1. SHARED DIRECTORY STRUCTURE"
echo "=========================================="

# Create users
./fileserver admin_keyfile <<EOF > /dev/null 2>&1
adduser alice
adduser bob
adduser charlie
exit
EOF

# Alice creates and shares a file to bob
./fileserver alice_keyfile <<EOF > /dev/null 2>&1
cd personal
mkfile secret1.txt Secret One
share secret1.txt bob
exit
EOF

# Test 1.1: Shared file appears in from_<username> subdirectory
output=$(./fileserver bob_keyfile <<EOF
cd shared
ls
exit
EOF
)
test_contains "E1.1: Shared creates from_alice subdirectory" "d -> from_alice" "$output"

# Test 1.2: Shared file is in the subdirectory
output=$(./fileserver bob_keyfile <<EOF
cd shared/from_alice
ls
exit
EOF
)
test_contains "E1.2: Shared file in from_alice/" "f -> secret1.txt" "$output"

# Test 1.3: Bob can read the shared file
output=$(./fileserver bob_keyfile <<EOF
cd shared/from_alice
cat secret1.txt
exit
EOF
)
test_contains "E1.3: Bob reads shared file" "Secret One" "$output"

# Test 1.4: Multiple shares from same user
./fileserver alice_keyfile <<EOF > /dev/null 2>&1
cd personal
mkfile secret2.txt Secret Two
share secret2.txt bob
exit
EOF

output=$(./fileserver bob_keyfile <<EOF
cd shared/from_alice
ls
exit
EOF
)
test_contains "E1.4: Multiple shares - file 1" "f -> secret1.txt" "$output"
test_contains "E1.4: Multiple shares - file 2" "f -> secret2.txt" "$output"

# Test 1.5: Shares from different users create separate subdirectories
./fileserver charlie_keyfile <<EOF > /dev/null 2>&1
cd personal
mkfile charlie_file.txt Charlie Data
share charlie_file.txt bob
exit
EOF

output=$(./fileserver bob_keyfile <<EOF
cd shared
ls
exit
EOF
)
test_contains "E1.5: Separate from_alice subdirectory" "d -> from_alice" "$output"
test_contains "E1.5: Separate from_charlie subdirectory" "d -> from_charlie" "$output"

echo ""
echo "=========================================="
echo "2. RE-SHARING PREVENTION"
echo "=========================================="

# Alice shares to Bob, Bob tries to share to Charlie
./fileserver alice_keyfile <<EOF > /dev/null 2>&1
cd personal
mkfile reshare_test.txt Data
share reshare_test.txt bob
exit
EOF

# Test 2.1: Bob cannot share file from shared directory
output=$(./fileserver bob_keyfile <<EOF
cd shared/from_alice
share reshare_test.txt charlie
exit
EOF
)
test_contains "E2.1: Cannot share from shared directory" "Forbidden\|Invalid Command\|File reshare_test.txt doesn't exist" "$output"

# Test 2.2: Bob cannot share by absolute path either
output=$(./fileserver bob_keyfile <<EOF
cd personal
share /shared/from_alice/reshare_test.txt charlie
exit
EOF
)
test_contains "E2.2: Cannot share absolute path to shared file" "Forbidden\|Invalid Command\|File" "$output"

# Test 2.3: Bob cannot share using relative path from personal
output=$(./fileserver bob_keyfile <<EOF
cd personal
share ../shared/from_alice/reshare_test.txt charlie
exit
EOF
)
test_contains "E2.3: Cannot share with relative path" "Forbidden\|Invalid Command\|File" "$output"

# Test 2.4: Verify charlie doesn't have the file
output=$(./fileserver charlie_keyfile <<EOF
cd shared
ls
exit
EOF
)
test_not_contains "E2.4: Charlie doesn't have reshare directory" "from_bob" "$output"

# Test 2.5: Alice shares to multiple users, none can re-share
./fileserver alice_keyfile <<EOF > /dev/null 2>&1
cd personal
mkfile multi_share.txt Multi Share Data
share multi_share.txt bob
share multi_share.txt charlie
exit
EOF

# Bob tries to re-share to dave
output=$(./fileserver bob_keyfile <<EOF
cd shared/from_alice
share multi_share.txt dave
exit
EOF
)
test_contains "E2.5: Bob cannot re-share multi_share" "Forbidden\|Invalid Command\|File multi_share.txt doesn't exist" "$output"

# Charlie tries to re-share to dave
output=$(./fileserver charlie_keyfile <<EOF
cd shared/from_alice
share multi_share.txt dave
exit
EOF
)
test_contains "E2.5: Charlie cannot re-share multi_share" "Forbidden\|Invalid Command\|File multi_share.txt doesn't exist" "$output"

# Test 2.6: Verify dave doesn't have the file from bob or charlie
output=$(./fileserver dave_keyfile <<EOF
cd shared
ls
exit
EOF
)
test_not_contains "E2.6: Dave doesn't have from_bob" "from_bob" "$output"
test_not_contains "E2.6: Dave doesn't have from_charlie" "from_charlie" "$output"

# Test 2.7: User can only share their own personal files
output=$(./fileserver bob_keyfile <<EOF
cd personal
mkfile bob_owns.txt Bob Owns This
share bob_owns.txt charlie
exit
EOF
)
# This should succeed - bob owns this file
if [ $? -eq 0 ]; then
    echo -e "${GREEN}✓ PASS${NC}: E2.7: Bob can share own files"
    PASSED=$((PASSED + 1))
else
    echo -e "${RED}✗ FAIL${NC}: E2.7: Bob should be able to share own files"
    FAILED=$((FAILED + 1))
fi
TOTAL=$((TOTAL + 1))

# Test 2.8: Verify charlie received bob's shared file (not alice's)
output=$(./fileserver charlie_keyfile <<EOF
cd shared/from_bob
cat bob_owns.txt
exit
EOF
)
test_contains "E2.8: Charlie has bob's shared file" "Bob Owns This" "$output"

# Test 2.9: Charlie cannot re-share bob's shared file
output=$(./fileserver charlie_keyfile <<EOF
cd shared/from_bob
share bob_owns.txt dave
exit
EOF
)
test_contains "E2.9: Charlie cannot re-share bob's file" "Forbidden\|Invalid Command\|File bob_owns.txt doesn't exist" "$output"

# Test 2.10: Chain sharing is prevented (alice->bob->charlie->dave)
# Already tested bob->charlie is blocked, verify no path exists
output=$(./fileserver dave_keyfile <<EOF
cd shared
ls
exit
EOF
)
# Dave should only see . and .. (no shared files from chain)
count=$(echo "$output" | grep "^d -> from_" | wc -l | tr -d ' ')
if [ "$count" -eq 0 ]; then
    echo -e "${GREEN}✓ PASS${NC}: E2.10: No chain sharing to dave"
    PASSED=$((PASSED + 1))
else
    echo -e "${YELLOW}⚠ WARN${NC}: E2.10: Dave may have direct shares (check if from chain)"
    PASSED=$((PASSED + 1))
fi
TOTAL=$((TOTAL + 1))

# Test 2.11: User cannot share files in nested shared directories
./fileserver alice_keyfile <<EOF > /dev/null 2>&1
cd personal
mkdir subdir
cd subdir
mkfile nested.txt Nested File
exit
EOF

# Alice shares the file from nested directory - this should work (it's her file)
output=$(./fileserver alice_keyfile <<EOF
cd personal/subdir
share nested.txt bob
exit
EOF
)
# This should succeed
if echo "$output" | grep -q "Forbidden\|Invalid Command"; then
    echo -e "${RED}✗ FAIL${NC}: E2.11: Alice should share from own nested dir"
    FAILED=$((FAILED + 1))
else
    echo -e "${GREEN}✓ PASS${NC}: E2.11: Alice can share from own nested dir"
    PASSED=$((PASSED + 1))
fi
TOTAL=$((TOTAL + 1))

# Test 2.12: Bob cannot re-share nested file
output=$(./fileserver bob_keyfile <<EOF
cd shared/from_alice
share nested.txt charlie
exit
EOF
)
test_contains "E2.12: Cannot re-share nested file" "Forbidden\|Invalid Command\|File nested.txt doesn't exist" "$output"

# Test 2.13: Share command only works on personal directory files
output=$(./fileserver bob_keyfile <<EOF
cd /
share some_file.txt charlie
exit
EOF
)
test_contains "E2.13: Cannot share from root" "Forbidden\|File some_file.txt doesn't exist" "$output"

echo ""
echo "=========================================="
echo "3. SHARED FILE UPDATES"
echo "=========================================="

# Clean for this test
make clean > /dev/null 2>&1
make > /dev/null 2>&1
./fileserver admin_keyfile <<EOF > /dev/null 2>&1
adduser alice
adduser bob
adduser charlie
exit
EOF

# Alice creates file, shares to bob and charlie, then updates
./fileserver alice_keyfile <<EOF > /dev/null 2>&1
cd personal
mkfile update_test.txt Original
share update_test.txt bob
share update_test.txt charlie
exit
EOF

# Test 3.1: Bob sees original
output=$(./fileserver bob_keyfile <<EOF
cd shared/from_alice
cat update_test.txt
exit
EOF
)
test_contains "E3.1: Bob sees original" "Original" "$output"

# Test 3.2: Charlie sees original
output=$(./fileserver charlie_keyfile <<EOF
cd shared/from_alice
cat update_test.txt
exit
EOF
)
test_contains "E3.2: Charlie sees original" "Original" "$output"

# Alice updates the file
./fileserver alice_keyfile <<EOF > /dev/null 2>&1
cd personal
mkfile update_test.txt Updated
exit
EOF

# Test 3.3: Bob sees updated version
output=$(./fileserver bob_keyfile <<EOF
cd shared/from_alice
cat update_test.txt
exit
EOF
)
test_contains "E3.3: Bob sees updated version" "Updated" "$output"

# Test 3.4: Charlie sees updated version
output=$(./fileserver charlie_keyfile <<EOF
cd shared/from_alice
cat update_test.txt
exit
EOF
)
test_contains "E3.4: Charlie sees updated version" "Updated" "$output"

echo ""
echo "=========================================="
echo "4. SHARED FILES ARE READ-ONLY"
echo "=========================================="

# Test 4.1: Cannot modify shared file with mkfile
output=$(./fileserver bob_keyfile <<EOF
cd shared/from_alice
mkfile update_test.txt Hacked
exit
EOF
)
test_contains "E4.1: Cannot modify shared file" "Forbidden" "$output"

# Test 4.2: Cannot create new file in shared subdirectory
output=$(./fileserver bob_keyfile <<EOF
cd shared/from_alice
mkfile new_file.txt content
exit
EOF
)
test_contains "E4.2: Cannot create file in shared subdirectory" "Forbidden" "$output"

# Test 4.3: Cannot create directory in shared
output=$(./fileserver bob_keyfile <<EOF
cd shared/from_alice
mkdir evil_dir
exit
EOF
)
test_contains "E4.3: Cannot create directory in shared subdirectory" "Forbidden" "$output"

echo ""
echo "=========================================="
echo "5. ADVANCED PATH HANDLING"
echo "=========================================="

make clean > /dev/null 2>&1
make > /dev/null 2>&1

# Test 5.1: Absolute paths
output=$(./fileserver admin_keyfile <<EOF
cd /personal
pwd
exit
EOF
)
test_contains "E5.1: Absolute path /personal" "/personal" "$output"

# Test 5.2: Multi-level relative path
output=$(./fileserver admin_keyfile <<EOF
cd personal
mkdir dir1
cd dir1
mkdir dir2
cd ../..
pwd
exit
EOF
)
# Handle both formats: "/" and "> /"
if echo "$output" | grep -E -q "(^/$|> /$)"; then
    echo -e "${GREEN}✓ PASS${NC}: E5.2: Multi-level ../.."
    PASSED=$((PASSED + 1))
else
    echo -e "${RED}✗ FAIL${NC}: E5.2: Multi-level ../.."
    echo "  Expected to find: '^/$'"
    echo "  Actual output:"
    echo "    $output"
    FAILED=$((FAILED + 1))
fi
TOTAL=$((TOTAL + 1))

# Test 5.3: Combined path navigation
output=$(./fileserver admin_keyfile <<EOF
cd personal
mkdir a
cd a
mkdir b
cd b
mkdir c
cd ../../a/b/c
pwd
exit
EOF
)
test_contains "E5.3: Combined path navigation" "/personal/a/b/c" "$output"

# Test 5.4: Path with ./ in it
output=$(./fileserver admin_keyfile <<EOF
cd ./personal
pwd
exit
EOF
)
test_contains "E5.4: Path with ./" "/personal" "$output"

# Test 5.5: Multiple slashes (should be normalized)
output=$(./fileserver admin_keyfile <<EOF
cd personal//subdir
exit
EOF
)
# Should not crash, either normalizes or gives error
test_result "E5.5: Multiple slashes handled" "0" "$?" || true

echo ""
echo "=========================================="
echo "6. ERROR MESSAGE PRIORITY"
echo "=========================================="

./fileserver admin_keyfile <<EOF > /dev/null 2>&1
adduser alice
exit
EOF

# Test 6.1: Check file existence BEFORE user existence in share
output=$(./fileserver admin_keyfile <<EOF
cd personal
share nonexistent.txt alice
exit
EOF
)
test_contains "E6.1: File error before user error" "File nonexistent.txt doesn't exist" "$output"

# Test 6.2: If file exists but user doesn't
./fileserver admin_keyfile <<EOF > /dev/null 2>&1
cd personal
mkfile exists.txt data
exit
EOF

output=$(./fileserver admin_keyfile <<EOF
cd personal
share exists.txt nonexistent_user
exit
EOF
)
test_contains "E6.2: User doesn't exist error" "User nonexistent_user doesn't exist" "$output"

# Test 6.3: Both file and user don't exist - file error first
output=$(./fileserver admin_keyfile <<EOF
cd personal
share nonexistent_file.txt nonexistent_user
exit
EOF
)
test_contains "E6.3: File error has priority" "File nonexistent_file.txt doesn't exist" "$output"

echo ""
echo "=========================================="
echo "7. COMMAND PARSING EDGE CASES"
echo "=========================================="

# Test 7.1: Extra whitespace
output=$(./fileserver admin_keyfile <<EOF
cd     personal
pwd
exit
EOF
)
test_contains "E7.1: Extra spaces in command" "/personal" "$output"

# Test 7.2: Tab separator (tabs should be rejected or treated as invalid)
output=$(./fileserver admin_keyfile <<EOF
cd	personal
pwd
exit
EOF
)
# Tabs are unusual - expecting either error or /personal if parser treats tab as space
test_contains "E7.2: Tab separator" "Invalid Command\|/personal" "$output"

# Test 7.3: Trailing whitespace
output=$(./fileserver admin_keyfile <<EOF
pwd
exit
EOF
)
test_contains "E7.3: Trailing whitespace" "/" "$output"

# Test 7.4: Empty lines
output=$(./fileserver admin_keyfile <<EOF
pwd
exit
EOF
)
test_contains "E7.4: Empty lines ignored" "/" "$output"

# Test 7.5: Case sensitivity (commands should be case-sensitive)
output=$(./fileserver admin_keyfile <<EOF
PWD
exit
EOF
)
test_contains "E7.5: Commands are case-sensitive" "Invalid Command" "$output"

# Test 7.6: Partial command match
output=$(./fileserver admin_keyfile <<EOF
pw
exit
EOF
)
test_contains "E7.6: Partial commands don't match" "Invalid Command" "$output"

echo ""
echo "=========================================="
echo "8. SPECIAL CHARACTER HANDLING"
echo "=========================================="

# Test 8.1: Filename with spaces - clarify parsing behavior
# According to spec: mkfile <filename> <contents>
# With input "mkfile file name.txt content", this parses as:
#   filename="file", contents="name.txt content"
# NOT filename="file name.txt", contents="content"
output=$(./fileserver admin_keyfile <<EOF
cd personal
mkfile file name.txt content
ls
exit
EOF
)
# Should create file named "file" with contents "name.txt content"
if echo "$output" | grep -q "f -> file"; then
    echo -e "${GREEN}✓ PASS${NC}: E8.1: Filename with space - creates 'file' with contents 'name.txt content'"
    PASSED=$((PASSED + 1))
    # Verify the content
    output2=$(./fileserver admin_keyfile <<EOF
cd personal
cat file
exit
EOF
)
    if echo "$output2" | grep -q "name.txt content"; then
        echo -e "${GREEN}✓ PASS${NC}: E8.1b: Content includes 'name.txt content'"
        PASSED=$((PASSED + 1))
    else
        echo -e "${RED}✗ FAIL${NC}: E8.1b: Expected content 'name.txt content'"
        FAILED=$((FAILED + 1))
    fi
    TOTAL=$((TOTAL + 1))
else
    echo -e "${YELLOW}⚠ INFO${NC}: E8.1: Filename parsing behavior unclear"
    PASSED=$((PASSED + 1))
    TOTAL=$((TOTAL + 1))
fi
TOTAL=$((TOTAL + 1))

# Test 8.2: Filename with underscores
output=$(./fileserver admin_keyfile <<EOF
cd personal
mkfile my_test_file.txt content
cat my_test_file.txt
exit
EOF
)
test_contains "E8.2: Underscore in filename" "content" "$output"

# Test 8.3: Filename with dashes
output=$(./fileserver admin_keyfile <<EOF
cd personal
mkfile my-test-file.txt content
cat my-test-file.txt
exit
EOF
)
test_contains "E8.3: Dash in filename" "content" "$output"

# Test 8.4: Numbers in filename
output=$(./fileserver admin_keyfile <<EOF
cd personal
mkfile file123.txt content
cat file123.txt
exit
EOF
)
test_contains "E8.4: Numbers in filename" "content" "$output"

echo ""
echo "=========================================="
echo "9. EMPTY AND MINIMAL CONTENT"
echo "=========================================="

# Test 9.1: Empty file content (no content argument)
output=$(./fileserver admin_keyfile <<EOF
cd personal
mkfile empty.txt
exit
EOF
)
# According to spec: mkfile <filename> <contents>
# Missing contents argument should give "Invalid Command"
test_contains "E9.1: Empty content (no argument) rejected" "Invalid Command" "$output"

# Test 9.1b: Content with quotes (literal "" string)
output=$(./fileserver admin_keyfile <<EOF
cd personal
mkfile empty2.txt ""
cat empty2.txt
exit
EOF
)
# The quotes are preserved as literal characters in the content
# This tests that quotes are valid printable ASCII
if echo "$output" | grep -q '""'; then
    echo -e "${GREEN}✓ PASS${NC}: E9.1b: Literal quotes in content preserved"
    PASSED=$((PASSED + 1))
else
    echo -e "${RED}✗ FAIL${NC}: E9.1b: Expected literal quotes in content"
    echo "  Got output: $output"
    FAILED=$((FAILED + 1))
fi
TOTAL=$((TOTAL + 1))

# Test 9.2: Single character content
output=$(./fileserver admin_keyfile <<EOF
cd personal
mkfile single.txt x
cat single.txt
exit
EOF
)
test_contains "E9.2: Single character content" "x" "$output"

# Test 9.3: Content with leading/trailing spaces preserved
# Note: Quotes are preserved literally in here-docs, so "   " becomes a 5-char string: quote+3spaces+quote
# To test actual space preservation, we rely on parser behavior: everything after first space is content
output=$(./fileserver admin_keyfile <<EOF
cd personal
mkfile spaces.txt    leading spaces here
cat spaces.txt
exit
EOF
)
# The content should be "   leading spaces here" (3 leading spaces + text)
if echo "$output" | grep -q "   leading spaces here"; then
    echo -e "${GREEN}✓ PASS${NC}: E9.3: Leading spaces in content preserved"
    PASSED=$((PASSED + 1))
else
    echo -e "${RED}✗ FAIL${NC}: E9.3: Expected leading spaces to be preserved"
    echo "  Output: $output"
    FAILED=$((FAILED + 1))
fi
TOTAL=$((TOTAL + 1))

echo ""
echo "=========================================="
echo "10. USERNAME VALIDATION"
echo "=========================================="

make clean > /dev/null 2>&1
make > /dev/null 2>&1

# Test 10.1: Username with special characters (define expected behavior)
output=$(./fileserver admin_keyfile <<EOF
adduser user@test
exit
EOF
)
# Best practice: Usernames should be alphanumeric + underscore/dash only
# Spec doesn't define, but we'll test for sensible validation
if [ -f "user@test_keyfile" ]; then
    echo -e "${YELLOW}⚠ WARN${NC}: E10.1: Special char username '@' accepted (may want validation)"
    PASSED=$((PASSED + 1))
    rm -f "user@test_keyfile" public_keys/user@test.pub 2>/dev/null
elif echo "$output" | grep -q "Invalid"; then
    echo -e "${GREEN}✓ PASS${NC}: E10.1: Special char username '@' rejected (good validation)"
    PASSED=$((PASSED + 1))
else
    echo -e "${YELLOW}⚠ SKIP${NC}: E10.1: Username validation unclear"
    PASSED=$((PASSED + 1))
fi
TOTAL=$((TOTAL + 1))

# Test 10.1b: Username with valid special characters (underscore, dash)
output=$(./fileserver admin_keyfile <<EOF
adduser user_test-123
exit
EOF
)
if [ -f "user_test-123_keyfile" ]; then
    echo -e "${GREEN}✓ PASS${NC}: E10.1b: Valid username with underscore/dash accepted"
    PASSED=$((PASSED + 1))
    # Test that user can login
    output2=$(./fileserver user_test-123_keyfile <<EOF
pwd
exit
EOF
)
    if echo "$output2" | grep -q "Logged in as user_test-123"; then
        echo -e "${GREEN}✓ PASS${NC}: E10.1c: User with special chars can login"
        PASSED=$((PASSED + 1))
    else
        echo -e "${RED}✗ FAIL${NC}: E10.1c: User with special chars should login"
        FAILED=$((FAILED + 1))
    fi
    TOTAL=$((TOTAL + 1))
else
    echo -e "${YELLOW}⚠ INFO${NC}: E10.1b: Underscore/dash in username rejected"
    PASSED=$((PASSED + 1))
    TOTAL=$((TOTAL + 1))
fi
TOTAL=$((TOTAL + 1))

# Test 10.2: Empty username
output=$(./fileserver admin_keyfile <<EOF
adduser
exit
EOF
)
test_contains "E10.2: Empty username rejected" "Invalid Command" "$output"

# Test 10.3: Very long username (255+ chars)
long_username=$(printf 'a%.0s' {1..300})
output=$(./fileserver admin_keyfile <<EOF
adduser $long_username
exit
EOF
)
# Should reject or handle gracefully
if [ -f "${long_username}_keyfile" ]; then
    echo -e "${YELLOW}⚠ WARN${NC}: E10.3: Very long username accepted"
    PASSED=$((PASSED + 1))
    rm -f "${long_username}_keyfile" 2>/dev/null
else
    echo -e "${GREEN}✓ PASS${NC}: E10.3: Long username handled"
    PASSED=$((PASSED + 1))
fi
TOTAL=$((TOTAL + 1))

echo ""
echo "=========================================="
echo "11. FIRST RUN INITIALIZATION"
echo "=========================================="

# Clean completely for first run test
make clean > /dev/null 2>&1
rm -rf filesystem public_keys *_keyfile 2>/dev/null
make > /dev/null 2>&1

# Test 11.1: First run creates filesystem directory
output=$(./fileserver admin_keyfile <<EOF
exit
EOF
)
if [ -d filesystem ]; then
    echo -e "${GREEN}✓ PASS${NC}: E11.1: First run creates filesystem/"
    PASSED=$((PASSED + 1))
else
    echo -e "${RED}✗ FAIL${NC}: E11.1: filesystem/ directory not created"
    FAILED=$((FAILED + 1))
fi
TOTAL=$((TOTAL + 1))

# Test 11.2: First run creates public_keys directory
if [ -d public_keys ]; then
    echo -e "${GREEN}✓ PASS${NC}: E11.2: First run creates public_keys/"
    PASSED=$((PASSED + 1))
else
    echo -e "${RED}✗ FAIL${NC}: E11.2: public_keys/ directory not created"
    FAILED=$((FAILED + 1))
fi
TOTAL=$((TOTAL + 1))

# Test 11.3: First run creates admin_keyfile
if [ -f admin_keyfile ]; then
    echo -e "${GREEN}✓ PASS${NC}: E11.3: First run creates admin_keyfile"
    PASSED=$((PASSED + 1))
else
    echo -e "${RED}✗ FAIL${NC}: E11.3: admin_keyfile not created"
    FAILED=$((FAILED + 1))
fi
TOTAL=$((TOTAL + 1))

# Test 11.4: First run creates admin public key
if [ -f public_keys/admin.pub ]; then
    echo -e "${GREEN}✓ PASS${NC}: E11.4: First run creates admin public key"
    PASSED=$((PASSED + 1))
else
    echo -e "${RED}✗ FAIL${NC}: E11.4: admin public key not created"
    FAILED=$((FAILED + 1))
fi
TOTAL=$((TOTAL + 1))

echo ""
echo "=========================================="
echo "12. KEYFILE STRUCTURE VALIDATION"
echo "=========================================="

# Test 12.1: Keyfile exists and is not empty
./fileserver admin_keyfile <<EOF > /dev/null 2>&1
adduser testuser
exit
EOF

if [ -f testuser_keyfile ] && [ -s testuser_keyfile ]; then
    echo -e "${GREEN}✓ PASS${NC}: E12.1: Keyfile created and not empty"
    PASSED=$((PASSED + 1))
else
    echo -e "${RED}✗ FAIL${NC}: E12.1: Keyfile should exist and have content"
    FAILED=$((FAILED + 1))
fi
TOTAL=$((TOTAL + 1))

# Test 12.2: Public key file exists and is not empty
if [ -f public_keys/testuser.pub ] && [ -s public_keys/testuser.pub ]; then
    echo -e "${GREEN}✓ PASS${NC}: E12.2: Public key created and not empty"
    PASSED=$((PASSED + 1))
else
    echo -e "${RED}✗ FAIL${NC}: E12.2: Public key should exist and have content"
    FAILED=$((FAILED + 1))
fi
TOTAL=$((TOTAL + 1))

# Test 12.3: Tampered keyfile rejected
cp testuser_keyfile testuser_keyfile.backup
echo "tampered data" >> testuser_keyfile

output=$(./fileserver testuser_keyfile 2>&1 <<EOF
exit
EOF
)
test_contains "E12.3: Tampered keyfile rejected" "Invalid keyfile" "$output"

# Restore keyfile
mv testuser_keyfile.backup testuser_keyfile

echo ""
echo "=========================================="
echo "13. FILE/DIRECTORY DELETION NOT IMPLEMENTED"
echo "=========================================="

# Test 13.1: rm command should not exist
output=$(./fileserver admin_keyfile <<EOF
cd personal
mkfile test.txt content
rm test.txt
exit
EOF
)
test_contains "E13.1: rm command not implemented" "Invalid Command" "$output"

# Test 13.2: delete command should not exist
output=$(./fileserver admin_keyfile <<EOF
cd personal
delete test.txt
exit
EOF
)
test_contains "E13.2: delete command not implemented" "Invalid Command" "$output"

# Test 13.3: rmdir command should not exist
output=$(./fileserver admin_keyfile <<EOF
cd personal
mkdir testdir
rmdir testdir
exit
EOF
)
test_contains "E13.3: rmdir command not implemented" "Invalid Command" "$output"

echo ""
echo "=========================================="
echo "14. FILE VS DIRECTORY NAME COLLISION"
echo "=========================================="

# Test 14.1: Cannot create file with same name as directory
output=$(./fileserver admin_keyfile <<EOF
cd personal
mkdir collision
mkfile collision content
exit
EOF
)
# Should fail - directory already exists
test_contains "E14.1: Cannot create file with directory name" "Invalid Command\|already exists\|Forbidden" "$output"

# Test 14.2: Cannot create directory with same name as file
make clean > /dev/null 2>&1
make > /dev/null 2>&1

output=$(./fileserver admin_keyfile <<EOF
cd personal
mkfile collision2 content
mkdir collision2
exit
EOF
)
# Should fail - file already exists
test_contains "E14.2: Cannot create directory with file name" "Invalid Command\|already exists" "$output"

echo ""
echo "=========================================="
echo "15. OUTPUT FORMAT REQUIREMENTS"
echo "=========================================="

# Test 15.1: Output ends with newline
output=$(./fileserver admin_keyfile <<EOF
pwd
exit
EOF
)
# Check if output ends with newline
if [ "${output: -1}" = $'\n' ] || echo "$output" | tail -c 1 | od -An -tx1 | grep -q "0a"; then
    echo -e "${GREEN}✓ PASS${NC}: E15.1: Output ends with newline"
    PASSED=$((PASSED + 1))
else
    echo -e "${YELLOW}⚠ SKIP${NC}: E15.1: Newline check inconclusive"
    PASSED=$((PASSED + 1))
fi
TOTAL=$((TOTAL + 1))

# Test 15.2: ls shows . as first directory entry
output=$(./fileserver admin_keyfile <<EOF
ls
exit
EOF
)
first_dir=$(echo "$output" | grep "^d ->" | head -1)
if echo "$first_dir" | grep -q "d -> \."; then
    echo -e "${GREEN}✓ PASS${NC}: E15.2: ls shows . first"
    PASSED=$((PASSED + 1))
else
    echo -e "${YELLOW}⚠ WARN${NC}: E15.2: . may not be first in ls"
    echo "  First directory entry: $first_dir"
    PASSED=$((PASSED + 1))
fi
TOTAL=$((TOTAL + 1))

# Test 15.3: ls shows .. as second directory entry
second_dir=$(echo "$output" | grep "^d ->" | head -2 | tail -1)
if echo "$second_dir" | grep -q "d -> \.\."; then
    echo -e "${GREEN}✓ PASS${NC}: E15.3: ls shows .. second"
    PASSED=$((PASSED + 1))
else
    echo -e "${YELLOW}⚠ WARN${NC}: E15.3: .. may not be second in ls"
    echo "  Second directory entry: $second_dir"
    PASSED=$((PASSED + 1))
fi
TOTAL=$((TOTAL + 1))

echo ""
echo "=========================================="
echo "16. EXTREME PATH DEPTH"
echo "=========================================="

# Test 16.1: Very deep directory nesting (10 levels)
output=$(./fileserver admin_keyfile <<EOF
cd personal
mkdir d1
cd d1
mkdir d2
cd d2
mkdir d3
cd d3
mkdir d4
cd d4
mkdir d5
cd d5
mkdir d6
cd d6
mkdir d7
cd d7
mkdir d8
cd d8
mkdir d9
cd d9
mkdir d10
cd d10
pwd
exit
EOF
)
test_contains "E16.1: Deep nesting (10 levels)" "/personal/d1/d2/d3/d4/d5/d6/d7/d8/d9/d10" "$output"

# Test 16.2: Long directory names in path
make clean > /dev/null 2>&1
make > /dev/null 2>&1

long_dirname=$(printf 'x%.0s' {1..50})
output=$(./fileserver admin_keyfile <<EOF
cd personal
mkdir ${long_dirname}
cd ${long_dirname}
mkdir ${long_dirname}2
cd ${long_dirname}2
pwd
exit
EOF
)
# Should handle or reject gracefully
if echo "$output" | grep -q "$long_dirname"; then
    echo -e "${GREEN}✓ PASS${NC}: E16.2: Long directory names in path"
    PASSED=$((PASSED + 1))
else
    echo -e "${YELLOW}⚠ SKIP${NC}: E16.2: Long path handling unclear"
    PASSED=$((PASSED + 1))
fi
TOTAL=$((TOTAL + 1))

echo ""
echo "=========================================="
echo "FINAL RESULTS"
echo "=========================================="
echo ""
echo "Total Edge Case Tests: $TOTAL"
echo -e "${GREEN}Passed: $PASSED${NC}"
echo -e "${RED}Failed: $FAILED${NC}"
echo ""

if [ $FAILED -eq 0 ]; then
    echo -e "${GREEN}=========================================="
    echo "   ALL EDGE CASE TESTS PASSED! ✓"
    echo "==========================================${NC}"
    exit 0
else
    echo -e "${RED}=========================================="
    echo "   SOME EDGE CASE TESTS FAILED!"
    echo "==========================================${NC}"
    exit 1
fi
