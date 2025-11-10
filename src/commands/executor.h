#ifndef EXECUTOR_H
#define EXECUTOR_H

#include "../types.h"
#include <string>

namespace bibifi::commands {

// Execute command - returns true if should continue, false if should exit
bool execute_command(const Command& cmd, Session& session,
                     FileSystemMetadata& metadata);

// Individual command implementations
void cmd_cd(const std::vector<std::string>& args, Session& session,
            FileSystemMetadata& metadata);

void cmd_pwd(const std::vector<std::string>& args, const Session& session,
             const FileSystemMetadata& metadata);

void cmd_ls(const std::vector<std::string>& args, const Session& session,
            const FileSystemMetadata& metadata);

void cmd_cat(const std::vector<std::string>& args, const Session& session,
             const FileSystemMetadata& metadata);

void cmd_share(const std::vector<std::string>& args, Session& session,
               FileSystemMetadata& metadata);

void cmd_mkdir(const std::vector<std::string>& args, Session& session,
               FileSystemMetadata& metadata);

void cmd_mkfile(const std::vector<std::string>& args, Session& session,
                FileSystemMetadata& metadata);

void cmd_adduser(const std::vector<std::string>& args, const Session& session,
                 FileSystemMetadata& metadata);

} // namespace bibifi::commands

#endif // EXECUTOR_H
