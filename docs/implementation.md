# Implementation Documentation

## System Architecture

### Overview
This encrypted file system middleware provides secure, multi-user file storage with authentication via public/private key pairs. The system operates as a command-line shell interface that manages an encrypted filesystem stored in a `filesystem/` directory.

### Technology Stack
- **Language**: C++17
- **Allowed Libraries**: 
  - C++ Standard Library (STL)
  - OpenSSL (cryptography)
  - nlohmann/json (JSON processing)

## Core Components

### 1. File System Structure

#### Host-Level Directory Layout
```
.
├── fileserver                  # Main executable
├── filesystem/                 # Encrypted filesystem root
│   ├── users/                  # Per-user encrypted storage
│   │   ├── admin/
│   │   ├── user1/
│   │   └── user2/
│   └── metadata.enc           # Encrypted filesystem metadata
├── public_keys/               # User public keys
│   ├── admin.pub
│   ├── user1.pub
│   └── user2.pub
└── keyfiles/                  # User private keyfiles (external)
    ├── admin_keyfile
    ├── user1_keyfile
    └── user2_keyfile
```

#### User-Level Virtual Directory Structure
Each user sees:
```
/
├── personal/                  # User's private directory (read-write)
│   ├── .
│   ├── ..
│   └── [user files/dirs]
└── shared/                    # Shared files from others (read-only)
    ├── .
    ├── ..
    └── [shared files]
```

Admin sees:
```
/
├── users/
│   ├── admin/
│   │   ├── personal/
│   │   └── shared/
│   ├── user1/
│   │   ├── personal/
│   │   └── shared/
│   └── user2/
│       ├── personal/
│       └── shared/
```

### 2. Authentication System

#### Keyfile Structure
Private keyfiles contain:
- **Username**: Embedded in filename or metadata
- **Private Key**: RSA/ECC private key for authentication
- **Metadata**: Optional implementation-specific data

#### Public Key Storage
- Stored in `public_keys/` directory
- Named as `<username>.pub`
- Generated when admin creates a new user

#### Authentication Flow
1. User executes: `./fileserver <keyfile_name>`
2. System reads private key from keyfile
3. Extracts username from keyfile
4. Loads corresponding public key from `public_keys/`
5. Performs authentication challenge-response or signature verification
6. On success: Create user session
7. On failure: Print "Invalid keyfile" and exit

### 3. User Types and Permissions

#### Standard User
- **Access**: Own `/personal` (read-write), own `/shared` (read-only)
- **Cannot**: Access other users' data, create users, modify shared files
- **Root Directory**: `/` maps to their personal namespace

#### Admin User
- **Access**: Read-only access to entire filesystem
- **Can**: View all user directories, add new users
- **Cannot**: Modify any files (read-only enforced)
- **Root Directory**: `/` shows all users' directories

### 4. Encryption Strategy

#### File Content Encryption
- **Algorithm**: AES-256-GCM (recommended)
- **Key Derivation**: Per-user master keys derived from authentication
- **File Keys**: Each file encrypted with unique symmetric key
- **Key Storage**: File keys encrypted with user's public key

#### Metadata Encryption
- **User Names**: Hashed or encrypted in filesystem metadata
- **Directory Structure**: Encrypted and stored in central metadata file
- **File Attributes**: Sizes, timestamps encrypted

#### Shared File Encryption
When sharing `file.txt` from User A to User B:
1. Decrypt file using User A's key
2. Re-encrypt file key with User B's public key
3. Store in User B's `/shared` directory metadata
4. Link to original encrypted content (avoid duplication)

## Command Implementations

### Startup Command

#### `./fileserver keyfile_name`
**Behavior**:
1. Check if `filesystem/` exists, create if not
2. If first run (no filesystem), create admin user and filesystem structure
3. Read and validate keyfile
4. Authenticate user
5. Initialize user session
6. Print "Logged in as {username}"
7. Enter command shell

**Error Cases**:
- Invalid/corrupt keyfile → "Invalid keyfile" + exit
- Filesystem initialization failure → Error message + exit

### Navigation Commands

