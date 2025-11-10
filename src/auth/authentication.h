#ifndef AUTHENTICATION_H
#define AUTHENTICATION_H

#include "../types.h"
#include <optional>
#include <string>

namespace bibifi::auth {

// Authenticate user with keyfile
// Returns User with decrypted private key if successful
std::optional<User> authenticate(const std::string& keyfile_path,
                                 const FileSystemMetadata& metadata);

// Create new user (admin only)
// Generates keys, creates keyfile, and updates metadata
bool create_user(const Username& username, FileSystemMetadata& metadata);

// Get user by username from metadata
std::optional<User> get_user(const Username& username,
                             const FileSystemMetadata& metadata);

// Verify keyfile matches user's public key
bool verify_keyfile_matches_user(const KeyFile& keyfile, const User& user);

} // namespace bibifi::auth

#endif // AUTHENTICATION_H
