#include "virtual_fs.h"
#include "access_control.h"
#include "../crypto/encryption.h"
#include "../utils/path.h"
#include "../utils/serialization.h"
#include <ctime>
#include <algorithm>
#include <stdexcept>

namespace bibifi::fs {

FileSystemMetadata init_filesystem() {
    FileSystemMetadata metadata;
    metadata.version = 1;
    metadata.master_salt = crypto::generate_random_bytes(32);
    return metadata;
}

FileNode create_file_node(const std::string& name, const Username& owner,
                         const NodeID& parent_id, const Bytes& content) {
    FileNode node;
    node.id = crypto::generate_uuid();
    node.name = name;
    node.type = NodeType::FILE;
    node.owner = owner;
    node.parent_id = parent_id;
    node.created_time = std::time(nullptr);
    node.modified_time = node.created_time;
    node.permissions[owner] = Permission::READ_WRITE;

    // Encrypt content
    node.file_key = crypto::generate_file_key();
    EncryptedData encrypted = crypto::encrypt_symmetric(content, node.file_key);

    // Store encrypted content
    node.encrypted_content.clear();
    bibifi::utils::write_bytes(node.encrypted_content, encrypted.nonce);
    bibifi::utils::write_bytes(node.encrypted_content, encrypted.ciphertext);
    bibifi::utils::write_bytes(node.encrypted_content, encrypted.tag);

    return node;
}

FileNode create_directory_node(const std::string& name, const Username& owner,
                               const NodeID& parent_id) {
    FileNode node;
    node.id = crypto::generate_uuid();
    node.name = name;
    node.type = NodeType::DIRECTORY;
    node.owner = owner;
    node.parent_id = parent_id;
    node.created_time = std::time(nullptr);
    node.modified_time = node.created_time;
    node.permissions[owner] = Permission::READ_WRITE;
    return node;
}

std::optional<FileNode> get_node(const NodeID& id, const FileSystemMetadata& metadata) {
    auto it = metadata.nodes.find(id);
    if (it == metadata.nodes.end()) {
        return std::nullopt;
    }
    return it->second;
}

bool update_node(const FileNode& node, FileSystemMetadata& metadata) {
    metadata.nodes[node.id] = node;
    return true;
}

bool add_node(const FileNode& node, FileSystemMetadata& metadata) {
    if (metadata.nodes.find(node.id) != metadata.nodes.end()) {
        return false;  // Already exists
    }
    metadata.nodes[node.id] = node;
    return true;
}

std::vector<FileNode> list_directory(const NodeID& dir_id,
                                     const FileSystemMetadata& metadata) {
    std::vector<FileNode> result;

    auto node_opt = get_node(dir_id, metadata);
    if (!node_opt || node_opt->type != NodeType::DIRECTORY) {
        return result;
    }

    for (const auto& child_id : node_opt->children) {
        auto child_opt = get_node(child_id, metadata);
        if (child_opt) {
            result.push_back(*child_opt);
        }
    }

    return result;
}

std::optional<NodeID> find_child(const NodeID& parent_id,
                                 const std::string& name,
                                 const FileSystemMetadata& metadata) {
    auto parent_opt = get_node(parent_id, metadata);
    if (!parent_opt || parent_opt->type != NodeType::DIRECTORY) {
        return std::nullopt;
    }

    for (const auto& child_id : parent_opt->children) {
        auto child_opt = get_node(child_id, metadata);
        if (child_opt && child_opt->name == name) {
            return child_id;
        }
    }

    return std::nullopt;
}

std::optional<NodeID> resolve_path(const NodeID& start_id,
                                   const std::string& path,
                                   const FileSystemMetadata& metadata,
                                   const User& user) {
    if (path.empty() || path == "/") {
        // For admin, return the virtual root; for regular users, return their user root
        if (user.type == UserType::ADMIN) {
            // Find admin virtual root
            for (const auto& [node_id, node] : metadata.nodes) {
                if (node.name == "admin_virtual_root" && node.owner == "admin") {
                    return node_id;
                }
            }
        }
        return user.root_node_id;
    }

    std::vector<std::string> components = bibifi::utils::split_path(path);
    NodeID current_id = start_id;
    
    // Find the effective root (admin virtual root for admin, user root for others)
    NodeID effective_root = user.root_node_id;
    if (user.type == UserType::ADMIN) {
        for (const auto& [node_id, node] : metadata.nodes) {
            if (node.name == "admin_virtual_root" && node.owner == "admin") {
                effective_root = node_id;
                break;
            }
        }
    }

    for (const auto& comp : components) {
        if (comp == ".") {
            continue;  // Stay in current directory
        } else if (comp == "..") {
            // Check if we're at the effective root
            if (current_id == effective_root) {
                // Already at root, stay here
                continue;
            }

            // Get current node
            auto node_opt = get_node(current_id, metadata);
            if (!node_opt) {
                return std::nullopt;
            }

            // Check if parent exists
            if (node_opt->parent_id.empty()) {
                // No parent, stay here
                continue;
            }

            // Move to parent, but don't go above effective root
            NodeID parent_id = node_opt->parent_id;
            
            // Check if parent is the effective root or below it
            if (parent_id == effective_root) {
                current_id = effective_root;
            } else {
                // Verify parent is reachable from effective root
                NodeID check_id = parent_id;
                bool is_valid = false;
                
                // Trace up from parent to see if we can reach effective root
                while (!check_id.empty()) {
                    if (check_id == effective_root) {
                        is_valid = true;
                        break;
                    }
                    auto check_node = get_node(check_id, metadata);
                    if (!check_node) break;
                    check_id = check_node->parent_id;
                }
                
                if (is_valid) {
                    current_id = parent_id;
                }
                // If parent is not valid, stay in current directory
            }
        } else {
            // Find child with this name
            auto child_id_opt = find_child(current_id, comp, metadata);
            if (!child_id_opt) {
                return std::nullopt;  // Path doesn't exist
            }
            current_id = *child_id_opt;
        }
    }

    return current_id;
}

std::string get_display_path(const NodeID& node_id,
                            const FileSystemMetadata& metadata,
                            const User& user) {
    std::vector<std::string> path_parts;
    NodeID current_id = node_id;
    
    // Special handling for admin virtual root
    auto current_node_opt = get_node(current_id, metadata);
    if (current_node_opt && current_node_opt->name == "admin_virtual_root") {
        return "/";
    }

    // For admin, find the virtual root
    NodeID admin_virtual_root_id;
    bool has_virtual_root = false;
    if (user.type == UserType::ADMIN) {
        for (const auto& [nid, node] : metadata.nodes) {
            if (node.name == "admin_virtual_root" && node.owner == "admin") {
                admin_virtual_root_id = nid;
                has_virtual_root = true;
                break;
            }
        }
    }

    while (!current_id.empty()) {
        auto node_opt = get_node(current_id, metadata);
        if (!node_opt) {
            break;
        }
        
        // Stop at admin virtual root
        if (has_virtual_root && current_id == admin_virtual_root_id) {
            break;
        }
        
        // Stop at user's actual root for regular users
        if (current_id == user.root_node_id && user.type != UserType::ADMIN) {
            break;
        }
        
        // Skip the admin_virtual_root name in path
        if (node_opt->name != "admin_virtual_root") {
            path_parts.insert(path_parts.begin(), node_opt->name);
        }
        
        current_id = node_opt->parent_id;
    }

    if (path_parts.empty()) {
        return "/";
    }

    return "/" + bibifi::utils::join_path(path_parts).substr(1);  // Remove double /
}

Bytes decrypt_file_content(const FileNode& node, const User& user) {
    if (node.type != NodeType::FILE) {
        return Bytes();
    }

    // Get the file key
    Bytes file_key;

    // Check if user is owner
    if (node.owner == user.username) {
        file_key = node.file_key;
    } else {
        // Check if file is shared with user
        auto shared_it = node.shared_encrypted_keys.find(user.username);
        if (shared_it != node.shared_encrypted_keys.end()) {
            // Decrypt the file key with user's private key
            file_key = crypto::decrypt_asymmetric(shared_it->second, user.private_key);
        } else {
            throw std::runtime_error("User does not have access to file");
        }
    }

    // Decrypt content
    size_t offset = 0;
    Bytes nonce = bibifi::utils::read_bytes(node.encrypted_content, offset);
    Bytes ciphertext = bibifi::utils::read_bytes(node.encrypted_content, offset);
    Bytes tag = bibifi::utils::read_bytes(node.encrypted_content, offset);

    EncryptedData encrypted{nonce, ciphertext, tag};
    return crypto::decrypt_symmetric(encrypted, file_key);
}

void encrypt_file_content(FileNode& node, const Bytes& content) {
    // Generate new file key if not exists
    if (node.file_key.empty()) {
        node.file_key = crypto::generate_file_key();
    }

    // Encrypt content
    EncryptedData encrypted = crypto::encrypt_symmetric(content, node.file_key);

    // Store encrypted content
    node.encrypted_content.clear();
    bibifi::utils::write_bytes(node.encrypted_content, encrypted.nonce);
    bibifi::utils::write_bytes(node.encrypted_content, encrypted.ciphertext);
    bibifi::utils::write_bytes(node.encrypted_content, encrypted.tag);

    node.modified_time = std::time(nullptr);
}

// SECURITY FIX: Share file key with admin for full read access
void share_with_admin(FileNode& node, const FileSystemMetadata& metadata) {
    // Skip if owner is admin
    if (node.owner == "admin") {
        return;
    }

    // Find admin user
    auto admin_it = metadata.users.find("admin");
    if (admin_it == metadata.users.end()) {
        // No admin user yet (during initial setup)
        return;
    }

    const User& admin = admin_it->second;

    // Encrypt file key with admin's public key
    try {
        Bytes encrypted_file_key = crypto::encrypt_asymmetric(node.file_key, admin.public_key);
        node.shared_encrypted_keys["admin"] = encrypted_file_key;
        node.permissions["admin"] = Permission::READ;
    } catch (const std::exception&) {
        // If encryption fails, continue without admin access
        // This shouldn't happen in normal operation
    }
}

} // namespace bibifi::fs
