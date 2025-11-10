#ifndef TYPES_H
#define TYPES_H

#include <string>
#include <vector>
#include <map>
#include <cstdint>
#include <optional>
#include <memory>

namespace bibifi {

// Type aliases
using Bytes = std::vector<uint8_t>;
using NodeID = std::string;
using Username = std::string;

// Enums
enum class NodeType {
    FILE,
    DIRECTORY
};

enum class Permission {
    NONE,
    READ,
    READ_WRITE
};

enum class UserType {
    REGULAR,
    ADMIN
};

// User structure
struct User {
    Username username;
    UserType type;
    Bytes public_key;
    Bytes private_key;  // Decrypted in memory during session
    NodeID root_node_id;
    NodeID personal_node_id;
    NodeID shared_node_id;
};

// File/Directory node
struct FileNode {
    NodeID id;
    std::string name;  // Stored encrypted on disk, decrypted in memory
    NodeType type;
    Username owner;
    NodeID parent_id;
    std::vector<NodeID> children;  // For directories
    Bytes content;  // For files (decrypted in memory)
    Bytes encrypted_content;  // Encrypted content for disk storage
    Bytes file_key;  // Symmetric key for this file
    std::map<Username, Bytes> shared_encrypted_keys;  // file_key encrypted with each user's public key
    uint64_t created_time;
    uint64_t modified_time;
    std::map<Username, Permission> permissions;
};

// Keyfile structure (stored on disk)
struct KeyFile {
    uint32_t version;
    Username username;
    Bytes encrypted_private_key;
    Bytes salt;
    Bytes nonce;
    Bytes auth_tag;
};

// Filesystem metadata (stored encrypted on disk)
struct FileSystemMetadata {
    uint32_t version;
    Bytes master_salt;
    std::map<Username, User> users;
    std::map<NodeID, FileNode> nodes;
};

// Session state
struct Session {
    User current_user;
    NodeID current_directory_id;
    std::vector<std::string> path_components;
};

// Command structure
enum class CommandType {
    CD,
    PWD,
    LS,
    CAT,
    SHARE,
    MKDIR,
    MKFILE,
    EXIT,
    ADDUSER,
    INVALID
};

struct Command {
    CommandType type;
    std::vector<std::string> args;
};

// Encrypted data structure
struct EncryptedData {
    Bytes nonce;
    Bytes ciphertext;
    Bytes tag;
};

} // namespace bibifi

#endif // TYPES_H
