#ifndef VIRTUAL_FS_H
#define VIRTUAL_FS_H

#include "../types.h"
#include <optional>
#include <vector>

namespace bibifi::fs {

// Initialize new filesystem
FileSystemMetadata init_filesystem();

// Node operations
FileNode create_file_node(const std::string& name, const Username& owner,
                         const NodeID& parent_id, const Bytes& content);
FileNode create_directory_node(const std::string& name, const Username& owner,
                               const NodeID& parent_id);

// Get node by ID
std::optional<FileNode> get_node(const NodeID& id, const FileSystemMetadata& metadata);

// Update node in metadata
bool update_node(const FileNode& node, FileSystemMetadata& metadata);

// Add node to metadata
bool add_node(const FileNode& node, FileSystemMetadata& metadata);

// List directory contents
std::vector<FileNode> list_directory(const NodeID& dir_id,
                                     const FileSystemMetadata& metadata);

// Find child node by name
std::optional<NodeID> find_child(const NodeID& parent_id,
                                 const std::string& name,
                                 const FileSystemMetadata& metadata);

// Resolve path from starting node
std::optional<NodeID> resolve_path(const NodeID& start_id,
                                   const std::string& path,
                                   const FileSystemMetadata& metadata,
                                   const User& user);

// Get display path for a node (for pwd command)
std::string get_display_path(const NodeID& node_id,
                            const FileSystemMetadata& metadata,
                            const User& user);

// Decrypt file content
Bytes decrypt_file_content(const FileNode& node, const User& user);

// Encrypt file content
void encrypt_file_content(FileNode& node, const Bytes& content);

// SECURITY FIX: Share file key with admin for admin read access
void share_with_admin(FileNode& node, const FileSystemMetadata& metadata);

} // namespace bibifi::fs

#endif // VIRTUAL_FS_H
