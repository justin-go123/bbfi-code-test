#ifndef KEYFILE_H
#define KEYFILE_H

#include "../types.h"
#include <optional>
#include <string>

namespace bibifi::auth {

// Save keyfile to disk
bool save_keyfile(const std::string& filename, const KeyFile& keyfile);

// Load keyfile from disk
std::optional<KeyFile> load_keyfile(const std::string& filename);

// Create new keyfile for user (encrypts private key)
KeyFile create_keyfile(const Username& username, const Bytes& private_key, const Bytes& public_key);

// Validate keyfile structure
bool validate_keyfile_structure(const KeyFile& keyfile);

// Decrypt and extract private key from keyfile
std::optional<Bytes> extract_private_key(const KeyFile& keyfile, const Bytes& public_key);

// Save public key to public_keys directory
bool save_public_key(const Username& username, const Bytes& public_key);

// Load public key from public_keys directory
std::optional<Bytes> load_public_key(const Username& username);

} // namespace bibifi::auth

#endif // KEYFILE_H
