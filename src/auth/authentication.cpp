#include "authentication.h"
#include "keyfile.h"
#include "../crypto/encryption.h"
#include <ctime>

namespace bibifi::auth {

std::optional<User> authenticate(const std::string& keyfile_path,
                                 const FileSystemMetadata& metadata) {
    // Load keyfile
    auto keyfile_opt = load_keyfile(keyfile_path);
    if (!keyfile_opt) {
        return std::nullopt;
    }
    KeyFile keyfile = *keyfile_opt;

    // Validate keyfile structure
    if (!validate_keyfile_structure(keyfile)) {
        return std::nullopt;
    }

    // Get user from metadata
    auto user_it = metadata.users.find(keyfile.username);
    if (user_it == metadata.users.end()) {
        return std::nullopt;
    }

    User user = user_it->second;

    // Load public key
    auto public_key_opt = load_public_key(user.username);
    if (!public_key_opt) {
        return std::nullopt;
    }
    Bytes public_key = *public_key_opt;

    // Verify public key matches stored public key
    if (!crypto::constant_time_compare(public_key, user.public_key)) {
        return std::nullopt;
    }

    // Extract and decrypt private key from keyfile
    auto private_key_opt = extract_private_key(keyfile, public_key);
    if (!private_key_opt) {
        return std::nullopt;
    }

    // Set decrypted keys in user object
    user.public_key = public_key;
    user.private_key = *private_key_opt;

    return user;
}

bool create_user(const Username& username, FileSystemMetadata& metadata) {
    // Check if user already exists
    if (metadata.users.find(username) != metadata.users.end()) {
        return false;
    }

    // Generate key pair
    auto keypair = crypto::generate_key_pair();

    // Create user structure
    User user;
    user.username = username;
    user.type = (username == "admin") ? UserType::ADMIN : UserType::REGULAR;
    user.public_key = keypair.public_key;
    user.private_key = keypair.private_key;

    // Ensure global /users directory exists (created on first user)
    NodeID global_users_dir_id;
    bool users_dir_exists = false;
    
    // Find admin virtual root if it exists
    NodeID admin_virtual_root_id;
    for (const auto& [node_id, node] : metadata.nodes) {
        if (node.name == "admin_virtual_root" && node.owner == "admin") {
            admin_virtual_root_id = node_id;
            break;
        }
    }
    
    for (const auto& [node_id, node] : metadata.nodes) {
        // Look for /users directory - it may have parent_id empty OR point to admin_virtual_root
        if (node.name == "users" && 
            (node.parent_id.empty() || node.parent_id == admin_virtual_root_id)) {
            global_users_dir_id = node_id;
            users_dir_exists = true;
            break;
        }
    }

    if (!users_dir_exists) {
        // Create global /users directory
        FileNode users_dir;
        users_dir.id = crypto::generate_uuid();
        users_dir.name = "users";
        users_dir.type = NodeType::DIRECTORY;
        users_dir.owner = "admin";
        users_dir.parent_id = "";  // Top-level
        users_dir.created_time = std::time(nullptr);
        users_dir.modified_time = users_dir.created_time;
        users_dir.permissions["admin"] = Permission::READ;
        metadata.nodes[users_dir.id] = users_dir;
        global_users_dir_id = users_dir.id;
    }

    // Create user directory under /users/<username>
    FileNode user_dir_node;
    user_dir_node.id = crypto::generate_uuid();
    user_dir_node.name = username;
    user_dir_node.type = NodeType::DIRECTORY;
    user_dir_node.owner = username;
    user_dir_node.parent_id = global_users_dir_id;
    user_dir_node.created_time = std::time(nullptr);
    user_dir_node.modified_time = user_dir_node.created_time;
    user_dir_node.permissions[username] = Permission::READ_WRITE;
    if (username != "admin") {
        user_dir_node.permissions["admin"] = Permission::READ;
    }

    // Create personal directory under /users/<username>/personal
    FileNode personal_node;
    personal_node.id = crypto::generate_uuid();
    personal_node.name = "personal";
    personal_node.type = NodeType::DIRECTORY;
    personal_node.owner = username;
    personal_node.parent_id = user_dir_node.id;
    personal_node.created_time = std::time(nullptr);
    personal_node.modified_time = personal_node.created_time;
    personal_node.permissions[username] = Permission::READ_WRITE;
    if (username != "admin") {
        personal_node.permissions["admin"] = Permission::READ;
    }

    // Create shared directory under /users/<username>/shared
    FileNode shared_node;
    shared_node.id = crypto::generate_uuid();
    shared_node.name = "shared";
    shared_node.type = NodeType::DIRECTORY;
    shared_node.owner = username;
    shared_node.parent_id = user_dir_node.id;
    shared_node.created_time = std::time(nullptr);
    shared_node.modified_time = shared_node.created_time;
    shared_node.permissions[username] = Permission::READ;  // Read-only
    if (username != "admin") {
        shared_node.permissions["admin"] = Permission::READ;
    }

    // Link children to user directory
    user_dir_node.children.push_back(personal_node.id);
    user_dir_node.children.push_back(shared_node.id);

    // Add user directory to /users
    metadata.nodes[global_users_dir_id].children.push_back(user_dir_node.id);

    // Set node IDs in user (root points to /users/<username>)
    user.root_node_id = user_dir_node.id;
    user.personal_node_id = personal_node.id;
    user.shared_node_id = shared_node.id;

    // Add nodes to metadata
    metadata.nodes[user_dir_node.id] = user_dir_node;
    metadata.nodes[personal_node.id] = personal_node;
    metadata.nodes[shared_node.id] = shared_node;

    // Add user to metadata
    metadata.users[username] = user;

    // Create keyfile
    KeyFile keyfile = create_keyfile(username, keypair.private_key, keypair.public_key);
    std::string keyfile_name = username + "_keyfile";
    if (!save_keyfile(keyfile_name, keyfile)) {
        return false;
    }

    // Save public key
    if (!save_public_key(username, keypair.public_key)) {
        return false;
    }

    return true;
}

std::optional<User> get_user(const Username& username,
                             const FileSystemMetadata& metadata) {
    auto it = metadata.users.find(username);
    if (it == metadata.users.end()) {
        return std::nullopt;
    }
    return it->second;
}

bool verify_keyfile_matches_user(const KeyFile& keyfile, const User& user) {
    if (keyfile.username != user.username) {
        return false;
    }
    return true;
}

} // namespace bibifi::auth
