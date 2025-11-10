# BIBIFI Build-It: Encrypted Secure File System

## Overview
This project implements an encrypted secure file system middleware in C++17 for the BIBIFI course project. It's a C++17 implementation of an encrypted file system with user authentication and access control.

**Canvas Link:** https://canvas.sfu.ca/courses/92192/external_tools/44795

## Features

- **Multi-user Support**: Individual encrypted storage for each user
- **Public/Private Key Authentication**: SSH-style keyfile-based authentication
- **AES-256-GCM Encryption**: Strong encryption for all file contents and metadata
- **Access Control**: Role-based permissions (admin and standard users)
- **File Sharing**: Secure file sharing between users with read-only access
- **Virtual Filesystem**: User-friendly directory structure with `/personal` and `/shared` directories

## Usage

### Building the Project

```bash
make
```

This produces the `fileserver` executable.

### First Time Setup

On first run, the system automatically creates the admin user:

```bash
./fileserver admin_keyfile
```

This will:
- Create the `filesystem/` directory structure
- Generate an `admin_keyfile` with the admin's private key
- Create the `public_keys/` directory with admin's public key
- Initialize the encrypted filesystem
- Log you in as admin

### Starting the File Server

```bash
./fileserver <keyfile_name>
```

Replace `<keyfile_name>` with your keyfile (e.g., `admin_keyfile`, `alice_keyfile`).

Upon successful authentication, you'll see:
```
Logged in as <username>
```

### Available Commands

#### Navigation Commands

**`pwd`** - Print current working directory
```
> pwd
/personal
```

**`cd <directory>`** - Change directory
```
> cd personal
> cd documents
> cd ..
> cd /personal/documents
> cd ../../bob/personal    # Admin can navigate between users
```
- Supports relative and absolute paths
- Use `.` for current directory, `..` for parent directory
- Use `/` for root (admin virtual root for admin, user root for regular users)
- Admin can use absolute paths like `/users/alice/personal` to navigate to any user's directory

**`ls`** - List directory contents
```
> ls
d -> .
d -> ..
d -> documents
f -> readme.txt
```
- Directories prefixed with `d ->`
- Files prefixed with `f ->`

#### File Operations

**`mkfile <filename> <contents>`** - Create or overwrite a file
```
> cd personal
> mkfile hello.txt Hello World!
> mkfile data.txt Some important data
```
- Contents must be printable ASCII characters
- Can only create files in `/personal` subdirectories
- Attempting to create files in `/` or `/shared` returns `Forbidden`

**`cat <filename>`** - Display file contents
```
> cat hello.txt
Hello World!
```
- Shows decrypted file contents
- Returns `<filename> doesn't exist` if file not found

**`mkdir <directory_name>`** - Create a new directory
```
> cd personal
> mkdir documents
> mkdir projects
```
- Can only create directories in `/personal` subdirectories
- Returns `Directory already exists` if directory name is taken
- Returns `Forbidden` if attempted in restricted locations

#### Sharing Operations

**`share <filename> <username>`** - Share a file with another user
```
> cd personal
> share report.txt alice
> share document.pdf bob
```
- Shares the file from your current directory
- File appears in target user's `/shared` directory
- Shared files are read-only for recipients
- Returns `File <filename> doesn't exist` if file not found
- Returns `User <username> doesn't exist` if user not found

Recipients can access shared files:
```
> cd /shared
> ls
d -> .
d -> ..
f -> report.txt
> cat report.txt
[file contents]
```

#### Admin Operations

**`adduser <username>`** - Create a new user (admin only)
```
> adduser alice
> adduser bob
> adduser charlie
```
- Generates a new RSA key pair (4096-bit)
- Creates `<username>_keyfile` in the current directory
- Creates user's directory structure in the filesystem
- Returns `User <username> already exists` if username is taken

The generated keyfile can then be distributed to the user:
```bash
./fileserver alice_keyfile
```

#### System Commands

**`exit`** - Exit the file server
```
> exit
```
- Safely closes the encrypted filesystem
- Clears sensitive data from memory

### User Types and Permissions

#### Standard User

Standard users have access to their own data:

```
/
├── personal/          # Read-write access
│   └── [user files]
└── shared/            # Read-only access
    └── [shared files from others]
```

**Permissions:**
- Create, read, and modify files in `/personal`
- Create subdirectories in `/personal`
- Read files in `/shared` (shared by others)
- Share own files with other users
- **Cannot** modify files in `/shared`
- **Cannot** access other users' data
- **Cannot** create users

#### Admin User

Admin has a special virtual root with read-only access to all users:

```
/
├── personal/          # Admin's own personal directory (read-write)
├── shared/            # Admin's own shared directory (read-only)
└── users/             # Read-only access to all user directories
    ├── admin/
    │   ├── personal/
    │   └── shared/
    ├── alice/
    │   ├── personal/
    │   └── shared/
    └── bob/
        ├── personal/
        └── shared/
```

