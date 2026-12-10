#!/usr/bin/env python3
"""Run `zarf tools gen-key` under a pty and answer its password prompts.
zarf tools gen-key reads the password from a terminal and (observed in run 1) ignores COSIGN_PASSWORD.
Run 3 showed the prompt blocks until it gets a cursor-position reply (ESC[6n), so this answers that too.
Usage: genkey.py <zarf> <password>   (writes cosign.key / cosign.pub in the cwd)"""
import os, pty, select, sys, time

zarf, pw = sys.argv[1], sys.argv[2]
pid, fd = pty.fork()
if pid == 0:
    os.execv(zarf, [zarf, "tools", "gen-key"])
deadline = time.time() + 60
buf = b""
answered = 0
while time.time() < deadline:
    r, _, _ = select.select([fd], [], [], 1)
    if fd in r:
        try:
            chunk = os.read(fd, 4096)
        except OSError:
            break
        if not chunk:
            break
        buf += chunk
        sys.stdout.write(chunk.decode(errors="replace")); sys.stdout.flush()
        if b"\x1b[6n" in chunk:  # prompt library asks the terminal for the cursor position (seen in run 3 logs); answer it
            os.write(fd, b"\x1b[24;80R")
        if b"assword" in chunk and answered < 3:
            os.write(fd, (pw + "\n").encode()); answered += 1
else:
    os.kill(pid, 9)
    print("\ngenkey.py: timed out after 60s"); sys.exit(124)
_, status = os.waitpid(pid, 0)
sys.exit(os.waitstatus_to_exitcode(status))
