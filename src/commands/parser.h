#ifndef PARSER_H
#define PARSER_H

#include "../types.h"
#include <string>

namespace bibifi::commands {

// Parse command line into Command structure
Command parse_command(const std::string& line);

// Validate command has correct number of arguments
bool validate_command(const Command& cmd);

} // namespace bibifi::commands

#endif // PARSER_H
