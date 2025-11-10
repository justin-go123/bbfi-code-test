#include "types.h"
#include "auth/authentication.h"
#include "auth/keyfile.h"
#include "filesystem/virtual_fs.h"
#include "filesystem/storage.h"
#include "commands/parser.h"
#include "commands/executor.h"
#include "crypto/encryption.h"
#include <iostream>
#include <string>
#include <ctime>

using namespace bibifi;

int main(int argc, char* argv[]) {
    // Check arguments
    if (argc != 2) {
        std::cerr << "Usage: " << argv[0] << " keyfile_name" << std::endl;
        return 1;
    }

    std::string keyfile_path = argv[1];

    // Initialize crypto library
    crypto::init_crypto();

    // SECURITY FIX: Initialize master key
    if (!crypto::init_master_key()) {
        std::cout << "Invalid keyfile" << std::endl;
        crypto::cleanup_crypto();
        return 1;
    }

    // Check if filesystem exists
    bool is_first_run = !fs::filesystem_exists();

    FileSystemMetadata metadata;

    if (is_first_run) {
        // Initialize filesystem
        if (!fs::init_storage()) {
            std::cout << "Invalid keyfile" << std::endl;
            crypto::cleanup_crypto();
            return 1;
        }

        metadata = fs::init_filesystem();

        // Create admin user
        if (!auth::create_user("admin", metadata)) {
            std::cout << "Invalid keyfile" << std::endl;
            crypto::cleanup_crypto();
            return 1;
        }

        // Save filesystem
        if (!fs::save_metadata(metadata)) {
            std::cout << "Invalid keyfile" << std::endl;
            crypto::cleanup_crypto();
            return 1;
        }
    } else {
        // Load existing filesystem
        auto meta_opt = fs::load_metadata();
        if (!meta_opt) {
            std::cout << "Invalid keyfile" << std::endl;
            crypto::cleanup_crypto();
            return 1;
        }
        metadata = *meta_opt;
    }

    // Authenticate user
    auto user_opt = auth::authenticate(keyfile_path, metadata);
    if (!user_opt) {
        std::cout << "Invalid keyfile" << std::endl;
        crypto::cleanup_crypto();
        return 1;
    }

    User user = *user_opt;
    std::cout << "Logged in as " << user.username << std::endl;

    // Create session
    Session session;
    session.current_user = user;
    
    // Set up root directory based on user type
    if (user.type == UserType::ADMIN) {
        // For admin: Create virtual root with /personal, /shared, and /users shortcuts
        // First check if admin virtual root already exists
        NodeID admin_virtual_root_id;
        bool found_virtual_root = false;
        
        for (const auto& [node_id, node] : metadata.nodes) {
            if (node.name == "admin_virtual_root" && node.owner == "admin") {
                admin_virtual_root_id = node_id;
                found_virtual_root = true;
                break;
            }
        }
        
        if (!found_virtual_root) {
            // Create virtual root for admin
            FileNode virtual_root;
            virtual_root.id = crypto::generate_uuid();
            virtual_root.name = "admin_virtual_root";
            virtual_root.type = NodeType::DIRECTORY;
            virtual_root.owner = "admin";
            virtual_root.parent_id = "";
            virtual_root.created_time = std::time(nullptr);
            virtual_root.modified_time = virtual_root.created_time;
            virtual_root.permissions["admin"] = Permission::READ_WRITE;
            
            // Add references to personal, shared, and users directories
            virtual_root.children.push_back(user.personal_node_id);
            virtual_root.children.push_back(user.shared_node_id);
            
            // Find global /users directory
            NodeID users_dir_id;
            for (const auto& [node_id, node] : metadata.nodes) {
                if (node.name == "users" && node.parent_id.empty()) {
                    virtual_root.children.push_back(node_id);
                    users_dir_id = node_id;
                    break;
                }
            }
            
            metadata.nodes[virtual_root.id] = virtual_root;
            admin_virtual_root_id = virtual_root.id;
            
            // Update personal, shared, and users parent IDs to point to virtual root
            metadata.nodes[user.personal_node_id].parent_id = admin_virtual_root_id;
            metadata.nodes[user.shared_node_id].parent_id = admin_virtual_root_id;
            if (!users_dir_id.empty()) {
                metadata.nodes[users_dir_id].parent_id = admin_virtual_root_id;
            }
            
            fs::save_metadata(metadata);
        }
        
        session.current_directory_id = admin_virtual_root_id;
    } else {
        // For regular users: Start at their /users/<username> directory
        session.current_directory_id = user.root_node_id;
    }

    // Command loop
    std::string line;
    while (true) {
        std::cout << "> ";
        std::cout.flush();

        if (!std::getline(std::cin, line)) {
            // EOF (Ctrl+D) or error
            std::cout << std::endl;
            break;
        }

        // Print newline so command output appears on its own line
        std::cout << std::endl;

        // Parse command
        Command cmd = commands::parse_command(line);

        // Execute command
        bool should_continue = commands::execute_command(cmd, session, metadata);

        // Save filesystem after each command that might modify it
        if (cmd.type == CommandType::MKDIR ||
            cmd.type == CommandType::MKFILE ||
            cmd.type == CommandType::SHARE ||
            cmd.type == CommandType::ADDUSER) {
            fs::save_metadata(metadata);
        }

        if (!should_continue) {
            break;
        }
    }

    // Save filesystem one last time
    fs::save_metadata(metadata);

    // SECURITY FIX: Clear master key from memory
    crypto::clear_master_key();

    // Cleanup
    crypto::cleanup_crypto();

    return 0;
}