#### `cd <directory>`
**Implementation**:
- Parse path (absolute or relative)
- Support `.` (current), `..` (parent), `/` (user root)
- Handle multi-level paths: `cd ../../dir1/dir2`
- Validate path exists and user has access
- Update current working directory in session

**Error Cases**:
- Directory doesn't exist → Stay in current directory (no error message)
- Permission denied → Stay in current directory

#### `pwd`
**Implementation**:
- Print current working directory path
- Path relative to user's root: `/personal/subdir`

**Output Format**: `/personal/documents`

#### `ls`
**Implementation**:
1. List contents of current directory
2. Include `.` and `..`
3. Prefix directories with `d ->`, files with `f ->`
4. Separate entries with newlines

**Output Format**:
```
d -> .
d -> ..
d -> documents
f -> readme.txt
```

### File Operations

#### `cat <filename>`
**Implementation**:
1. Locate file in current directory
2. Decrypt file contents
3. Print to stdout

**Error Cases**:
- File doesn't exist → `<filename> doesn't exist`
- Permission denied → (Should not occur with proper access control)

#### `mkfile <filename> <contents>`
**Implementation**:
1. Check current directory allows writes (not `/` or `/shared`)
2. If file exists, overwrite contents
3. Encrypt contents with user's key
4. Store encrypted file
5. Update filesystem metadata
6. If file was previously shared, update shared references

**Error Cases**:
- In forbidden directory (`/` or `/shared`) → `Forbidden`

**Note**: Contents are printable ASCII characters

#### `mkdir <directory_name>`
**Implementation**:
1. Check current directory allows writes
2. Verify directory doesn't exist
3. Create directory entry in metadata
4. Update parent directory

**Error Cases**:
- In forbidden directory → `Forbidden`
- Directory exists → `Directory already exists`

### Sharing Operations

#### `share <filename> <username>`
**Implementation**:
1. Verify file exists in current directory
2. Verify target user exists
3. Decrypt file key with current user's key
4. Encrypt file key with target user's public key
5. Create reference in target's `/shared` directory
6. Maintain link to original encrypted content

**Error Cases**:
- File doesn't exist → `File <filename> doesn't exist`
- User doesn't exist → `User <username> doesn't exist`
- Check file existence before user existence

**Constraints**:
- Shared files are read-only
- Users cannot re-share files shared with them
- Shared directory tree is read-only

### Admin Operations

#### `adduser <username>`
**Implementation**:
1. Verify username not taken
2. Generate RSA key pair (2048-bit minimum)
3. Create `<username>_keyfile` with private key
4. Store public key in `public_keys/<username>.pub`
5. Create user directory structure in `filesystem/`
6. Initialize user's `/personal` and `/shared` directories

**Error Cases**:
- User exists → `User <username> already exists`

**Output**: `<username>_keyfile` created in current directory

### System Commands

#### `exit`
**Implementation**:
1. Clean up session data
2. Close encrypted filesystem
3. Clear sensitive data from memory
4. Terminate program

## Security Considerations

### Threat Model
- **Assumed Secure**: Private keyfiles, internal program memory
- **Not Secure**: Filesystem directory contents, public keys
- **Attack Surface**: Host filesystem inspection, memory dumps (if not cleared)

### Security Measures

#### 1. Data Confidentiality
- All file contents encrypted at rest
- Metadata encrypted (filenames, directory structure)
- Username-to-directory mapping obscured

#### 2. Access Control
- User isolation enforced through encryption
- Admin read-only access prevents privilege escalation
- Shared files explicitly granted, read-only

#### 3. Authentication
- SSH-style key pair authentication
- No password storage
- Keyfile tampering detected through signature verification

#### 4. Integrity
- File integrity verification (GCM mode provides authentication)
- Metadata integrity checks
- Prevent unauthorized modifications

### Security Edge Cases

1. **Keyfile Theft**: If user's keyfile compromised, attacker gains full access to that user's data
2. **Admin Compromise**: Admin can read all data but cannot modify
3. **Shared File Updates**: Shared file modifications propagate to all users with access
4. **Concurrent Access**: Single-process design avoids concurrency issues
5. **Memory Cleanup**: Zero sensitive data before deallocation

## Error Handling

### Error Messages
- `Invalid keyfile` - Authentication failure
- `<filename> doesn't exist` - File not found
- `File <filename> doesn't exist` - Share target file missing
- `User <username> doesn't exist` - Share target user missing
- `User <username> already exists` - Duplicate user creation
- `Directory already exists` - Duplicate directory
- `Forbidden` - Operation in restricted directory
- `Invalid Command` - Unrecognized command

