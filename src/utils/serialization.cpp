#include "serialization.h"
#include <cstring>
#include <stdexcept>

namespace bibifi::utils {

void write_uint32(Bytes& buffer, uint32_t value) {
    uint8_t bytes[4];
    bytes[0] = (value >> 24) & 0xFF;
    bytes[1] = (value >> 16) & 0xFF;
    bytes[2] = (value >> 8) & 0xFF;
    bytes[3] = value & 0xFF;
    buffer.insert(buffer.end(), bytes, bytes + 4);
}

void write_uint64(Bytes& buffer, uint64_t value) {
    uint8_t bytes[8];
    for (int i = 7; i >= 0; i--) {
        bytes[i] = value & 0xFF;
        value >>= 8;
    }
    buffer.insert(buffer.end(), bytes, bytes + 8);
}

void write_string(Bytes& buffer, const std::string& str) {
    write_uint32(buffer, str.size());
    buffer.insert(buffer.end(), str.begin(), str.end());
}

void write_bytes(Bytes& buffer, const Bytes& data) {
    write_uint32(buffer, data.size());
    buffer.insert(buffer.end(), data.begin(), data.end());
}

uint32_t read_uint32(const Bytes& buffer, size_t& offset) {
    if (offset + 4 > buffer.size()) {
        throw std::runtime_error("Buffer underflow reading uint32");
    }
    uint32_t value = (static_cast<uint32_t>(buffer[offset]) << 24) |
                     (static_cast<uint32_t>(buffer[offset + 1]) << 16) |
                     (static_cast<uint32_t>(buffer[offset + 2]) << 8) |
                     static_cast<uint32_t>(buffer[offset + 3]);
    offset += 4;
    return value;
}

uint64_t read_uint64(const Bytes& buffer, size_t& offset) {
    if (offset + 8 > buffer.size()) {
        throw std::runtime_error("Buffer underflow reading uint64");
    }
    uint64_t value = 0;
    for (int i = 0; i < 8; i++) {
        value = (value << 8) | buffer[offset + i];
    }
    offset += 8;
    return value;
}

std::string read_string(const Bytes& buffer, size_t& offset) {
    uint32_t length = read_uint32(buffer, offset);

    // SECURITY FIX: Check for integer overflow before addition
    if (length > buffer.size() || offset > buffer.size() - length) {
        throw std::runtime_error("Buffer underflow reading string");
    }

    // SECURITY FIX: Limit string size to prevent DoS (10MB max)
    const uint32_t MAX_STRING_SIZE = 10 * 1024 * 1024;
    if (length > MAX_STRING_SIZE) {
        throw std::runtime_error("String size exceeds maximum allowed");
    }

    std::string str(buffer.begin() + offset, buffer.begin() + offset + length);
    offset += length;
    return str;
}

Bytes read_bytes(const Bytes& buffer, size_t& offset) {
    uint32_t length = read_uint32(buffer, offset);

    // SECURITY FIX: Check for integer overflow before addition
    if (length > buffer.size() || offset > buffer.size() - length) {
        throw std::runtime_error("Buffer underflow reading bytes");
    }

    // SECURITY FIX: Limit bytes size to prevent DoS (100MB max)
    const uint32_t MAX_BYTES_SIZE = 100 * 1024 * 1024;
    if (length > MAX_BYTES_SIZE) {
        throw std::runtime_error("Bytes size exceeds maximum allowed");
    }

    Bytes data(buffer.begin() + offset, buffer.begin() + offset + length);
    offset += length;
    return data;
}

Bytes serialize_keyfile(const KeyFile& keyfile) {
    Bytes buffer;
    write_uint32(buffer, keyfile.version);
    write_string(buffer, keyfile.username);
    write_bytes(buffer, keyfile.encrypted_private_key);
    write_bytes(buffer, keyfile.salt);
    write_bytes(buffer, keyfile.nonce);
    write_bytes(buffer, keyfile.auth_tag);
    return buffer;
}

std::optional<KeyFile> deserialize_keyfile(const Bytes& data) {
    try {
        size_t offset = 0;
        KeyFile keyfile;
        keyfile.version = read_uint32(data, offset);
        keyfile.username = read_string(data, offset);
        keyfile.encrypted_private_key = read_bytes(data, offset);
        keyfile.salt = read_bytes(data, offset);
        keyfile.nonce = read_bytes(data, offset);
        keyfile.auth_tag = read_bytes(data, offset);
        
        // Verify all data has been consumed (detect tampering)
        if (offset != data.size()) {
            return std::nullopt;
        }
        
        return keyfile;
    } catch (const std::exception&) {
        return std::nullopt;
    }
}

Bytes serialize_user(const User& user) {
    Bytes buffer;
    write_string(buffer, user.username);
    write_uint32(buffer, static_cast<uint32_t>(user.type));
    write_bytes(buffer, user.public_key);
    write_string(buffer, user.root_node_id);
    write_string(buffer, user.personal_node_id);
    write_string(buffer, user.shared_node_id);
    return buffer;
}

std::optional<User> deserialize_user(const Bytes& data) {
    try {
        size_t offset = 0;
        User user;
        user.username = read_string(data, offset);
        user.type = static_cast<UserType>(read_uint32(data, offset));
        user.public_key = read_bytes(data, offset);
        user.root_node_id = read_string(data, offset);
        user.personal_node_id = read_string(data, offset);
        user.shared_node_id = read_string(data, offset);
        return user;
    } catch (const std::exception&) {
        return std::nullopt;
    }
}

Bytes serialize_node(const FileNode& node) {
    Bytes buffer;
    write_string(buffer, node.id);
    write_string(buffer, node.name);
    write_uint32(buffer, static_cast<uint32_t>(node.type));
    write_string(buffer, node.owner);
    write_string(buffer, node.parent_id);

    // Children
    write_uint32(buffer, node.children.size());
    for (const auto& child : node.children) {
        write_string(buffer, child);
    }

    write_bytes(buffer, node.encrypted_content);
    write_bytes(buffer, node.file_key);

    // Shared keys
    write_uint32(buffer, node.shared_encrypted_keys.size());
    for (const auto& [username, key] : node.shared_encrypted_keys) {
        write_string(buffer, username);
        write_bytes(buffer, key);
    }

    write_uint64(buffer, node.created_time);
    write_uint64(buffer, node.modified_time);

    // Permissions
    write_uint32(buffer, node.permissions.size());
    for (const auto& [username, perm] : node.permissions) {
        write_string(buffer, username);
        write_uint32(buffer, static_cast<uint32_t>(perm));
    }

    return buffer;
}

std::optional<FileNode> deserialize_node(const Bytes& data) {
    try {
        size_t offset = 0;
        FileNode node;
        node.id = read_string(data, offset);
        node.name = read_string(data, offset);
        node.type = static_cast<NodeType>(read_uint32(data, offset));
        node.owner = read_string(data, offset);
        node.parent_id = read_string(data, offset);

        // SECURITY FIX: Children - add bounds check
        uint32_t child_count = read_uint32(data, offset);
        const uint32_t MAX_CHILDREN = 100000; // Max 100k children per directory
        if (child_count > MAX_CHILDREN) {
            return std::nullopt;
        }
        for (uint32_t i = 0; i < child_count; i++) {
            node.children.push_back(read_string(data, offset));
        }

        node.encrypted_content = read_bytes(data, offset);
        node.file_key = read_bytes(data, offset);

        // SECURITY FIX: Shared keys - add bounds check
        uint32_t shared_count = read_uint32(data, offset);
        const uint32_t MAX_SHARED_USERS = 10000; // Max 10k users can share a file
        if (shared_count > MAX_SHARED_USERS) {
            return std::nullopt;
        }
        for (uint32_t i = 0; i < shared_count; i++) {
            std::string username = read_string(data, offset);
            Bytes key = read_bytes(data, offset);
            node.shared_encrypted_keys[username] = key;
        }

        node.created_time = read_uint64(data, offset);
        node.modified_time = read_uint64(data, offset);

        // SECURITY FIX: Permissions - add bounds check
        uint32_t perm_count = read_uint32(data, offset);
        const uint32_t MAX_PERMISSIONS = 10000; // Max 10k permission entries
        if (perm_count > MAX_PERMISSIONS) {
            return std::nullopt;
        }
        for (uint32_t i = 0; i < perm_count; i++) {
            std::string username = read_string(data, offset);
            Permission perm = static_cast<Permission>(read_uint32(data, offset));
            node.permissions[username] = perm;
        }

        return node;
    } catch (const std::exception&) {
        return std::nullopt;
    }
}

Bytes serialize_metadata(const FileSystemMetadata& metadata) {
    Bytes buffer;
    write_uint32(buffer, metadata.version);
    write_bytes(buffer, metadata.master_salt);

    // Users
    write_uint32(buffer, metadata.users.size());
    for (const auto& [username, user] : metadata.users) {
        write_string(buffer, username);
        Bytes user_data = serialize_user(user);
        write_bytes(buffer, user_data);
    }

    // Nodes
    write_uint32(buffer, metadata.nodes.size());
    for (const auto& [id, node] : metadata.nodes) {
        write_string(buffer, id);
        Bytes node_data = serialize_node(node);
        write_bytes(buffer, node_data);
    }

    return buffer;
}

std::optional<FileSystemMetadata> deserialize_metadata(const Bytes& data) {
    try {
        size_t offset = 0;
        FileSystemMetadata metadata;
        metadata.version = read_uint32(data, offset);
        metadata.master_salt = read_bytes(data, offset);

        // SECURITY FIX: Users - add bounds check
        uint32_t user_count = read_uint32(data, offset);
        const uint32_t MAX_USERS = 100000; // Max 100k users in system
        if (user_count > MAX_USERS) {
            return std::nullopt;
        }
        for (uint32_t i = 0; i < user_count; i++) {
            std::string username = read_string(data, offset);
            Bytes user_data = read_bytes(data, offset);
            auto user_opt = deserialize_user(user_data);
            if (!user_opt) return std::nullopt;
            metadata.users[username] = *user_opt;
        }

        // SECURITY FIX: Nodes - add bounds check
        uint32_t node_count = read_uint32(data, offset);
        const uint32_t MAX_NODES = 10000000; // Max 10M nodes in filesystem
        if (node_count > MAX_NODES) {
            return std::nullopt;
        }
        for (uint32_t i = 0; i < node_count; i++) {
            std::string id = read_string(data, offset);
            Bytes node_data = read_bytes(data, offset);
            auto node_opt = deserialize_node(node_data);
            if (!node_opt) return std::nullopt;
            metadata.nodes[id] = *node_opt;
        }

        return metadata;
    } catch (const std::exception&) {
        return std::nullopt;
    }
}

} // namespace bibifi::utils
