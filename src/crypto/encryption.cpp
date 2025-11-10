#include "encryption.h"
#include <openssl/evp.h>
#include <openssl/rsa.h>
#include <openssl/pem.h>
#include <openssl/rand.h>
#include <openssl/err.h>
#include <openssl/sha.h>
#include <stdexcept>
#include <cstring>
#include <sstream>
#include <iomanip>
#include <fstream>
#include <sys/stat.h>

namespace bibifi::crypto {

void init_crypto() {
    OpenSSL_add_all_algorithms();
    ERR_load_crypto_strings();
}

void cleanup_crypto() {
    EVP_cleanup();
    ERR_free_strings();
}

Bytes generate_random_bytes(size_t length) {
    Bytes result(length);
    if (RAND_bytes(result.data(), length) != 1) {
        throw std::runtime_error("Failed to generate random bytes");
    }
    return result;
}

std::string generate_uuid() {
    Bytes random = generate_random_bytes(16);
    std::stringstream ss;
    ss << std::hex << std::setfill('0');
    for (size_t i = 0; i < 16; i++) {
        ss << std::setw(2) << static_cast<int>(random[i]);
        if (i == 3 || i == 5 || i == 7 || i == 9) {
            ss << "-";
        }
    }
    return ss.str();
}

KeyPair generate_key_pair() {
    KeyPair kp;

    // Generate RSA key pair
    EVP_PKEY_CTX* ctx = EVP_PKEY_CTX_new_id(EVP_PKEY_RSA, NULL);
    if (!ctx) {
        throw std::runtime_error("Failed to create key context");
    }

    if (EVP_PKEY_keygen_init(ctx) <= 0) {
        EVP_PKEY_CTX_free(ctx);
        throw std::runtime_error("Failed to init key generation");
    }

    if (EVP_PKEY_CTX_set_rsa_keygen_bits(ctx, 4096) <= 0) {
        EVP_PKEY_CTX_free(ctx);
        throw std::runtime_error("Failed to set key bits");
    }

    EVP_PKEY* pkey = NULL;
    if (EVP_PKEY_keygen(ctx, &pkey) <= 0) {
        EVP_PKEY_CTX_free(ctx);
        throw std::runtime_error("Failed to generate key pair");
    }

    // Extract public key
    BIO* pub_bio = BIO_new(BIO_s_mem());
    PEM_write_bio_PUBKEY(pub_bio, pkey);
    BUF_MEM* pub_mem;
    BIO_get_mem_ptr(pub_bio, &pub_mem);
    kp.public_key.assign(pub_mem->data, pub_mem->data + pub_mem->length);
    BIO_free(pub_bio);

    // Extract private key
    BIO* priv_bio = BIO_new(BIO_s_mem());
    PEM_write_bio_PrivateKey(priv_bio, pkey, NULL, NULL, 0, NULL, NULL);
    BUF_MEM* priv_mem;
    BIO_get_mem_ptr(priv_bio, &priv_mem);
    kp.private_key.assign(priv_mem->data, priv_mem->data + priv_mem->length);
    BIO_free(priv_bio);

    EVP_PKEY_free(pkey);
    EVP_PKEY_CTX_free(ctx);

    return kp;
}

EncryptedData encrypt_symmetric(const Bytes& plaintext, const Bytes& key) {
    if (key.size() != 32) {
        throw std::runtime_error("Invalid key size for AES-256");
    }

    EncryptedData result;
    result.nonce = generate_random_bytes(12); // GCM nonce

    EVP_CIPHER_CTX* ctx = EVP_CIPHER_CTX_new();
    if (!ctx) {
        throw std::runtime_error("Failed to create cipher context");
    }

    // Initialize encryption
    if (EVP_EncryptInit_ex(ctx, EVP_aes_256_gcm(), NULL, key.data(), result.nonce.data()) != 1) {
        EVP_CIPHER_CTX_free(ctx);
        throw std::runtime_error("Failed to initialize encryption");
    }

    // Encrypt data
    result.ciphertext.resize(plaintext.size() + EVP_CIPHER_block_size(EVP_aes_256_gcm()));
    int len;
    if (EVP_EncryptUpdate(ctx, result.ciphertext.data(), &len, plaintext.data(), plaintext.size()) != 1) {
        EVP_CIPHER_CTX_free(ctx);
        throw std::runtime_error("Failed to encrypt data");
    }
    int ciphertext_len = len;

    // Finalize
    if (EVP_EncryptFinal_ex(ctx, result.ciphertext.data() + len, &len) != 1) {
        EVP_CIPHER_CTX_free(ctx);
        throw std::runtime_error("Failed to finalize encryption");
    }
    ciphertext_len += len;
    result.ciphertext.resize(ciphertext_len);

    // Get tag
    result.tag.resize(16);
    if (EVP_CIPHER_CTX_ctrl(ctx, EVP_CTRL_GCM_GET_TAG, 16, result.tag.data()) != 1) {
        EVP_CIPHER_CTX_free(ctx);
        throw std::runtime_error("Failed to get authentication tag");
    }

    EVP_CIPHER_CTX_free(ctx);
    return result;
}

Bytes decrypt_symmetric(const EncryptedData& encrypted, const Bytes& key) {
    if (key.size() != 32) {
        throw std::runtime_error("Invalid key size for AES-256");
    }

    EVP_CIPHER_CTX* ctx = EVP_CIPHER_CTX_new();
    if (!ctx) {
        throw std::runtime_error("Failed to create cipher context");
    }

    // Initialize decryption
    if (EVP_DecryptInit_ex(ctx, EVP_aes_256_gcm(), NULL, key.data(), encrypted.nonce.data()) != 1) {
        EVP_CIPHER_CTX_free(ctx);
        throw std::runtime_error("Failed to initialize decryption");
    }

    // Decrypt data
    Bytes plaintext(encrypted.ciphertext.size() + EVP_CIPHER_block_size(EVP_aes_256_gcm()));
    int len;
    if (EVP_DecryptUpdate(ctx, plaintext.data(), &len, encrypted.ciphertext.data(), encrypted.ciphertext.size()) != 1) {
        EVP_CIPHER_CTX_free(ctx);
        throw std::runtime_error("Failed to decrypt data");
    }
    int plaintext_len = len;

    // Set tag
    if (EVP_CIPHER_CTX_ctrl(ctx, EVP_CTRL_GCM_SET_TAG, encrypted.tag.size(), const_cast<uint8_t*>(encrypted.tag.data())) != 1) {
        EVP_CIPHER_CTX_free(ctx);
        throw std::runtime_error("Failed to set authentication tag");
    }

    // Finalize
    if (EVP_DecryptFinal_ex(ctx, plaintext.data() + len, &len) != 1) {
        EVP_CIPHER_CTX_free(ctx);
        throw std::runtime_error("Failed to finalize decryption - authentication failed");
    }
    plaintext_len += len;
    plaintext.resize(plaintext_len);

    EVP_CIPHER_CTX_free(ctx);
    return plaintext;
}

Bytes encrypt_asymmetric(const Bytes& plaintext, const Bytes& public_key) {
    BIO* bio = BIO_new_mem_buf(public_key.data(), public_key.size());
    EVP_PKEY* pkey = PEM_read_bio_PUBKEY(bio, NULL, NULL, NULL);
    BIO_free(bio);

    if (!pkey) {
        throw std::runtime_error("Failed to read public key");
    }

    EVP_PKEY_CTX* ctx = EVP_PKEY_CTX_new(pkey, NULL);
    if (!ctx) {
        EVP_PKEY_free(pkey);
        throw std::runtime_error("Failed to create encryption context");
    }

    if (EVP_PKEY_encrypt_init(ctx) <= 0) {
        EVP_PKEY_CTX_free(ctx);
        EVP_PKEY_free(pkey);
        throw std::runtime_error("Failed to init encryption");
    }

    if (EVP_PKEY_CTX_set_rsa_padding(ctx, RSA_PKCS1_OAEP_PADDING) <= 0) {
        EVP_PKEY_CTX_free(ctx);
        EVP_PKEY_free(pkey);
        throw std::runtime_error("Failed to set padding");
    }

    size_t outlen;
    if (EVP_PKEY_encrypt(ctx, NULL, &outlen, plaintext.data(), plaintext.size()) <= 0) {
        EVP_PKEY_CTX_free(ctx);
        EVP_PKEY_free(pkey);
        throw std::runtime_error("Failed to determine output length");
    }

    Bytes ciphertext(outlen);
    if (EVP_PKEY_encrypt(ctx, ciphertext.data(), &outlen, plaintext.data(), plaintext.size()) <= 0) {
        EVP_PKEY_CTX_free(ctx);
        EVP_PKEY_free(pkey);
        throw std::runtime_error("Failed to encrypt with public key");
    }

    ciphertext.resize(outlen);
    EVP_PKEY_CTX_free(ctx);
    EVP_PKEY_free(pkey);

    return ciphertext;
}

Bytes decrypt_asymmetric(const Bytes& ciphertext, const Bytes& private_key) {
    BIO* bio = BIO_new_mem_buf(private_key.data(), private_key.size());
    EVP_PKEY* pkey = PEM_read_bio_PrivateKey(bio, NULL, NULL, NULL);
    BIO_free(bio);

    if (!pkey) {
        throw std::runtime_error("Failed to read private key");
    }

    EVP_PKEY_CTX* ctx = EVP_PKEY_CTX_new(pkey, NULL);
    if (!ctx) {
        EVP_PKEY_free(pkey);
        throw std::runtime_error("Failed to create decryption context");
    }

    if (EVP_PKEY_decrypt_init(ctx) <= 0) {
        EVP_PKEY_CTX_free(ctx);
        EVP_PKEY_free(pkey);
        throw std::runtime_error("Failed to init decryption");
    }

    if (EVP_PKEY_CTX_set_rsa_padding(ctx, RSA_PKCS1_OAEP_PADDING) <= 0) {
        EVP_PKEY_CTX_free(ctx);
        EVP_PKEY_free(pkey);
        throw std::runtime_error("Failed to set padding");
    }

    size_t outlen;
    if (EVP_PKEY_decrypt(ctx, NULL, &outlen, ciphertext.data(), ciphertext.size()) <= 0) {
        EVP_PKEY_CTX_free(ctx);
        EVP_PKEY_free(pkey);
        throw std::runtime_error("Failed to determine output length");
    }

    Bytes plaintext(outlen);
    if (EVP_PKEY_decrypt(ctx, plaintext.data(), &outlen, ciphertext.data(), ciphertext.size()) <= 0) {
        EVP_PKEY_CTX_free(ctx);
        EVP_PKEY_free(pkey);
        throw std::runtime_error("Failed to decrypt with private key");
    }

    plaintext.resize(outlen);
    EVP_PKEY_CTX_free(ctx);
    EVP_PKEY_free(pkey);

    return plaintext;
}

Bytes derive_key(const std::string& password, const Bytes& salt, size_t key_length) {
    Bytes key(key_length);
    if (PKCS5_PBKDF2_HMAC(password.c_str(), password.length(),
                          salt.data(), salt.size(),
                          100000, // iterations
                          EVP_sha256(),
                          key_length, key.data()) != 1) {
        throw std::runtime_error("Failed to derive key");
    }
    return key;
}

Bytes hash_sha256(const Bytes& data) {
    Bytes hash(SHA256_DIGEST_LENGTH);
    SHA256(data.data(), data.size(), hash.data());
    return hash;
}

bool constant_time_compare(const Bytes& a, const Bytes& b) {
    if (a.size() != b.size()) {
        return false;
    }

    volatile uint8_t result = 0;
    for (size_t i = 0; i < a.size(); i++) {
        result |= a[i] ^ b[i];
    }

    return result == 0;
}

Bytes generate_file_key() {
    return generate_random_bytes(32); // 256 bits for AES-256
}

// SECURITY FIX: Store master key securely, not hardcoded
static Bytes master_key_storage;
static bool master_key_initialized = false;

bool init_master_key() {
    if (master_key_initialized) {
        return true;
    }

    // Try to load existing master key from secure file
    std::ifstream keyfile(".master_key", std::ios::binary | std::ios::ate);
    if (keyfile.is_open()) {
        // Load existing master key
        size_t size = keyfile.tellg();
        if (size != 32) {
            // Invalid master key size
            keyfile.close();
            return false;
        }
        keyfile.seekg(0, std::ios::beg);
        master_key_storage.resize(32);
        keyfile.read(reinterpret_cast<char*>(master_key_storage.data()), 32);
        keyfile.close();
        master_key_initialized = true;
        return true;
    }

    // Generate new master key from crypto-secure random
    master_key_storage = generate_random_bytes(32);

    // Save to file with restrictive permissions
    std::ofstream outfile(".master_key", std::ios::binary);
    if (!outfile.is_open()) {
        return false;
    }
    outfile.write(reinterpret_cast<const char*>(master_key_storage.data()), 32);
    outfile.close();

    // Set restrictive permissions (owner read/write only)
    chmod(".master_key", S_IRUSR | S_IWUSR);

    master_key_initialized = true;
    return true;
}

Bytes get_master_key() {
    if (!master_key_initialized) {
        throw std::runtime_error("Master key not initialized");
    }
    return master_key_storage;
}

void clear_master_key() {
    // SECURITY: Clear sensitive data from memory
    if (!master_key_storage.empty()) {
        // Overwrite with zeros
        volatile uint8_t* ptr = master_key_storage.data();
        for (size_t i = 0; i < master_key_storage.size(); i++) {
            ptr[i] = 0;
        }
        master_key_storage.clear();
    }
    master_key_initialized = false;
}

} // namespace bibifi::crypto
