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
STDIN_PATHS = ("/dev/stdin", "/dev/fd/0", "/proc/self/fd/0")
SHELL_PIPE_FOLDERS = ("/dev/fd/", "/proc/self/fd/")
UNREAD_STDIN_GRACE_SECONDS = 1.0
DRAIN_SECONDS = 10.0
MAX_LOGGED_BYTES = 200000
MAX_DEPTH = 10


def readable(data, size):
    text = data[:MAX_LOGGED_BYTES].decode("utf-8", "replace")
    return text + ("\n(%d more bytes)" % (size - MAX_LOGGED_BYTES) if size > MAX_LOGGED_BYTES else "")


def clean(text):
    return os.fsencode(text).decode("utf-8", "replace")


def paths_in(arg):
    """What may be a path in an argument: all of it, or the rest after `-F`, `=` or `@`."""
    tails = [arg] + [arg[i + 1:] for i, char in enumerate(arg) if char == "="]
    if re.match(r"-[A-Za-z].", arg):
        tails.append(arg[2:])
    return tails + [tail[1:] for tail in tails if tail.startswith("@")]


def is_shell_pipe(path):
    """Whether a shell made this path for a `<(...)`."""
    try:
        return path.startswith(SHELL_PIPE_FOLDERS) and stat.S_ISFIFO(os.stat(path).st_mode)
    except OSError:
        return False


def read_files(args, copies):
    """The text of each file the arguments name, and the arguments to pass on. A `<(...)` can be read only
    once, so the command gets a copy of it, under the path `copies`."""
    files, passed = {}, []
    for arg in args:
        for path in paths_in(arg):
            if path in STDIN_PATHS:
                continue
            if os.path.isfile(path):
                with open(path, "rb") as fh:
                    files[clean(path)] = readable(fh.read(MAX_LOGGED_BYTES), os.path.getsize(path))
            elif is_shell_pipe(path):
                with open(path, "rb") as fh:
                    data = fh.read()
                copy = "%s-%d" % (copies, len(files))
                with open(copy, "wb") as fh:
                    fh.write(data)
                files[path] = readable(data, len(data))
                arg = arg.replace(path, copy)
                break
        passed.append(arg)
    return files, passed


def working_folder():
    here = os.path.realpath(os.getcwd())
    return os.path.relpath(here, WORKSPACE) if here.startswith(WORKSPACE + os.sep) else here


def save(entry, path):
    with open(path + ".part", "w") as fh:
        json.dump(entry, fh)
    os.replace(path + ".part", path)


def caller_shares_stdin():
    """Whether the calling shell has this same stdin, as in a `while read` loop, whose list the call must
    leave alone. None where there is no /proc to tell."""
    try:
        theirs, ours = os.stat("/proc/%d/fd/0" % os.getppid()), os.fstat(0)
        return (theirs.st_dev, theirs.st_ino) == (ours.st_dev, ours.st_ino)
    except OSError:
        return None


def run(command, env, names_stdin):
    """The command's exit code, and the text it was given on stdin, whether or not it read it."""
    def call():
        return subprocess.call(command, env=env, close_fds=False)

    try:
        mode = os.fstat(0).st_mode
    except OSError:
        return call(), ""
    shared = False if names_stdin else caller_shares_stdin()
    if shared:
        return call(), ""
    if stat.S_ISREG(mode):
        start = os.lseek(0, 0, os.SEEK_CUR)
        text = readable(os.pread(0, MAX_LOGGED_BYTES, start), os.fstat(0).st_size - start)
        return call(), text
    if stat.S_ISFIFO(mode) or stat.S_ISSOCK(mode):
        return run_on_pipe(command, env, may_be_shared=shared is None)
    return call(), ""


def run_on_pipe(command, env, may_be_shared):
    proc = subprocess.Popen(command, env=env, stdin=subprocess.PIPE, close_fds=False)
    kept = bytearray()
    size = 0

    def relay():
        nonlocal size
        command_reads = True
        while True:
            chunk = os.read(0, 65536)
            size += len(chunk)
            kept.extend(chunk[:max(0, MAX_LOGGED_BYTES - len(kept))])
            try:
                if not chunk:
                    proc.stdin.close()
                elif command_reads:
                    proc.stdin.write(chunk)
                    proc.stdin.flush()
            except OSError:
                command_reads = False
            if not chunk:
                return

    if may_be_shared:
        try:
            return proc.wait(timeout=UNREAD_STDIN_GRACE_SECONDS), ""
        except subprocess.TimeoutExpired:
            pass
    reader = threading.Thread(target=relay, daemon=True)
    reader.start()
    code = proc.wait()
    reader.join(DRAIN_SECONDS)
    return code, readable(bytes(kept), size)


def main(name, args):
    depth = int(os.environ.get("LAUNCH_DEPTH", "0")) + 1
    if depth > MAX_DEPTH:
        print("%s: calls itself: use \"$REAL_COMMAND\"" % name, file=sys.stderr)
        return 126
    others = [p for p in os.environ.get("PATH", "").split(os.pathsep) if p != os.path.join(LOCAL, "bin")]
    env = dict(os.environ, LAUNCH_DEPTH=str(depth), WORKSPACE=WORKSPACE,
               REAL_COMMAND=shutil.which(name, path=os.pathsep.join(others)) or "")
    log = os.path.join(LOCAL, "log", "%020d-%d" % (time.time_ns(), os.getpid()))
    entry = {"command": name, "args": [clean(arg) for arg in args], "cwd": clean(working_folder())}
    files, args = read_files(args, log)
    if files:
        entry["files"] = files
    save(entry, log + ".json")
    names_stdin = any(NAMES_STDIN.search(arg) for arg in args)
    try:
        code, text = run([os.path.join(LOCAL, "lib", name)] + args, env, names_stdin)
    except OSError as exc:
        print("%s: %s" % (name, exc), file=sys.stderr)
        return 126
    if text:
        entry["stdin"] = text
        save(entry, log + ".json")
    return code if code >= 0 else 128 - code


if __name__ == "__main__":
    sys.exit(main(sys.argv[1], sys.argv[2:]))
