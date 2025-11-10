#ifndef SERIALIZATION_H
#define SERIALIZATION_H

#include "../types.h"
#include <optional>

namespace bibifi::utils {

// Serialize structures to bytes
Bytes serialize_metadata(const FileSystemMetadata& metadata);
Bytes serialize_node(const FileNode& node);
Bytes serialize_user(const User& user);
Bytes serialize_keyfile(const KeyFile& keyfile);

// Deserialize bytes to structures
std::optional<FileSystemMetadata> deserialize_metadata(const Bytes& data);
std::optional<FileNode> deserialize_node(const Bytes& data);
std::optional<User> deserialize_user(const Bytes& data);
std::optional<KeyFile> deserialize_keyfile(const Bytes& data);

// Helper functions for basic types
void write_uint32(Bytes& buffer, uint32_t value);
void write_uint64(Bytes& buffer, uint64_t value);
void write_string(Bytes& buffer, const std::string& str);
void write_bytes(Bytes& buffer, const Bytes& data);

uint32_t read_uint32(const Bytes& buffer, size_t& offset);
uint64_t read_uint64(const Bytes& buffer, size_t& offset);
std::string read_string(const Bytes& buffer, size_t& offset);
Bytes read_bytes(const Bytes& buffer, size_t& offset);

} // namespace bibifi::utils

#endif // SERIALIZATION_H
