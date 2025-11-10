#include "executor.h"
#include "parser.h"
#include "../filesystem/virtual_fs.h"
#include "../filesystem/access_control.h"
#include "../auth/authentication.h"
#include "../auth/keyfile.h"
#include "../utils/path.h"
#include "../crypto/encryption.h"
#include <iostream>
#include <algorithm>

namespace bibifi::commands {

// Helper function to resolve a file path (with directory component) to the parent directory and filename
static std::pair<NodeID, std::string> resolve_file_path(const std::string& path,
                                                          const Session& session,
                                                          const FileSystemMetadata& metadata) {
    size_t last_slash = path.rfind('/');
    if (last_slash == std::string::npos) {
        // No slash, it's just a filename in current directory
        return {session.current_directory_id, path};
    }

    // Split into directory and filename
    std::string dir_path = path.substr(0, last_slash);
    std::string filename = path.substr(last_slash + 1);

    // Handle empty cases
    if (dir_path.empty()) {
        dir_path = "/";
    }
    if (filename.empty()) {
        // Path ends with /, invalid for file operations
        return {NodeID(), ""};
    }

    // Resolve directory path
    // For absolute paths, we need to find the actual root
    // For admin, this means starting from their current root (which could be the virtual root)
    // For regular users, this is their user root
    NodeID start_id;
    if (path[0] == '/') {
        // Absolute path - need to find the root
        // Start from current directory and traverse up to find root
        NodeID current = session.current_directory_id;
        NodeID root = current;
        
        // Traverse up to find root (node with empty parent_id)
        while (!current.empty()) {
            auto node_opt = bibifi::fs::get_node(current, metadata);
            if (!node_opt) break;
            
            if (node_opt->parent_id.empty()) {
                root = current;
                break;
            }
            root = current;
            current = node_opt->parent_id;
        }
        start_id = root;
    } else {
        start_id = session.current_directory_id;
    }
    
    auto resolved_dir = bibifi::fs::resolve_path(start_id, dir_path, metadata, session.current_user);

    if (!resolved_dir) {
        return {NodeID(), ""};
    }

    return {*resolved_dir, filename};
}

bool execute_command(const Command& cmd, Session& session,
                     FileSystemMetadata& metadata) {
    // Handle exit command
    if (cmd.type == CommandType::EXIT) {
        return false;
    }

    // Validate command
    if (!validate_command(cmd)) {
        std::cout << "Invalid Command" << std::endl;
        return true;
    }

    // Execute command
    try {
        switch (cmd.type) {
            case CommandType::CD:
                cmd_cd(cmd.args, session, metadata);
                break;
            case CommandType::PWD:
                cmd_pwd(cmd.args, session, metadata);
                break;
            case CommandType::LS:
                cmd_ls(cmd.args, session, metadata);
                break;
            case CommandType::CAT:
                cmd_cat(cmd.args, session, metadata);
                break;
            case CommandType::SHARE:
                cmd_share(cmd.args, session, metadata);
                break;
            case CommandType::MKDIR:
                cmd_mkdir(cmd.args, session, metadata);
                break;
            case CommandType::MKFILE:
                cmd_mkfile(cmd.args, session, metadata);
                break;
            case CommandType::ADDUSER:
                cmd_adduser(cmd.args, session, metadata);
                break;
            case CommandType::INVALID:
                std::cout << "Invalid Command" << std::endl;
                break;
            case CommandType::EXIT:
                // Already handled above
                break;
        }
    } catch (const std::exception&) {
        std::cout << "Invalid Command" << std::endl;
    }

    return true;
}

void cmd_cd(const std::vector<std::string>& args, Session& session,
            FileSystemMetadata& metadata) {
    std::string path = args[0];

    // Resolve path
    NodeID target_id;
    if (bibifi::utils::is_absolute(path)) {
        // Absolute path - need to find the effective root
        // For admin, this is the admin_virtual_root; for regular users, their user root
        NodeID start_id;
        
        if (session.current_user.type == UserType::ADMIN) {
            // Find admin virtual root
            bool found = false;
            for (const auto& [node_id, node] : metadata.nodes) {
                if (node.name == "admin_virtual_root" && node.owner == "admin") {
                    start_id = node_id;
                    found = true;
                    break;
                }
            }
            if (!found) {
                // Fallback to user root if virtual root not found
                start_id = session.current_user.root_node_id;
            }
        } else {
            // Regular user - use their user root
            start_id = session.current_user.root_node_id;
        }
        
        auto resolved = bibifi::fs::resolve_path(start_id, path, metadata, session.current_user);
        if (!resolved) {
            // Path doesn't exist, stay in current directory (no error message)
            return;
        }
        target_id = *resolved;
    } else {
        // Relative path from current directory
        auto resolved = bibifi::fs::resolve_path(session.current_directory_id,
                                                  path, metadata, session.current_user);
        if (!resolved) {
            // Path doesn't exist, stay in current directory (no error message)
            return;
        }
        target_id = *resolved;
    }

    // Check if target is a directory
    auto node_opt = bibifi::fs::get_node(target_id, metadata);
    if (!node_opt || node_opt->type != NodeType::DIRECTORY) {
        // Not a directory, stay in current directory
        return;
    }

    // Update current directory
    session.current_directory_id = target_id;
}

void cmd_pwd(const std::vector<std::string>& args, const Session& session,
             const FileSystemMetadata& metadata) {
    (void)args;  // Unused
    std::string path = bibifi::fs::get_display_path(session.current_directory_id,
                                                     metadata, session.current_user);
    std::cout << path << std::endl;
}

void cmd_ls(const std::vector<std::string>& args, const Session& session,
            const FileSystemMetadata& metadata) {
    (void)args;  // Unused

    // Always show . and ..
    std::cout << "d -> ." << std::endl;
    std::cout << "d -> .." << std::endl;

    // List children
    auto children = bibifi::fs::list_directory(session.current_directory_id, metadata);

    // Sort by name
    std::sort(children.begin(), children.end(),
              [](const FileNode& a, const FileNode& b) {
                  return a.name < b.name;
              });

    for (const auto& child : children) {
        char type = (child.type == NodeType::DIRECTORY) ? 'd' : 'f';
        std::cout << type << " -> " << child.name << std::endl;
    }
}

void cmd_cat(const std::vector<std::string>& args, const Session& session,
             const FileSystemMetadata& metadata) {
    std::string path = args[0];

    // Resolve the path to get directory and filename
    auto [dir_id, filename] = resolve_file_path(path, session, metadata);

    if (filename.empty() || dir_id.empty()) {
        std::cout << path << " doesn't exist" << std::endl;
        return;
    }

    // Validate filename (just the filename part, not the path)
    if (!bibifi::utils::is_valid_filename(filename)) {
        std::cout << path << " doesn't exist" << std::endl;
        return;
    }

    // Find file in the resolved directory
    auto file_id_opt = bibifi::fs::find_child(dir_id, filename, metadata);
    if (!file_id_opt) {
        std::cout << path << " doesn't exist" << std::endl;
        return;
    }

    auto file_opt = bibifi::fs::get_node(*file_id_opt, metadata);
    if (!file_opt) {
        std::cout << path << " doesn't exist" << std::endl;
        return;
    }

    // Check if it's a file
    if (file_opt->type != NodeType::FILE) {
        std::cout << path << " doesn't exist" << std::endl;
        return;
    }

    // Check read permission
    if (!bibifi::fs::can_read(session.current_user, *file_opt)) {
        std::cout << path << " doesn't exist" << std::endl;
        return;
    }

    // Decrypt and display content
    try {
        Bytes content = bibifi::fs::decrypt_file_content(*file_opt, session.current_user);
        std::string content_str(content.begin(), content.end());
        std::cout << content_str << std::endl;
    } catch (const std::exception&) {
        std::cout << "File " << path << " doesn't exist" << std::endl;
    }
}

void cmd_share(const std::vector<std::string>& args, Session& session,
               FileSystemMetadata& metadata) {
    std::string filename = args[0];
    std::string target_username = args[1];

    // Validate filename
    if (!bibifi::utils::is_valid_filename(filename)) {
        std::cout << "File " << filename << " doesn't exist" << std::endl;
        return;
    }

    // Find file in current directory
    auto file_id_opt = bibifi::fs::find_child(session.current_directory_id,
                                               filename, metadata);
    if (!file_id_opt) {
        std::cout << "File " << filename << " doesn't exist" << std::endl;
        return;
    }

    auto file_opt = bibifi::fs::get_node(*file_id_opt, metadata);
    if (!file_opt) {
        std::cout << "File " << filename << " doesn't exist" << std::endl;
        return;
    }

    // Check if it's a file (not directory)
    if (file_opt->type != NodeType::FILE) {
        std::cout << "File " << filename << " doesn't exist" << std::endl;
        return;
    }

    // Check if user can share this file
    if (!bibifi::fs::can_share(session.current_user, *file_opt)) {
        std::cout << "File " << filename << " doesn't exist" << std::endl;
        return;
    }

    // Check if target user exists
    auto target_user_opt = bibifi::auth::get_user(target_username, metadata);
    if (!target_user_opt) {
        std::cout << "User " << target_username << " doesn't exist" << std::endl;
        return;
    }

    User target_user = *target_user_opt;

    // Create or find "from_<owner>" directory in target's shared folder
    std::string from_dir_name = "from_" + session.current_user.username;
    auto from_dir_id_opt = bibifi::fs::find_child(target_user.shared_node_id,
                                                   from_dir_name, metadata);

    NodeID from_dir_id;
    if (!from_dir_id_opt) {
        // Create the from_<owner> directory
        FileNode from_dir = bibifi::fs::create_directory_node(from_dir_name,
                                                               target_username,
                                                               target_user.shared_node_id);
        from_dir.permissions[target_username] = Permission::READ;
        bibifi::fs::add_node(from_dir, metadata);
        from_dir_id = from_dir.id;

        // Add to parent's children
        auto shared_node_opt = bibifi::fs::get_node(target_user.shared_node_id, metadata);
        if (shared_node_opt) {
            FileNode shared_node = *shared_node_opt;
            shared_node.children.push_back(from_dir_id);
            bibifi::fs::update_node(shared_node, metadata);
        }
    } else {
        from_dir_id = *from_dir_id_opt;
    }

    // Add file to shared keys and permissions
    FileNode file_node = *file_opt;

    // Load target user's public key
    auto target_pubkey_opt = bibifi::auth::load_public_key(target_username);
    if (!target_pubkey_opt) {
        std::cout << "User " << target_username << " doesn't exist" << std::endl;
        return;
    }

    // Encrypt file key with target user's public key
    Bytes encrypted_file_key = crypto::encrypt_asymmetric(file_node.file_key,
                                                           *target_pubkey_opt);
    file_node.shared_encrypted_keys[target_username] = encrypted_file_key;
    file_node.permissions[target_username] = Permission::READ;

    // Update file node
    bibifi::fs::update_node(file_node, metadata);

    // Add file to target's from_<owner> directory (create link)
    auto from_dir_opt = bibifi::fs::get_node(from_dir_id, metadata);
    if (from_dir_opt) {
        FileNode from_dir = *from_dir_opt;
        // Check if already in children
        bool already_shared = false;
        for (const auto& child_id : from_dir.children) {
            if (child_id == file_node.id) {
                already_shared = true;
                break;
            }
        }
        if (!already_shared) {
            from_dir.children.push_back(file_node.id);
            bibifi::fs::update_node(from_dir, metadata);
        }
    }

    // No output on success
}

void cmd_mkdir(const std::vector<std::string>& args, Session& session,
               FileSystemMetadata& metadata) {
    std::string dirname = args[0];

    // Validate directory name
    if (!bibifi::utils::is_valid_filename(dirname)) {
        std::cout << "Invalid Command" << std::endl;
        return;
    }

    // Get current directory
    auto current_dir_opt = bibifi::fs::get_node(session.current_directory_id, metadata);
    if (!current_dir_opt) {
        std::cout << "Invalid Command" << std::endl;
        return;
    }

    // Check if user can create in this directory
    if (!bibifi::fs::can_create_in(session.current_user, *current_dir_opt, metadata)) {
        std::cout << "Forbidden" << std::endl;
        return;
    }

    // Check if directory already exists
    auto existing_opt = bibifi::fs::find_child(session.current_directory_id,
                                                dirname, metadata);
    if (existing_opt) {
        std::cout << "Directory " << dirname << " already exists" << std::endl;
        return;
    }

    // Create directory
    FileNode new_dir = bibifi::fs::create_directory_node(dirname,
                                                          session.current_user.username,
                                                          session.current_directory_id);
    bibifi::fs::add_node(new_dir, metadata);

    // Add to parent's children
    FileNode current_dir = *current_dir_opt;
    current_dir.children.push_back(new_dir.id);
    bibifi::fs::update_node(current_dir, metadata);

    // No output on success
}

void cmd_mkfile(const std::vector<std::string>& args, Session& session,
                FileSystemMetadata& metadata) {
    std::string path = args[0];
    std::string content = args[1];

    // Resolve the path to get directory and filename
    auto [dir_id, filename] = resolve_file_path(path, session, metadata);

    if (filename.empty() || dir_id.empty()) {
        std::cout << "Invalid Command" << std::endl;
        return;
    }

    // Validate filename (just the filename part, not the path)
    if (!bibifi::utils::is_valid_filename(filename)) {
        std::cout << "Invalid Command" << std::endl;
        return;
    }

    // SECURITY: Limit content size to prevent DoS (100MB max)
    const size_t MAX_FILE_SIZE = 100 * 1024 * 1024;  // 100 MB
    if (content.size() > MAX_FILE_SIZE) {
        std::cout << "Invalid Command" << std::endl;
        return;
    }

    // Get target directory
    auto target_dir_opt = bibifi::fs::get_node(dir_id, metadata);
    if (!target_dir_opt) {
        std::cout << "Invalid Command" << std::endl;
        return;
    }

    // Check if user can create in this directory
    if (!bibifi::fs::can_create_in(session.current_user, *target_dir_opt, metadata)) {
        std::cout << "Forbidden" << std::endl;
        return;
    }

    // Check if file already exists
    auto existing_opt = bibifi::fs::find_child(dir_id, filename, metadata);

    if (existing_opt) {
        // File exists, update content
        auto file_opt = bibifi::fs::get_node(*existing_opt, metadata);
        if (!file_opt || file_opt->type != NodeType::FILE) {
            std::cout << "Invalid Command" << std::endl;
            return;
        }

        // Check write permission
        if (!bibifi::fs::can_write(session.current_user, *file_opt, metadata)) {
            std::cout << "Forbidden" << std::endl;
            return;
        }

        // Update file content
        FileNode file_node = *file_opt;
        Bytes content_bytes(content.begin(), content.end());
        bibifi::fs::encrypt_file_content(file_node, content_bytes);
        // SECURITY FIX: Re-share with admin after update
        bibifi::fs::share_with_admin(file_node, metadata);
        bibifi::fs::update_node(file_node, metadata);
    } else {
        // Create new file
        Bytes content_bytes(content.begin(), content.end());
        FileNode new_file = bibifi::fs::create_file_node(filename,
                                                          session.current_user.username,
                                                          dir_id,
                                                          content_bytes);
        // SECURITY FIX: Share with admin for read access
        bibifi::fs::share_with_admin(new_file, metadata);
        bibifi::fs::add_node(new_file, metadata);

        // Add to parent's children
        FileNode target_dir = *target_dir_opt;
        target_dir.children.push_back(new_file.id);
        bibifi::fs::update_node(target_dir, metadata);
    }

    // No output on success
}

void cmd_adduser(const std::vector<std::string>& args, const Session& session,
                 FileSystemMetadata& metadata) {
    std::string username = args[0];

    // Check if user is admin
    if (!bibifi::fs::is_admin(session.current_user)) {
        std::cout << "Invalid Command" << std::endl;
        return;
    }

    // SECURITY: Validate username
    if (username.empty() || username.length() > 255) {
        std::cout << "Invalid Command" << std::endl;
        return;
    }

    // SECURITY: Only allow alphanumeric usernames and underscores
    for (char c : username) {
        if (!std::isalnum(static_cast<unsigned char>(c)) && c != '_' && c != '-') {
            std::cout << "Invalid Command" << std::endl;
            return;
        }
    }

    // Check if user already exists
    if (metadata.users.find(username) != metadata.users.end()) {
        std::cout << "User " << username << " already exists" << std::endl;
        return;
    }

    // Create user
    if (!bibifi::auth::create_user(username, metadata)) {
        std::cout << "Invalid Command" << std::endl;
        return;
    }

    // No output on success
}

} // namespace bibifi::commands