### Error Priorities
1. Authentication errors → Exit immediately
2. Command syntax errors → Print error, continue shell
3. Permission errors → Print "Forbidden", continue
4. Resource errors → Print specific message, continue

## Testing Strategy

### Unit Tests
- Authentication module
- Encryption/decryption functions
- Path parsing and navigation
- Access control checks
- Command parsing

### Integration Tests
- User creation and login flow
- File creation, reading, sharing
- Directory operations
- Admin operations
- Cross-user sharing scenarios

### Security Tests
- Attempt unauthorized file access
- Keyfile tampering detection
- Directory traversal attacks
- Permission escalation attempts
- Encrypted data extraction from filesystem

### Edge Cases
- Long filenames/paths
- Special characters in filenames
- Empty files
- Large files
- Maximum directory depth
- Circular sharing scenarios
- Deleting shared files (if implemented)
- Admin creating files (should fail)

## Build and Deployment

### Compilation
```bash
make
```

### Output
- Linux ELF executable: `fileserver`

### System Requirements
- Linux operating system
- C++17 compiler (g++ or clang++)
- OpenSSL library

### First Run
```bash
./fileserver admin_keyfile
```
Creates:
- `filesystem/` directory
- `admin_keyfile` 
- `public_keys/` directory
- Initial filesystem structure

## Implementation Phases

### Phase 1: Core Infrastructure
1. Project setup and build system
2. Basic file I/O and directory structure
3. Command parser and shell loop

### Phase 2: Authentication
1. Key generation (RSA/ECC)
2. Keyfile format design
3. Authentication implementation
4. Public key management

### Phase 3: Encryption Layer
1. OpenSSL integration
2. File content encryption/decryption
3. Metadata encryption
4. Key management

### Phase 4: User Operations
1. Navigation commands (cd, pwd, ls)
2. File operations (cat, mkfile)
3. Directory operations (mkdir)
4. Access control enforcement

### Phase 5: Sharing and Admin
1. Share command implementation
2. Admin user creation
3. Admin read-only filesystem access

### Phase 6: Testing and Hardening
1. Comprehensive testing suite
2. Security audit
3. Edge case handling
4. Performance optimization

## Development Best Practices

### Code Organization
- Modular design (authentication, crypto, filesystem, commands)
- Clear separation of concerns
- Minimal dependencies between modules

### Version Control
- Private GitHub repository
- Feature branches for development
- Weekly sprint meetings
- Status documentation updates

### Documentation
- Code comments for complex logic
- API documentation for public interfaces
- Design decision documentation

### Security Review
- Peer code review
- Security-focused testing
- Assumption validation

## Known Limitations

1. **Single Process**: No concurrent access support
2. **Local Only**: No distributed/network functionality
3. **Simple Permissions**: Binary access control (all or nothing)
4. **No Deletion**: File/directory deletion not specified
5. **Share Chain**: Users cannot re-share received files
6. **Admin Limitations**: Cannot modify files despite full read access

## FAQ Implementation Decisions

1. **Binary Format**: Linux ELF executable
2. **Shared File Re-sharing**: Not allowed
3. **Admin Access**: Can access user private keys (implementation choice)
4. **Admin File Creation**: Forbidden (read-only)
5. **Admin View**: Can see all user directories
6. **Authentication Method**: Public/private key pairs
7. **Filesystem Type**: Can use actual directories or JSON simulation
8. **Keyfile Content**: Implementation-defined (username + private key + metadata)
9. **Keyfile Storage**: Assumed secure in external directory
10. **std::filesystem**: Allowed and recommended

## Additional Notes

- All output must end with newline
- Contents are printable ASCII characters only
- Invalid commands print "Invalid Command"
- Root directory operations forbidden for non-admin users
- Only `/personal` and `/shared` at user root level
- Path `/` maps to user's virtual root