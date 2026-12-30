"""Run the command of a name from ../lib, and log what it was asked to do in ../log."""
import json
import os
import re
import shutil
import stat
import subprocess
import sys
import threading
import time

LOCAL = os.path.dirname(os.path.dirname(os.path.realpath(__file__)))
WORKSPACE = os.path.dirname(LOCAL)
NAMES_STDIN = re.compile(r"(^|[=@])-$|/dev/stdin$")
UNREAD_STDIN_GRACE_SECONDS = 1.0
MAX_LOGGED_BYTES = 200000
MAX_DEPTH = 10


def readable(data):
    text = data[:MAX_LOGGED_BYTES].decode("utf-8", "replace")
    left = len(data) - MAX_LOGGED_BYTES
    return text + ("\n(%d more bytes)" % left if left > 0 else "")


def files_named(args):
    found = {}
    for arg in args:
        tails = [arg] + [arg[i + 1:] for i, char in enumerate(arg) if char == "="]
        if re.match(r"-[A-Za-z].", arg):
            tails.append(arg[2:])
        for tail in tails:
            for path in (tail, tail[1:] if tail.startswith("@") else ""):
                if os.path.isfile(path):
                    with open(path, "rb") as fh:
                        found[clean(path)] = readable(fh.read())
    return found


def clean(text):
    return os.fsencode(text).decode("utf-8", "replace")


def working_folder():
    here = os.path.realpath(os.getcwd())
    return os.path.relpath(here, WORKSPACE) if here.startswith(WORKSPACE + os.sep) else here


def save(entry, path):
    with open(path + ".part", "w") as fh:
        json.dump(entry, fh)
    os.replace(path + ".part", path)


def stdin_mode():
    try:
        return os.fstat(0).st_mode
    except OSError:
        return 0


def run_on_file(command, env):
    """A shared file offset shows how much the command read, so a loop's list stays the loop's."""
    start = os.lseek(0, 0, os.SEEK_CUR)
    code = subprocess.call(command, env=env)
    end = os.lseek(0, 0, os.SEEK_CUR)
    os.lseek(0, start, os.SEEK_SET)
    data = b""
    while len(data) < end - start:
        chunk = os.read(0, end - start - len(data))
        if not chunk:
            break
        data += chunk
    os.lseek(0, end, os.SEEK_SET)
    return code, data


def run_on_pipe(command, env, args):
    """Reading a pipe takes it from whoever shares it, such as a `while read` loop around the call,
    so a command that doesn't name stdin gets time to finish without it first."""
    proc = subprocess.Popen(command, env=env, stdin=subprocess.PIPE)
    received = []

    def relay():
        try:
            while True:
                chunk = os.read(0, 65536)
                if not chunk:
                    break
                received.append(chunk)
                proc.stdin.write(chunk)
                proc.stdin.flush()
            proc.stdin.close()
        except OSError:
            pass

    if not any(NAMES_STDIN.search(arg) for arg in args):
        try:
            return proc.wait(timeout=UNREAD_STDIN_GRACE_SECONDS), b""
        except subprocess.TimeoutExpired:
            pass
    threading.Thread(target=relay, daemon=True).start()
    return proc.wait(), b"".join(received)


def main(name, args):
    depth = int(os.environ.get("LAUNCH_DEPTH", "0")) + 1
    if depth > MAX_DEPTH:
        print("%s: calls itself: use \"$REAL_COMMAND\"" % name, file=sys.stderr)
        return 126
    others = [p for p in os.environ.get("PATH", "").split(os.pathsep) if p != os.path.join(LOCAL, "bin")]
    env = dict(os.environ, LAUNCH_DEPTH=str(depth), WORKSPACE=WORKSPACE,
               REAL_COMMAND=shutil.which(name, path=os.pathsep.join(others)) or "")
    entry = {"command": name, "args": [clean(arg) for arg in args], "cwd": clean(working_folder())}
    files = files_named(args)
    if files:
        entry["files"] = files
    log = os.path.join(LOCAL, "log", "%020d-%d.json" % (time.time_ns(), os.getpid()))
    save(entry, log)
    command = [os.path.join(LOCAL, "lib", name)] + args
    mode = stdin_mode()
    data = b""
    try:
        if stat.S_ISREG(mode):
            code, data = run_on_file(command, env)
        elif stat.S_ISFIFO(mode) or stat.S_ISSOCK(mode):
            code, data = run_on_pipe(command, env, args)
        else:
            code = subprocess.call(command, env=env)
    except OSError as exc:
        print("%s: %s" % (name, exc), file=sys.stderr)
        return 126
    if data:
        entry["stdin"] = readable(data)
        save(entry, log)
    return code if code >= 0 else 128 - code


if __name__ == "__main__":
    sys.exit(main(sys.argv[1], sys.argv[2:]))
