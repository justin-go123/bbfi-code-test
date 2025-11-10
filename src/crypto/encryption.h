#ifndef ENCRYPTION_H
#define ENCRYPTION_H

#include "../types.h"
#include <string>

namespace bibifi::crypto {

// Initialize crypto library
void init_crypto();

// Cleanup crypto library
void cleanup_crypto();

// Random number generation
Bytes generate_random_bytes(size_t length);

// Generate UUID
std::string generate_uuid();

// Key generation
struct KeyPair {
    Bytes public_key;
    Bytes private_key;
};

KeyPair generate_key_pair();

// Symmetric encryption (AES-256-GCM)
EncryptedData encrypt_symmetric(const Bytes& plaintext, const Bytes& key);
Bytes decrypt_symmetric(const EncryptedData& encrypted, const Bytes& key);

// Asymmetric encryption (RSA)
Bytes encrypt_asymmetric(const Bytes& plaintext, const Bytes& public_key);
Bytes decrypt_asymmetric(const Bytes& ciphertext, const Bytes& private_key);

// Key derivation
Bytes derive_key(const std::string& password, const Bytes& salt, size_t key_length);

// Hashing
Bytes hash_sha256(const Bytes& data);

// Constant time comparison
bool constant_time_compare(const Bytes& a, const Bytes& b);

// Generate file encryption key (32 bytes for AES-256)
Bytes generate_file_key();

// Master key for filesystem encryption
// Initialize and load/generate master key
bool init_master_key();
Bytes get_master_key();
void clear_master_key();

} // namespace bibifi::crypto

#endif // ENCRYPTION_H
