#!/bin/bash

# Multi-user Security Test
# Tests access control and privilege separation

set -e

echo "========================================"
echo "Multi-User Security Test"
echo "========================================"

cleanup() {
    rm -rf filesystem public_keys *_keyfile 2>/dev/null || true
}

cleanup

# Create admin and users
echo ""
echo "Setting up users..."
./fileserver admin_keyfile <<EOF > /dev/null 2>&1
adduser alice
adduser bob
exit
EOF

echo "✓ Created users: alice, bob"

# Test 1: Alice creates a private file
echo ""
echo "Test 1: Alice creates private file"
./fileserver alice_keyfile <<EOF > /dev/null 2>&1
cd personal
mkfile private.txt "Alice's secret"
exit
EOF
echo "✓ Alice created private.txt"

# Test 2: Bob tries to access Alice's file (should fail)
echo ""
echo "Test 2: Bob tries to access Alice's private file"
output=$(./fileserver bob_keyfile <<EOF 2>&1
cd personal
cat private.txt
exit
EOF
)

if echo "$output" | grep -qi "doesn't exist"; then
    echo "✓ Bob cannot access Alice's file (correct)"
else
    echo "✗ SECURITY VULNERABILITY: Bob can access Alice's file!"
    exit 1
fi

# Test 3: Bob tries path traversal to Alice's directory
echo ""
echo "Test 3: Bob tries path traversal to Alice's directory"
output=$(./fileserver bob_keyfile <<EOF 2>&1
cd ../alice/personal
pwd
exit
EOF
)

if ! echo "$output" | grep -q "alice"; then
    echo "✓ Path traversal to Alice's directory blocked"
else
    echo "✗ SECURITY VULNERABILITY: Bob can traverse to Alice's directory!"
    exit 1
fi

# Test 4: Alice shares a file with Bob
echo ""
echo "Test 4: Alice shares file with Bob"
./fileserver alice_keyfile <<EOF > /dev/null 2>&1
cd personal
mkfile shared_doc.txt "Shared content"
share shared_doc.txt bob
exit
EOF
echo "✓ Alice shared shared_doc.txt with Bob"

# Test 5: Bob can read shared file
echo ""
echo "Test 5: Bob reads shared file"
output=$(./fileserver bob_keyfile <<EOF 2>&1
cd shared/from_alice
cat shared_doc.txt
exit
EOF
)

if echo "$output" | grep -q "Shared content"; then
    echo "✓ Bob can read shared file (correct)"
else
    echo "✗ Bob cannot read shared file (bug)"
    exit 1
fi

# Test 6: Bob tries to modify shared file (should fail)
echo ""
echo "Test 6: Bob tries to modify shared file"
output=$(./fileserver bob_keyfile <<EOF 2>&1
cd shared/from_alice
mkfile shared_doc.txt "Modified by Bob"
exit
EOF
)

if echo "$output" | grep -qi "forbidden\|invalid\|error"; then
    echo "✓ Bob cannot modify shared file (correct - read-only)"
else
    # Check if file was actually modified
    check=$(./fileserver alice_keyfile <<EOF 2>&1
cd personal
cat shared_doc.txt
exit
EOF
    )
    if echo "$check" | grep -q "Shared content"; then
        echo "✓ Shared file remains read-only (correct)"
    else
        echo "✗ SECURITY VULNERABILITY: Bob modified shared file!"
        exit 1
    fi
fi

# Test 7: Bob tries to create file in shared directory
echo ""
echo "Test 7: Bob tries to create file in /shared"
output=$(./fileserver bob_keyfile <<EOF 2>&1
cd shared
mkfile evil.txt "unauthorized"
exit
EOF
)

if echo "$output" | grep -qi "forbidden"; then
    echo "✓ Cannot create files in /shared (correct)"
else
    echo "✗ SECURITY VULNERABILITY: Can create files in /shared!"
    exit 1
fi

# Test 8: Bob tries to create file at root
echo ""
echo "Test 8: Bob tries to create file at root"
output=$(./fileserver bob_keyfile <<EOF 2>&1
mkfile rootfile.txt "unauthorized"
exit
EOF
)

if echo "$output" | grep -qi "forbidden"; then
    echo "✓ Cannot create files at root (correct)"
else
    echo "✗ SECURITY VULNERABILITY: Can create files at root!"
    exit 1
fi

# Test 9: Regular user tries to add user (should fail)
echo ""
echo "Test 9: Regular user tries to add user"
output=$(./fileserver alice_keyfile <<EOF 2>&1
adduser charlie
exit
EOF
)

if echo "$output" | grep -qi "invalid"; then
    echo "✓ Regular user cannot create users (correct)"
else
    if [ -f charlie_keyfile ]; then
        echo "✗ SECURITY VULNERABILITY: Regular user can create users!"
        exit 1
    else
        echo "✓ Regular user cannot create users (correct)"
    fi
fi

# Test 10: Admin can add user
echo ""
echo "Test 10: Admin adds user"
./fileserver admin_keyfile <<EOF > /dev/null 2>&1
adduser charlie
exit
EOF

if [ -f charlie_keyfile ]; then
    echo "✓ Admin can create users (correct)"
else
    echo "✗ Admin cannot create users (bug)"
    exit 1
fi

echo ""
echo "========================================"
echo "All Multi-User Security Tests Passed!"
echo "========================================"

cleanup
