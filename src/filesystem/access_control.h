#ifndef ACCESS_CONTROL_H
#define ACCESS_CONTROL_H

#include "../types.h"
#include <string>

namespace bibifi::fs {

// Check if user can read node
bool can_read(const User& user, const FileNode& node);

// Check if user can write to node
bool can_write(const User& user, const FileNode& node, const FileSystemMetadata& metadata);

// Check if user can delete node
bool can_delete(const User& user, const FileNode& node);

// Check if user can share node
bool can_share(const User& user, const FileNode& node);

// Check if path is in personal directory
bool is_personal_path(const std::string& path);

// Check if path is in shared directory
bool is_shared_path(const std::string& path);

// Check if path is root
bool is_root_path(const std::string& path);

// Check if user can create file/dir at this node
bool can_create_in(const User& user, const FileNode& parent, const FileSystemMetadata& metadata);

// Check if admin user
bool is_admin(const User& user);

} // namespace bibifi::fs

#endif // ACCESS_CONTROL_H
