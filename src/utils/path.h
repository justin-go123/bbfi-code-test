#ifndef PATH_H
#define PATH_H

#include <string>
#include <vector>

namespace bibifi::utils {

// Split path into components
std::vector<std::string> split_path(const std::string& path);

// Join path components
std::string join_path(const std::vector<std::string>& components);

// Normalize path (resolve . and ..)
std::string normalize_path(const std::string& path);

// Check if path is absolute (starts with /)
bool is_absolute(const std::string& path);

// Validate filename (no / or special chars, not . or ..)
bool is_valid_filename(const std::string& name);

// Check if path is root (just "/")
bool is_root_path(const std::string& path);

// Check if path is or starts with /personal
bool is_personal_path(const std::string& path);

// Check if path is or starts with /shared
bool is_shared_path(const std::string& path);

// Trim whitespace from string
std::string trim(const std::string& str);

} // namespace bibifi::utils

#endif // PATH_H
