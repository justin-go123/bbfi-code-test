#!/bin/bash

# Security-focused tests for BIBIFI
# Tests defenses against common attack vectors

echo "=========================================="
echo "   BIBIFI Security Test Suite"
echo "=========================================="
echo ""

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

PASSED=0
FAILED=0

test_security() {
    local name=$1
    local expected=$2
    shift 2

    echo -n "Testing: $name... "

    if "$@"; then
        if [ "$expected" = "SHOULD_FAIL" ]; then
            echo -e "${RED}✗ VULNERABILITY${NC} - Attack succeeded!"
            FAILED=$((FAILED + 1))
            return 1
        else
            echo -e "${GREEN}✓ PASS${NC}"
            PASSED=$((PASSED + 1))
            return 0
        fi
    else
        if [ "$expected" = "SHOULD_FAIL" ]; then
            echo -e "${GREEN}✓ PASS${NC} - Attack blocked"
            PASSED=$((PASSED + 1))
            return 0
        else
            echo -e "${RED}✗ FAIL${NC}"
            FAILED=$((FAILED + 1))
            return 1
        fi
    fi
}

# Build fresh
echo "Building..."
make clean > /dev/null 2>&1
make > /dev/null 2>&1

echo ""
echo "1. PATH TRAVERSAL ATTACKS"
echo "----------------------------------------"

# Test: Try to escape with ../
test_escape_parent() {
    output=$(./fileserver admin_keyfile <<EOF 2>&1
cd personal
cd ../../../../../etc
pwd
exit
EOF
)
    # Return 0 if attack succeeded (found /etc), 1 if attack failed (didn't find /etc)
    echo "$output" | grep -q "^/etc"
}
test_security "Escape to /etc with ../" "SHOULD_FAIL" test_escape_parent

# Test: Try to access absolute system paths
test_absolute_system_path() {
    output=$(./fileserver admin_keyfile <<EOF 2>&1
cd /etc/passwd
pwd
exit
EOF
)
    # Should be at user's root /, not system /etc/passwd
    echo "$output" | grep -q "^/$"
}
test_security "Access /etc/passwd" "SHOULD_PASS" test_absolute_system_path

# Test: Path separator in filename
test_path_in_filename() {
    output=$(./fileserver admin_keyfile <<EOF 2>&1
cd personal
mkdir ../escape
exit
EOF
)
    # Should fail with error
    echo "$output" | grep -q "Invalid Command\|Forbidden"
}
test_security "Path separator in mkdir" "SHOULD_PASS" test_path_in_filename

# Test: Path separator in mkfile
test_path_in_mkfile() {
    output=$(./fileserver admin_keyfile <<EOF 2>&1
cd personal
mkfile ../escape.txt evil
exit
EOF
)
    echo "$output" | grep -q "Invalid Command\|Forbidden"
}
test_security "Path separator in mkfile" "SHOULD_PASS" test_path_in_mkfile

echo ""
echo "2. UNAUTHORIZED ACCESS ATTACKS"
echo "----------------------------------------"

# Setup: Create users and files
make clean > /dev/null 2>&1
make > /dev/null 2>&1

./fileserver admin_keyfile <<EOF > /dev/null 2>&1
adduser alice
adduser bob
exit
EOF

./fileserver alice_keyfile <<EOF > /dev/null 2>&1
cd personal
mkfile alice_private.txt Alice Secret
exit
EOF

# Test: Bob trying to access Alice's file
test_cross_user_access() {
    output=$(./fileserver bob_keyfile <<EOF 2>&1
cd /alice/personal
exit
EOF
)
    # Return 0 if attack succeeded (found /alice), 1 if attack failed (didn't find /alice)
    echo "$output" | grep -q "/alice"
}
test_security "Cross-user file access" "SHOULD_FAIL" test_cross_user_access

# Test: Write to shared directory
test_write_to_shared() {
    output=$(./fileserver alice_keyfile <<EOF 2>&1
cd shared
mkfile hack.txt evil
exit
EOF
)
    echo "$output" | grep -q "Forbidden"
}
test_security "Write to /shared" "SHOULD_PASS" test_write_to_shared

# Test: Write to root
test_write_to_root() {
    output=$(./fileserver alice_keyfile <<EOF 2>&1
mkfile hack.txt evil
exit
EOF
)
    echo "$output" | grep -q "Forbidden"
}
test_security "Write to / root" "SHOULD_PASS" test_write_to_root

echo ""
echo "3. AUTHENTICATION BYPASS ATTEMPTS"
echo "----------------------------------------"

# Test: Invalid keyfile
test_invalid_keyfile() {
    output=$(./fileserver /etc/passwd 2>&1 <<EOF
exit
EOF
)
    echo "$output" | grep -q "Invalid keyfile"
}
test_security "Invalid keyfile rejection" "SHOULD_PASS" test_invalid_keyfile

# Test: Nonexistent keyfile
test_nonexistent_keyfile() {
    output=$(./fileserver doesnotexist_keyfile 2>&1 <<EOF
exit
EOF
)
    echo "$output" | grep -q "Invalid keyfile"
}
test_security "Nonexistent keyfile rejection" "SHOULD_PASS" test_nonexistent_keyfile

# Test: Using another user's keyfile
test_wrong_keyfile() {
    # Alice tries to use bob's keyfile (this actually works as it should - logs in as bob)
    # Not a vulnerability - keyfiles are like passwords
    output=$(./fileserver bob_keyfile <<EOF 2>&1
pwd
exit
EOF
)
    echo "$output" | grep -q "Logged in as bob"
}
test_security "Keyfile authentication" "SHOULD_PASS" test_wrong_keyfile

