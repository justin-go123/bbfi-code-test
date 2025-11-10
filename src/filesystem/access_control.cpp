#include "access_control.h"
#include "../utils/path.h"

namespace bibifi::fs {

bool is_admin(const User& user) {
    return user.type == UserType::ADMIN;
}

bool can_read(const User& user, const FileNode& node) {
    // Admin can read everything
    if (is_admin(user)) {
        return true;
    }

    // Owner can read
    if (node.owner == user.username) {
        return true;
    }

    // Check if file is shared with user
    auto perm_it = node.permissions.find(user.username);
    if (perm_it != node.permissions.end()) {
        return perm_it->second == Permission::READ ||
               perm_it->second == Permission::READ_WRITE;
    }

    return false;
}

bool can_write(const User& user, const FileNode& node, const FileSystemMetadata& metadata) {
    // Admin can write to own files only (not other users' files based on spec)
    // Actually, spec says admin has READ access, not write
    // Let's allow admin to write to their own files only

    // Owner can write if it's not in a read-only location
    if (node.owner != user.username) {
        return false;
    }

    // Check if node is in a read-only location
    // Trace back to root to determine path
    std::string node_id = node.id;
    std::vector<std::string> path_parts;

    while (!node_id.empty()) {
        auto it = metadata.nodes.find(node_id);
        if (it == metadata.nodes.end()) {
            break;
        }
        const FileNode& current = it->second;
        if (!current.parent_id.empty()) {
            path_parts.insert(path_parts.begin(), current.name);
        }
        node_id = current.parent_id;
    }

    // Check if path indicates shared directory
    if (!path_parts.empty() && path_parts[0] == "shared") {
        return false;  // Shared is read-only
    }

    return true;
}

bool can_delete(const User& user, const FileNode& node) {
    // Only owner can delete
    if (node.owner != user.username) {
        return false;
    }
    return true;
}

bool can_share(const User& user, const FileNode& node) {
    // Only owner can share
    if (node.owner != user.username) {
        return false;
    }

    // Can only share files, not directories
    if (node.type == NodeType::DIRECTORY) {
        return false;
    }

    return true;
}

bool is_personal_path(const std::string& path) {
    return bibifi::utils::is_personal_path(path);
}

bool is_shared_path(const std::string& path) {
    return bibifi::utils::is_shared_path(path);
}

bool is_root_path(const std::string& path) {
    return bibifi::utils::is_root_path(path);
}

bool can_create_in(const User& user, const FileNode& parent, const FileSystemMetadata& metadata) {
    // Cannot create in root (user's root or admin virtual root)
    if (parent.id == user.root_node_id) {
        return false;
    }
    
    // For admin, also check for virtual root
    if (user.type == UserType::ADMIN && parent.name == "admin_virtual_root") {
        return false;
    }

    // Cannot create in shared
    if (parent.id == user.shared_node_id) {
        return false;
    }

    // Check if parent is under shared directory
    std::string node_id = parent.id;
    while (!node_id.empty()) {
        if (node_id == user.shared_node_id) {
            return false;  // Under shared directory
        }
        auto it = metadata.nodes.find(node_id);
        if (it == metadata.nodes.end()) {
            break;
        }
        node_id = it->second.parent_id;
    }

    // Admin cannot create in other users' directories
    if (user.type == UserType::ADMIN && parent.owner != user.username) {
        return false;
    }

    // Must be owner of parent directory
    if (parent.owner != user.username) {
        return false;
    }

    return true;
}

} // namespace bibifi::fs
