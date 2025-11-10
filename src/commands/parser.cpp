#include "parser.h"
#include "../utils/path.h"
#include <sstream>
#include <algorithm>

namespace bibifi::commands {

Command parse_command(const std::string& line) {
    Command cmd;
    cmd.type = CommandType::INVALID;

    std::string trimmed = bibifi::utils::trim(line);
    if (trimmed.empty()) {
        return cmd;
    }

    // Find first space to separate command from arguments
    size_t space_pos = trimmed.find(' ');
    std::string command_name;
    std::string args_string;

    if (space_pos == std::string::npos) {
        command_name = trimmed;
        args_string = "";
    } else {
        command_name = trimmed.substr(0, space_pos);
        args_string = bibifi::utils::trim(trimmed.substr(space_pos + 1));
    }

    // Parse command type
    if (command_name == "cd") {
        cmd.type = CommandType::CD;
        if (!args_string.empty()) {
            cmd.args.push_back(args_string);
        }
    } else if (command_name == "pwd") {
        cmd.type = CommandType::PWD;
    } else if (command_name == "ls") {
        cmd.type = CommandType::LS;
    } else if (command_name == "cat") {
        cmd.type = CommandType::CAT;
        if (!args_string.empty()) {
            cmd.args.push_back(args_string);
        }
    } else if (command_name == "share") {
        cmd.type = CommandType::SHARE;
        // Parse: share <filename> <username>
        if (!args_string.empty()) {
            size_t space = args_string.find(' ');
            if (space != std::string::npos) {
                cmd.args.push_back(bibifi::utils::trim(args_string.substr(0, space)));
                cmd.args.push_back(bibifi::utils::trim(args_string.substr(space + 1)));
            } else {
                // Only one argument provided
                cmd.args.push_back(args_string);
            }
        }
    } else if (command_name == "mkdir") {
        cmd.type = CommandType::MKDIR;
        if (!args_string.empty()) {
            cmd.args.push_back(args_string);
        }
    } else if (command_name == "mkfile") {
        cmd.type = CommandType::MKFILE;
        // Parse: mkfile <filename> <contents>
        // Contents can contain spaces, but both filename and contents are required
        if (!args_string.empty()) {
            size_t space = args_string.find(' ');
            if (space != std::string::npos) {
                std::string filename = args_string.substr(0, space);
                std::string content = args_string.substr(space + 1);
                cmd.args.push_back(filename);
                cmd.args.push_back(content);
            }
            // If no space found, only one argument provided - will fail validation
        }
    } else if (command_name == "exit") {
        cmd.type = CommandType::EXIT;
    } else if (command_name == "adduser") {
        cmd.type = CommandType::ADDUSER;
        if (!args_string.empty()) {
            cmd.args.push_back(args_string);
        }
    } else {
        cmd.type = CommandType::INVALID;
    }

    return cmd;
}

bool validate_command(const Command& cmd) {
    switch (cmd.type) {
        case CommandType::CD:
            return cmd.args.size() == 1;
        case CommandType::PWD:
            return cmd.args.size() == 0;
        case CommandType::LS:
            return cmd.args.size() == 0;
        case CommandType::CAT:
            return cmd.args.size() == 1;
        case CommandType::SHARE:
            return cmd.args.size() == 2;
        case CommandType::MKDIR:
            return cmd.args.size() == 1;
        case CommandType::MKFILE:
            return cmd.args.size() == 2;
        case CommandType::EXIT:
            return cmd.args.size() == 0;
        case CommandType::ADDUSER:
            return cmd.args.size() == 1;
        case CommandType::INVALID:
            return false;
    }
    return false;
}

} // namespace bibifi::commands
