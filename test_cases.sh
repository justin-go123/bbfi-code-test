#!/usr/bin/env bash
# Simple automated tests for the Build-it phase
# Runs shell commands on the compiled fileserver to check basic behavior
# and security edge cases.

EXEC=./fileserver_test   # # change this if the executable name is different
LOG=test_results.log

# clean old log and prepare test environment
rm -f "$LOG"
mkdir -p filesystem/users/test_user/personal
mkdir -p filesystem/users/test_user/shared
echo "Test run: $(date)" >> "$LOG"

# helper function
run_case() {
  desc="$1"
  cmds="$2"
  echo "---- $desc ----" | tee -a "$LOG"
  printf "%s\nexit\n" "$cmds" | gtimeout 5s "$EXEC" 2>&1 | sed 's/^/    /' | tee -a "$LOG"
  echo "" >> "$LOG"
}

# invalid command
run_case "Invalid command" "abcdef"

# empty input
run_case "Empty input" ""

# pwd should start in personal folder
run_case "pwd initial" "pwd"

# mkdir and duplicate mkdir
run_case "mkdir demo twice" $'mkdir demo\nmkdir demo'

# mkfile overwrite test
run_case "mkfile overwrite test" $'mkfile a.txt old\ncat a.txt\nmkfile a.txt new\ncat a.txt'

# cat nonexistent
run_case "cat nonexistent file" "cat not_here.txt"

# forbidden operations in shared
run_case "forbidden writes in shared" $'cd ../shared\nmkdir test\nmkfile x.txt abc\npwd'

# path traversal
run_case "path traversal attempt" $'cd ../../..\npwd\ncd ../shared/../../..\npwd'

# long input
long=$(printf 'a%.0s' {1..2000})
run_case "long input handling" "mkfile long.txt short\nmkfile longname_${long} content"

# mixed commands
run_case "combined sequence" $'ls\nmkdir temp\nmkfile temp/hello.txt hi\nls\ncat temp/hello.txt'

echo "Test finished: $(date)" >> "$LOG"
echo "Results saved to $LOG"
