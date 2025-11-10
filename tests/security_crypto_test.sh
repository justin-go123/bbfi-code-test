#!/bin/bash

# Security Tests for Cryptographic Fixes
# Tests for hardcoded master key vulnerability fix and other crypto issues

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

BINARY="./fileserver"
PASSED=0
FAILED=0

# Cleanup function
cleanup() {
    rm -rf filesystem public_keys .master_key 2>/dev/null
    rm -f *_keyfile test_*.txt 2>/dev/null
}

# Test result function
assert_test() {
    local test_name="$1"
    local condition="$2"

    if [ "$condition" = "true" ]; then
        echo -e "${GREEN}✓ PASS${NC}: $test_name"
        ((PASSED++))
    else
        echo -e "${RED}✗ FAIL${NC}: $test_name"
        ((FAILED++))
    fi
}

echo "=========================================="
echo "   SECURITY CRYPTOGRAPHY TESTS"
echo "=========================================="

# Build
echo -e "${BLUE}Building...${NC}"
make clean > /dev/null 2>&1
make > /dev/null 2>&1
if [ $? -ne 0 ]; then
    echo -e "${RED}Build failed${NC}"
    exit 1
fi
echo -e "${GREEN}Build successful${NC}"

cleanup

echo ""
echo "=========================================="
echo "1. MASTER KEY SECURITY TESTS"
echo "=========================================="

# Test 1.1: Master key is generated randomly (not hardcoded)
cleanup
echo "exit" | $BINARY admin_keyfile > /dev/null 2>&1
MASTER_KEY1=$(od -An -tx1 .master_key 2>/dev/null | tr -d ' \n')

cleanup
echo "exit" | $BINARY admin_keyfile > /dev/null 2>&1
MASTER_KEY2=$(od -An -tx1 .master_key 2>/dev/null | tr -d ' \n')

if [ -n "$MASTER_KEY1" ] && [ -n "$MASTER_KEY2" ] && [ "$MASTER_KEY1" != "$MASTER_KEY2" ]; then
    assert_test "S1.1: Master key is randomly generated (not hardcoded)" "true"
else
    assert_test "S1.1: Master key is randomly generated (not hardcoded)" "false"
fi

# Test 1.2: Master key file has restrictive permissions
cleanup
echo "exit" | $BINARY admin_keyfile > /dev/null 2>&1
# Try macOS format first, then Linux format
if stat -f "%OLp" .master_key >/dev/null 2>&1; then
    PERMS=$(stat -f "%OLp" .master_key 2>/dev/null)
else
    PERMS=$(stat -c "%a" .master_key 2>/dev/null)
fi
if [ "$PERMS" = "600" ]; then
    assert_test "S1.2: Master key file has 600 permissions" "true"
else
    assert_test "S1.2: Master key file has 600 permissions" "false"
fi

# Test 1.3: Master key persists between runs
cleanup
echo "exit" | $BINARY admin_keyfile > /dev/null 2>&1
MASTER_KEY1=$(od -An -tx1 .master_key 2>/dev/null | tr -d ' \n')

# Run again without cleanup
echo "exit" | $BINARY admin_keyfile > /dev/null 2>&1
MASTER_KEY2=$(od -An -tx1 .master_key 2>/dev/null | tr -d ' \n')

if [ "$MASTER_KEY1" = "$MASTER_KEY2" ]; then
    assert_test "S1.3: Master key persists between sessions" "true"
else
    assert_test "S1.3: Master key persists between sessions" "false"
fi

# Test 1.4: Master key is 32 bytes (256 bits)
cleanup
echo "exit" | $BINARY admin_keyfile > /dev/null 2>&1
KEY_SIZE=$(wc -c < .master_key 2>/dev/null | tr -d ' ')
if [ "$KEY_SIZE" = "32" ]; then
    assert_test "S1.4: Master key is 32 bytes (256 bits)" "true"
else
    assert_test "S1.4: Master key is 32 bytes (256 bits)" "false"
fi

# Test 1.5: Filesystem encrypted with persistent master key can be decrypted
cleanup
echo -e "cd personal\nmkfile test.txt hello\nexit" | $BINARY admin_keyfile > /dev/null 2>&1
OUTPUT=$(echo -e "cd personal\ncat test.txt\nexit" | $BINARY admin_keyfile 2>&1)
if echo "$OUTPUT" | grep -q "hello"; then
    assert_test "S1.5: Filesystem persists and decrypts correctly with master key" "true"
else
    assert_test "S1.5: Filesystem persists and decrypts correctly with master key" "false"
fi

echo ""
echo "=========================================="
echo "2. KEY DERIVATION SECURITY"
echo "=========================================="

# Test 2.1: No hardcoded strings visible in binary
if strings $BINARY | grep -q "bibifi_master_encryption_key_v1"; then
    assert_test "S2.1: No hardcoded master password in binary" "false"
else
    assert_test "S2.1: No hardcoded master password in binary" "true"
fi

# Test 2.2: Master key file is created on first run
cleanup
if [ -f ".master_key" ]; then
    assert_test "S2.2: Master key file doesn't exist before first run" "false"
else
    echo "exit" | $BINARY admin_keyfile > /dev/null 2>&1
    if [ -f ".master_key" ]; then
        assert_test "S2.2: Master key file created on first run" "true"
    else
        assert_test "S2.2: Master key file created on first run" "false"
    fi
fi

# Test 2.3: Master key has high entropy (randomness check)
cleanup
echo "exit" | $BINARY admin_keyfile > /dev/null 2>&1
# Check that the key is not all zeros or a simple pattern
MASTER_KEY=$(od -An -tx1 .master_key 2>/dev/null | tr -d ' \n')
ZERO_KEY="0000000000000000000000000000000000000000000000000000000000000000"
if [ "$MASTER_KEY" != "$ZERO_KEY" ] && [ ${#MASTER_KEY} -eq 64 ]; then
    # Additional entropy check: should have variety of bytes
    UNIQUE_CHARS=$(echo "$MASTER_KEY" | fold -w2 | sort -u | wc -l | tr -d ' ')
    if [ "$UNIQUE_CHARS" -gt 10 ]; then
        assert_test "S2.3: Master key has sufficient entropy" "true"
    else
        assert_test "S2.3: Master key has sufficient entropy" "false"
    fi
else
    assert_test "S2.3: Master key has sufficient entropy" "false"
fi

echo ""
echo "=========================================="
echo "FINAL RESULTS"
echo "=========================================="
echo ""
echo "Total Security Crypto Tests: $((PASSED + FAILED))"
echo -e "${GREEN}Passed: $PASSED${NC}"
echo -e "${RED}Failed: $FAILED${NC}"
echo ""

cleanup

if [ $FAILED -gt 0 ]; then
    echo -e "${RED}=========================================="
    echo "   SOME SECURITY TESTS FAILED!"
    echo -e "==========================================${NC}"
    exit 1
else
    echo -e "${GREEN}=========================================="
    echo "   ALL SECURITY TESTS PASSED!"
    echo -e "==========================================${NC}"
    exit 0
fi
