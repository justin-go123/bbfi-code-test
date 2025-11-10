#include "keyfile.h"
#include "../crypto/encryption.h"
#include "../utils/serialization.h"
#include <fstream>
#include <sys/stat.h>
#include <sys/types.h>

namespace bibifi::auth {

bool save_keyfile(const std::string& filename, const KeyFile& keyfile) {
    try {
        Bytes serialized = bibifi::utils::serialize_keyfile(keyfile);

        std::ofstream file(filename, std::ios::binary);
        if (!file.is_open()) {
            return false;
        }

        file.write(reinterpret_cast<const char*>(serialized.data()), serialized.size());
        file.close();

        // Set restrictive permissions (owner read/write only)
        chmod(filename.c_str(), S_IRUSR | S_IWUSR);

        return true;
    } catch (const std::exception&) {
        return false;
    }
}

std::optional<KeyFile> load_keyfile(const std::string& filename) {
    try {
        std::ifstream file(filename, std::ios::binary | std::ios::ate);
        if (!file.is_open()) {
            return std::nullopt;
        }

        size_t size = file.tellg();
        file.seekg(0, std::ios::beg);

        Bytes buffer(size);
        file.read(reinterpret_cast<char*>(buffer.data()), size);
        file.close();

        return bibifi::utils::deserialize_keyfile(buffer);
    } catch (const std::exception&) {
        return std::nullopt;
    }
}

KeyFile create_keyfile(const Username& username, const Bytes& private_key, const Bytes& public_key) {
    KeyFile keyfile;
    keyfile.version = 1;
    keyfile.username = username;

    // Generate salt for key derivation
    keyfile.salt = crypto::generate_random_bytes(32);

    // Derive encryption key from username + public key hash
    // This ties the keyfile to the specific public key
    Bytes key_material = public_key;
    key_material.insert(key_material.end(), username.begin(), username.end());
    Bytes derived_key = crypto::hash_sha256(key_material);

    // Encrypt private key
    EncryptedData encrypted = crypto::encrypt_symmetric(private_key, derived_key);
    keyfile.encrypted_private_key = encrypted.ciphertext;
    keyfile.nonce = encrypted.nonce;
    keyfile.auth_tag = encrypted.tag;

    return keyfile;
}

bool validate_keyfile_structure(const KeyFile& keyfile) {
    if (keyfile.version != 1) {
        return false;
    }
    if (keyfile.username.empty()) {
        return false;
    }
    if (keyfile.encrypted_private_key.empty()) {
        return false;
    }
    if (keyfile.salt.empty()) {
        return false;
    }
    if (keyfile.nonce.empty()) {
        return false;
    }
    if (keyfile.auth_tag.empty()) {
        return false;
    }
    return true;
}

std::optional<Bytes> extract_private_key(const KeyFile& keyfile, const Bytes& public_key) {
    try {
        // Derive decryption key from username + public key hash
        Bytes key_material = public_key;
        key_material.insert(key_material.end(), keyfile.username.begin(), keyfile.username.end());
        Bytes derived_key = crypto::hash_sha256(key_material);

        // Decrypt private key
        EncryptedData encrypted;
        encrypted.ciphertext = keyfile.encrypted_private_key;
        encrypted.nonce = keyfile.nonce;
        encrypted.tag = keyfile.auth_tag;

        Bytes private_key = crypto::decrypt_symmetric(encrypted, derived_key);
        return private_key;
    } catch (const std::exception&) {
        return std::nullopt;
    }
}

bool save_public_key(const Username& username, const Bytes& public_key) {
    try {
        // Create public_keys directory if it doesn't exist
        mkdir("public_keys", 0755);

        std::string filename = "public_keys/" + username + ".pub";
        std::ofstream file(filename, std::ios::binary);
        if (!file.is_open()) {
            return false;
        }

        file.write(reinterpret_cast<const char*>(public_key.data()), public_key.size());
        file.close();

        return true;
    } catch (const std::exception&) {
        return false;
    }
}

std::optional<Bytes> load_public_key(const Username& username) {
    try {
        std::string filename = "public_keys/" + username + ".pub";
        std::ifstream file(filename, std::ios::binary | std::ios::ate);
        if (!file.is_open()) {
            return std::nullopt;
        }

        size_t size = file.tellg();
        file.seekg(0, std::ios::beg);

        Bytes buffer(size);
        file.read(reinterpret_cast<char*>(buffer.data()), size);
        file.close();

        return buffer;
    } catch (const std::exception&) {
        return std::nullopt;
    }
}

} // namespace bibifi::auth
