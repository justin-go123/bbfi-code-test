#include "storage.h"
#include "../crypto/encryption.h"
#include "../utils/serialization.h"
#include <fstream>
#include <sys/stat.h>
#include <sys/types.h>

namespace bibifi::fs {

bool init_storage() {
    // Create filesystem directory if it doesn't exist
    struct stat st;
    if (stat("filesystem", &st) != 0) {
        // Directory doesn't exist, create it
        if (mkdir("filesystem", 0755) != 0) {
            return false;
        }
    }
    return true;
}

bool save_metadata(const FileSystemMetadata& metadata) {
    try {
        // Serialize metadata
        Bytes serialized = bibifi::utils::serialize_metadata(metadata);

        // Encrypt with master key
        Bytes master_key = crypto::get_master_key();
        EncryptedData encrypted = crypto::encrypt_symmetric(serialized, master_key);

        // Combine nonce + ciphertext + tag for storage
        Bytes combined;
        bibifi::utils::write_bytes(combined, encrypted.nonce);
        bibifi::utils::write_bytes(combined, encrypted.ciphertext);
        bibifi::utils::write_bytes(combined, encrypted.tag);

        // Write to file
        std::ofstream file("filesystem/metadata.enc", std::ios::binary);
        if (!file.is_open()) {
            return false;
        }

        file.write(reinterpret_cast<const char*>(combined.data()), combined.size());
        file.close();

        return true;
    } catch (const std::exception&) {
        return false;
    }
}

std::optional<FileSystemMetadata> load_metadata() {
    try {
        std::ifstream file("filesystem/metadata.enc", std::ios::binary | std::ios::ate);
        if (!file.is_open()) {
            return std::nullopt;
        }

        size_t size = file.tellg();
        file.seekg(0, std::ios::beg);

        Bytes buffer(size);
        file.read(reinterpret_cast<char*>(buffer.data()), size);
        file.close();

        // Read nonce, ciphertext, tag
        size_t offset = 0;
        Bytes nonce = bibifi::utils::read_bytes(buffer, offset);
        Bytes ciphertext = bibifi::utils::read_bytes(buffer, offset);
        Bytes tag = bibifi::utils::read_bytes(buffer, offset);

        // Decrypt with master key
        Bytes master_key = crypto::get_master_key();
        EncryptedData encrypted{nonce, ciphertext, tag};
        Bytes decrypted = crypto::decrypt_symmetric(encrypted, master_key);

        // Deserialize metadata
        return bibifi::utils::deserialize_metadata(decrypted);
    } catch (const std::exception&) {
        return std::nullopt;
    }
}

bool filesystem_exists() {
    struct stat st;
    return (stat("filesystem/metadata.enc", &st) == 0 && S_ISREG(st.st_mode));
}

} // namespace bibifi::fs
