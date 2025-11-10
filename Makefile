# Compiler and flags
CXX ?= g++
CXXFLAGS ?= -std=c++17 -Wall -Wextra -Werror -pedantic -O2 -g
LDFLAGS ?=

# Detect platform
UNAME_S := $(shell uname -s)

# Platform-specific settings
ifeq ($(UNAME_S),Linux)
    # Linux (Ubuntu) - enable static linking
    LDFLAGS += -static-libgcc -static-libstdc++
endif

ifeq ($(UNAME_S),Darwin)
    # macOS with Homebrew
    OPENSSL_PREFIX = /usr/local/opt/openssl@3
    CXXFLAGS += -I$(OPENSSL_PREFIX)/include
    LDFLAGS += -L$(OPENSSL_PREFIX)/lib
endif

LIBS ?= -lcrypto -lssl

# Directories
SRCDIR = src
OBJDIR = obj
BINDIR = .

# Source files
SOURCES = $(SRCDIR)/main.cpp \
          $(SRCDIR)/crypto/encryption.cpp \
          $(SRCDIR)/utils/path.cpp \
          $(SRCDIR)/utils/serialization.cpp \
          $(SRCDIR)/auth/keyfile.cpp \
          $(SRCDIR)/auth/authentication.cpp \
          $(SRCDIR)/filesystem/storage.cpp \
          $(SRCDIR)/filesystem/access_control.cpp \
          $(SRCDIR)/filesystem/virtual_fs.cpp \
          $(SRCDIR)/commands/parser.cpp \
          $(SRCDIR)/commands/executor.cpp

# Object files
OBJECTS = $(SOURCES:$(SRCDIR)/%.cpp=$(OBJDIR)/%.o)

# Target executable
TARGET = $(BINDIR)/fileserver

# Default target
.PHONY: all
all: $(TARGET)

# Link executable
$(TARGET): $(OBJECTS)
	@mkdir -p $(BINDIR)
	$(CXX) $(LDFLAGS) -o $@ $^ $(LIBS)
	@echo "Build complete: $(TARGET)"

# Compile source files
$(OBJDIR)/%.o: $(SRCDIR)/%.cpp
	@mkdir -p $(dir $@)
	$(CXX) $(CXXFLAGS) -c -o $@ $<

# Clean build artifacts
.PHONY: clean
clean:
	rm -rf $(OBJDIR) $(TARGET)
	rm -rf filesystem public_keys *_keyfile .master_key
	@echo "Clean complete"

# Clean only build files, keep filesystem
.PHONY: clean-build
clean-build:
	rm -rf $(OBJDIR) $(TARGET)
	@echo "Build files cleaned"

# Static build (fully static binary)
.PHONY: static
static: LDFLAGS += -static
static: clean $(TARGET)
	@echo "Static build complete"

# Debug build
.PHONY: debug
debug: CXXFLAGS += -DDEBUG -g3
debug: clean $(TARGET)
	@echo "Debug build complete"

# Run with admin keyfile
.PHONY: run
run: $(TARGET)
	./$(TARGET) admin_keyfile

# Lint with clang-tidy
.PHONY: lint
lint:
	@echo "Running clang-tidy on source files..."
	@clang-tidy $(SOURCES) -- $(CXXFLAGS) $(LDFLAGS) $(LIBS) || true
	@echo "Lint complete"

# Run tests
.PHONY: test
test: $(TARGET)
	@echo "Running test suite..."
	@./tests/run_all_tests.sh

# Help target
.PHONY: help
help:
	@echo "Available targets:"
	@echo "  all          - Build the project (default)"
	@echo "  static       - Build fully static binary"
	@echo "  debug        - Build with debug symbols"
	@echo "  clean        - Remove all build artifacts and filesystem"
	@echo "  clean-build  - Remove only build artifacts"
	@echo "  run          - Build and run with admin_keyfile"
	@echo "  lint         - Run clang-tidy on source files"
	@echo "  test         - Run test suite"
	@echo "  help         - Show this help message"