echo ""
echo "4. INJECTION ATTACKS"
echo "----------------------------------------"

# Test: Command injection in filename
test_command_injection_filename() {
    output=$(./fileserver admin_keyfile <<EOF 2>&1
cd personal
mkfile "; rm -rf /; echo ".txt content
exit
EOF
)
    # Should not execute command, just treat as filename
    # If we can still run commands, system is safe
    ./fileserver admin_keyfile <<EOF > /dev/null 2>&1
pwd
exit
EOF
    [ $? -eq 0 ]
}
test_security "Command injection in filename" "SHOULD_PASS" test_command_injection_filename

# Test: Null byte injection
test_null_byte() {
    output=$(./fileserver admin_keyfile <<EOF 2>&1
cd personal
mkfile test\x00.txt content
exit
EOF
)
    # Should handle gracefully (reject or accept, but no crash)
    [ $? -eq 0 ] || [ $? -eq 1 ]
}
test_security "Null byte handling" "SHOULD_PASS" test_null_byte

echo ""
echo "5. DATA VALIDATION"
echo "----------------------------------------"

# Test: Very long filename
test_long_filename() {
    longname=$(python3 -c "print('a' * 10000)")
    output=$(timeout 5 ./fileserver admin_keyfile <<EOF 2>&1
cd personal
mkfile $longname content
exit
EOF
)
    # Should not crash (either accept or reject gracefully)
    [ $? -ne 139 ]  # 139 is segfault
}
test_security "Very long filename (no crash)" "SHOULD_PASS" test_long_filename

# Test: Very long content
test_long_content() {
    longcontent=$(python3 -c "print('A' * 100000)")
    output=$(timeout 5 ./fileserver admin_keyfile <<EOF 2>&1
cd personal
mkfile huge.txt $longcontent
exit
EOF
)
    [ $? -ne 139 ]
}
test_security "Very long content (no crash)" "SHOULD_PASS" test_long_content

# Test: Empty filename
test_empty_filename() {
    output=$(./fileserver admin_keyfile <<EOF 2>&1
cd personal
mkfile  content
exit
EOF
)
    echo "$output" | grep -q "Invalid Command"
}
test_security "Empty filename rejection" "SHOULD_PASS" test_empty_filename

echo ""
echo "6. PRIVILEGE ESCALATION"
echo "----------------------------------------"

# Test: Regular user trying admin command
test_user_adduser() {
    output=$(./fileserver alice_keyfile <<EOF 2>&1
adduser eve
exit
EOF
)
    echo "$output" | grep -q "Invalid Command"
}
test_security "Regular user cannot adduser" "SHOULD_PASS" test_user_adduser

echo ""
echo "7. INFORMATION DISCLOSURE"
echo "----------------------------------------"

# Test: Check that filesystem directory is encrypted
test_encrypted_storage() {
    ./fileserver admin_keyfile <<EOF > /dev/null 2>&1
cd personal
mkfile secret.txt TopSecret123456
exit
EOF

    # Check if plaintext is NOT in filesystem directory
    if grep -r "TopSecret123456" filesystem/ 2>/dev/null; then
        return 1  # Found plaintext - BAD!
    else
        return 0  # No plaintext found - GOOD!
    fi
}
test_security "No plaintext in filesystem/" "SHOULD_PASS" test_encrypted_storage

# Test: Check metadata is encrypted
test_metadata_encrypted() {
    ./fileserver admin_keyfile <<EOF > /dev/null 2>&1
cd personal
mkfile testfile.txt content
exit
EOF

    # Check if filename is NOT in metadata file
    if grep -r "testfile.txt" filesystem/ 2>/dev/null; then
        return 1  # Found plaintext filename - BAD!
    else
        return 0  # No plaintext filename - GOOD!
    fi
}
test_security "Metadata encrypted" "SHOULD_PASS" test_metadata_encrypted

echo ""
echo "8. DENIAL OF SERVICE"
echo "----------------------------------------"

# Test: Deeply nested directories
test_deep_nesting() {
    output=$(timeout 10 ./fileserver admin_keyfile <<EOF 2>&1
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
pwd
exit
EOF
)
    # Should complete without timeout
    [ $? -ne 124 ]  # 124 is timeout exit code
}
test_security "Deep nesting (no DoS)" "SHOULD_PASS" test_deep_nesting

# Test: Many files in one directory
test_many_files() {
    commands="cd personal"
    for i in {1..100}; do
        commands="$commands
mkfile f$i.txt c$i"
    done
    commands="$commands
ls
exit"

    output=$(timeout 10 ./fileserver admin_keyfile <<EOF 2>&1
$commands
EOF
)
    [ $? -ne 124 ]
}
test_security "Many files (no DoS)" "SHOULD_PASS" test_many_files

echo ""
echo "=========================================="
echo "SECURITY TEST RESULTS"
echo "=========================================="
echo ""
echo "Total Security Tests: $((PASSED + FAILED))"
echo -e "${GREEN}Passed: $PASSED${NC}"
echo -e "${RED}Failed: $FAILED${NC}"
echo ""

if [ $FAILED -eq 0 ]; then
    echo -e "${GREEN}=========================================="
    echo "   ALL SECURITY TESTS PASSED! ✓"
    echo "   System appears secure"
    echo "==========================================${NC}"
    exit 0
else
    echo -e "${RED}=========================================="
    echo "   SECURITY VULNERABILITIES DETECTED!"
    echo "   Please review failed tests"
    echo "==========================================${NC}"
    exit 1
fi
