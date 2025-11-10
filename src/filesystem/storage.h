#ifndef STORAGE_H
#define STORAGE_H

#include "../types.h"
#include <optional>

namespace bibifi::fs {

// Initialize filesystem storage directory
bool init_storage();

// Save encrypted metadata to disk
bool save_metadata(const FileSystemMetadata& metadata);

// Load encrypted metadata from disk
std::optional<FileSystemMetadata> load_metadata();

// Check if filesystem exists
bool filesystem_exists();

} // namespace bibifi::fs

#endif // STORAGE_H