**Permissions:**
- Read all user directories and files under `/users/`
- Create new users with `adduser`
- Create files and directories in own `/personal` directory
- **Cannot** modify any files in `/users/` (read-only enforced)
- **Cannot** create files or directories in `/users/` or at root `/`
- **Cannot** modify files in own `/shared` directory

### Example Workflows

#### Creating and Sharing Files

```bash
# User Alice logs in
./fileserver alice_keyfile
> cd personal
> mkdir reports
> cd reports
> mkfile quarterly.txt Q1 Sales Report: $1M revenue
> share quarterly.txt bob
> exit

# User Bob logs in and accesses shared file
./fileserver bob_keyfile
> cd shared
> ls
d -> .
d -> ..
f -> quarterly.txt
> cat quarterly.txt
Q1 Sales Report: $1M revenue
> exit
```

#### Admin Managing Users

```bash
# Admin creates users
./fileserver admin_keyfile
> pwd
/
> ls
d -> .
d -> ..
d -> personal
d -> shared
d -> users
> adduser alice
> adduser bob
> exit

# Distribute keyfiles to users
# alice_keyfile -> Alice
# bob_keyfile -> Bob

# Alice creates some files
./fileserver alice_keyfile
> pwd
/personal
> mkfile secret.txt My secret data
> mkdir documents
> cd documents
> mkfile report.txt Confidential report
> exit

# Admin can view and read all user data
./fileserver admin_keyfile
> cd users/alice/personal
> pwd
/users/alice/personal
> ls
d -> .
d -> ..
d -> documents
f -> secret.txt
> cat secret.txt
My secret data
> cd documents
> cat report.txt
Confidential report
> cd /users/bob/personal
> pwd
/users/bob/personal
> ls
d -> .
d -> ..
> exit
```

### Error Messages

- `Invalid keyfile` - Authentication failed (keyfile is corrupted or invalid)
- `<filename> doesn't exist` - File not found when using `cat`
- `File <filename> doesn't exist` - File not found when using `share`
- `User <username> doesn't exist` - Target user not found when sharing
- `User <username> already exists` - Username already taken when creating user
- `Directory already exists` - Directory name already in use
- `Forbidden` - Operation not allowed (e.g., creating files in `/` or `/shared`)
- `Invalid Command` - Unrecognized command

### Security Notes

- All file contents are encrypted with AES-256-GCM
- Filesystem metadata is encrypted
- Master encryption key is randomly generated and stored in `.master_key` with 600 permissions
- Private keys are stored in keyfiles (keep these secure!)
- Public keys are stored in `public_keys/` directory
- Shared files maintain encryption - keys are re-encrypted for each user
- Admin access is read-only to prevent privilege escalation
- Memory is cleared of sensitive data on exit



## CI setup

Since the SFU GitHub instance doesn't provide hosted CI runners, it's necessary to setup self-hosted runners. The most easy way to setup is through docker containers.

1. Find the repository URL and the runner token in https://github.sfu.ca/hxa41/CMPT785-BIBIFI/settings/actions/runners/new.
2. `cp .env.example .env` and fill in the value.
3. `source .env`
4. `cd .github && docker-compose up -d`.

## Build

To compile the project:

```bash
make
```

This will generate the `fileserver` executable.

## Running the Program

### First Run (Admin Setup)

On first run, the system will automatically create the admin user and initialize the filesystem:

```bash
./fileserver admin_keyfile
```

This creates:
- `filesystem/` directory with encrypted storage
- `admin_keyfile` with the admin's private key
- `public_keys/` directory with the admin's public key
- Initial filesystem structure

After successful authentication, you'll see:
```
Logged in as admin
```

### Subsequent Runs

To log in with an existing user:

```bash
./fileserver <keyfile_name>
```

Replace `<keyfile_name>` with the path to the user's keyfile (e.g., `admin_keyfile`, `alice_keyfile`, etc.).

### Available Commands

Once logged in, you can use the following commands:

- **Navigation**: `cd <directory>`, `pwd`, `ls`
- **File Operations**: `cat <filename>`, `mkfile <filename> <contents>`
- **Directory Operations**: `mkdir <directory_name>`
- **Sharing**: `share <filename> <username>`
- **Admin Only**: `adduser <username>`
- **Exit**: `exit`

### Example Session

```bash
# First time setup
./fileserver admin_keyfile
> pwd
/
> ls
d -> .
d -> ..
d -> personal
d -> shared
d -> users
> adduser alice
> exit

# Login as alice
./fileserver alice_keyfile
> pwd
/personal
> mkfile hello.txt Hello World
> ls
d -> .
d -> ..
f -> hello.txt
> cat hello.txt
Hello World
> exit
```

## Implementation

See [implementation.md](./docs/implementation.md).

## License

Academic project for CMPT 785 - BIBIFI. See [LICENSE](./LICENSE).