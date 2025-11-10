#!/bin/bash

# BIBIFI Comprehensive Test Suite Runner
# Runs all available test scripts and reports results

set +e  # Don't exit on first error

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

TOTAL_SUITES=0
PASSED_SUITES=0
FAILED_SUITES=0

# Header
echo "=========================================="
echo "   BIBIFI COMPREHENSIVE TEST SUITE RUNNER"
echo "=========================================="
echo ""

# Get script directory
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Check if running in quick mode (for CI sanitizers/coverage)
if [ "${RUN_COMPREHENSIVE_TESTS:-true}" = "false" ]; then
    echo -e "${YELLOW}Running in QUICK MODE (essential tests only)${NC}"
else
    echo -e "${CYAN}Running COMPREHENSIVE MODE (all test suites)${NC}"
fi
echo ""

# Run a test suite
run_suite() {
    local script=$1
    local name=$2
    
    TOTAL_SUITES=$((TOTAL_SUITES + 1))
    
    echo ""
    echo -e "${BLUE}=========================================="
    echo "  Running: $name"
    echo -e "==========================================${NC}"
    echo ""
    
    if [ ! -f "$script" ]; then
        echo -e "${RED}✗ FAILED${NC}: Test script not found: $script"
        FAILED_SUITES=$((FAILED_SUITES + 1))
        return 1
    fi
    
    chmod +x "$script"
    
    if bash "$script"; then
        echo ""
        echo -e "${GREEN}✓ PASSED${NC}: $name"
        PASSED_SUITES=$((PASSED_SUITES + 1))
        return 0
    else
        echo ""
        echo -e "${RED}✗ FAILED${NC}: $name"
        FAILED_SUITES=$((FAILED_SUITES + 1))
        return 1
    fi
}

# Clean environment before starting
echo -e "${YELLOW}Cleaning test environment...${NC}"
make clean > /dev/null 2>&1
rm -rf filesystem public_keys *_keyfile 2>/dev/null
echo -e "${GREEN}Environment cleaned${NC}"

# Define test suites to run based on mode
if [ "${RUN_COMPREHENSIVE_TESTS:-true}" = "false" ]; then
    # Quick mode: only essential tests (for sanitizers/coverage)
    TEST_SUITES=(
        "$SCRIPT_DIR/functional_tests.sh:Functional Tests"
    )
else
    # Comprehensive mode: all test suites
    TEST_SUITES=(
        "$SCRIPT_DIR/functional_tests.sh:Functional Tests"
        "$SCRIPT_DIR/edge_cases.sh:Edge Cases & Validation"
        "$SCRIPT_DIR/security_test.sh:Security Tests"
        "$SCRIPT_DIR/multiuser_security_test.sh:Multi-User Security"
        "$SCRIPT_DIR/admin_tests.sh:Admin-Specific Tests"
        "$SCRIPT_DIR/security_crypto_test.sh:Security Cryptography Tests"
    )
fi

# Run all test suites
for suite_info in "${TEST_SUITES[@]}"; do
    script="${suite_info%%:*}"
    name="${suite_info##*:}"
    run_suite "$script" "$name"
done




# Summary
echo ""
echo ""
echo -e "${CYAN}=========================================="
echo "   FINAL SUMMARY"
echo -e "==========================================${NC}"
echo ""
echo "Total Test Suites: $TOTAL_SUITES"
echo -e "${GREEN}Passed Suites: $PASSED_SUITES${NC}"
echo -e "${RED}Failed Suites: $FAILED_SUITES${NC}"
echo ""

if [ $FAILED_SUITES -eq 0 ]; then
    echo -e "${GREEN}=========================================="
    echo "   ALL TEST SUITES PASSED! ✓"
    echo "   System is ready for deployment"
    echo -e "==========================================${NC}"
    exit 0
else
    echo -e "${RED}=========================================="
    echo "   $FAILED_SUITES TEST SUITE(S) FAILED!"
    echo "   Please review the failed tests above"
    echo -e "==========================================${NC}"
    exit 1
fi
