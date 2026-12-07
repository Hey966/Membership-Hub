"""Runs a command in a pseudo-terminal and answers each password prompt from a file.

Usage: run_with_password_prompts.py <password file> <command> [args...]
The password never appears in the command line or the output.
"""

import os
import pty
import re
import sys

PROMPT = re.compile(rb'password[^\n]*:\s*$', re.IGNORECASE)


def main() -> int:
    with open(sys.argv[1], 'rb') as handle:
        password = handle.read().rstrip(b'\r\n')
    command = sys.argv[2:]

    pid, terminal = pty.fork()
    if pid == 0:
        os.execvp(command[0], command)

    pending = b''
    while True:
        try:
            chunk = os.read(terminal, 4096)
        except OSError:
            break
        if not chunk:
            break
        pending = (pending + chunk)[-512:]
        sys.stdout.buffer.write(chunk)
        sys.stdout.buffer.flush()
        if PROMPT.search(pending):
            os.write(terminal, password + b'\n')
            pending = b''

    _, status = os.waitpid(pid, 0)
    return os.waitstatus_to_exitcode(status)


if __name__ == '__main__':
    sys.exit(main())
