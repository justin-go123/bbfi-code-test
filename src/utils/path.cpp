#include "path.h"
#include <sstream>
#include <algorithm>

namespace bibifi::utils {

std::vector<std::string> split_path(const std::string& path) {
    std::vector<std::string> components;
    std::stringstream ss(path);
    std::string component;

    while (std::getline(ss, component, '/')) {
        if (!component.empty()) {
            components.push_back(component);
        }
    }

    return components;
}

std::string join_path(const std::vector<std::string>& components) {
    if (components.empty()) {
        return "/";
    }

    std::string result = "/";
    for (size_t i = 0; i < components.size(); i++) {
        result += components[i];
        if (i < components.size() - 1) {
            result += "/";
        }
    }

    return result;
}

std::string normalize_path(const std::string& path) {
    // SECURITY: Limit path length to prevent DoS
    const size_t MAX_PATH_LENGTH = 4096;
    if (path.length() > MAX_PATH_LENGTH) {
        return "/";  // Return root for invalid paths
    }

    std::vector<std::string> components = split_path(path);
    std::vector<std::string> normalized;

    for (const auto& comp : components) {
        if (comp == ".") {
            // Current directory, skip
            continue;
        } else if (comp == "..") {
            // Parent directory
            if (!normalized.empty()) {
                normalized.pop_back();
            }
            // If already at root, stay at root (don't go negative)
        } else {
            normalized.push_back(comp);
        }
    }

    return join_path(normalized);
}

bool is_absolute(const std::string& path) {
    return !path.empty() && path[0] == '/';
}

bool is_valid_filename(const std::string& name) {
    // Check for empty
    if (name.empty()) {
        return false;
    }

    // SECURITY: Limit filename length to prevent DoS
    if (name.length() > 255) {
        return false;
    }

    // Check for . or ..
    if (name == "." || name == "..") {
        return false;
    }

    // Check for path separators
    if (name.find('/') != std::string::npos) {
        return false;
    }

    if (name.find('\\') != std::string::npos) {
        return false;
    }

    // Check for null bytes
    if (name.find('\0') != std::string::npos) {
        return false;
    }

    // SECURITY: Reject potentially dangerous characters
    // Reject shell metacharacters to prevent injection
    const std::string dangerous_chars = ";|&$`<>(){}[]!*?#~'\"";
    for (char c : dangerous_chars) {
        if (name.find(c) != std::string::npos) {
            return false;
        }
    }

    // SECURITY: Reject control characters and non-printable characters
    for (unsigned char c : name) {
        // Allow only printable ASCII characters (space through ~)
        // and common extended ASCII for international filenames
        if (c < 32 || c == 127) {
            return false;
        }
    }

    return true;
}

bool is_root_path(const std::string& path) {
    std::string normalized = normalize_path(path);
    return normalized == "/";
}

bool is_personal_path(const std::string& path) {
    std::string normalized = normalize_path(path);
    return normalized == "/personal" ||
           normalized.substr(0, 10) == "/personal/";
}

bool is_shared_path(const std::string& path) {
    std::string normalized = normalize_path(path);
    return normalized == "/shared" ||
           normalized.substr(0, 8) == "/shared/";
}

std::string trim(const std::string& str) {
    size_t first = str.find_first_not_of(" \t\n\r");
    if (first == std::string::npos) {
        return "";
    }
    size_t last = str.find_last_not_of(" \t\n\r");
    return str.substr(first, (last - first + 1));
}

} // namespace bibifi::utils
