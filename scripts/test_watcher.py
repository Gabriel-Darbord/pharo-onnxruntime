# /// script
# requires-python = ">=3.12"
# dependencies = [
#   "onnx==1.23.2",
#   "onnxruntime==1.32.0",
#   "numpy==2.5.5",
# ]
# ///
"""Check that check_async.py reports each failure of an image, and leaves no process.

    uv run --locked --script scripts/test_watcher.py

The VMs are small Python programs that fail in a known way, so no Pharo is needed.
"""

import contextlib
import io
import os
import pathlib
import sys
import tempfile
import time

sys.dont_write_bytecode = True
import check_async

START = """#!/usr/bin/env python3
import json, os, signal, socket, subprocess, sys, time
print("the VM wrote this", flush=True)
"""
# It says that it is ready, and then nothing more.
CONNECT = """
connection = socket.create_connection(("127.0.0.1", int(sys.argv[-1].split()[-1])))
connection.sendall((json.dumps({"event": "ready", "pid": os.getpid()}) + "\\n").encode())
"""
STACKS = 'signal.signal(signal.SIGUSR1, lambda *_: print("the stacks", flush=True))'
KILLED = "signal.signal(signal.SIGUSR1, lambda *_: os.kill(os.getpid(), signal.SIGKILL))"
SLEEP = """
end = time.monotonic() + 60
while time.monotonic() < end:
    time.sleep(1)
"""

CASES = [
    ("it never connects", START + 'subprocess.run(["sleep", "60"])', "FAILED: the image did not start", []),
    ("it is silent", START + STACKS + CONNECT + SLEEP, "FAILED: the image did not say 'pong' in 2 s", ["Heartbeats until now: 0", "the stacks"]),
    (
        "the signal for the stacks ends it",
        START + KILLED + CONNECT + SLEEP,
        "FAILED: the image did not say 'pong' in 2 s",
        ["Heartbeats until now: 0", "The VM ended when it was asked for its stacks"],
    ),
]


def has_ended(group):
    """Whether no process of the group is left, after at most 5 s."""
    for _ in range(50):
        try:
            os.killpg(group, 0)
        except (ProcessLookupError, PermissionError):
            return True
        time.sleep(0.1)
    return False


def failure(vm, directory):
    """What the script says at the end, what it printed, and the group."""
    groups = []
    start = check_async.subprocess.Popen

    def remember(*arguments, **options):
        process = start(*arguments, **options)
        if options.get("start_new_session"):
            groups.append(process.pid)
        return process

    printed = io.StringIO()
    check_async.subprocess.Popen = remember
    try:
        with contextlib.redirect_stderr(printed):
            try:
                image = check_async.Image(str(vm), str(vm), directory)
                try:
                    image.ask("ping")
                    image.expect("pong")
                finally:
                    image.stop()
            except (SystemExit, Exception) as error:
                said = error
    finally:
        check_async.subprocess.Popen = start
    return said, printed.getvalue(), groups[0]


def main():
    check_async.LIMIT = 2
    wrong = 0
    with tempfile.TemporaryDirectory() as directory:
        for name, source, expected, texts in CASES:
            vm = pathlib.Path(directory) / "vm"
            vm.write_text(source)
            vm.chmod(0o755)
            said, printed, group = failure(vm, directory)
            problems = [f"it does not print: {text}" for text in ["the VM wrote this", *texts] if text not in printed]
            if not isinstance(said, SystemExit) or str(said) != expected:
                problems.append(f"it ends with {said!r}")
            if not has_ended(group):
                problems.append("a process is left")
            print(f"{name}: {'; '.join(problems) or 'as it must be'}")
            wrong += bool(problems)
    sys.exit(1 if wrong else 0)


if __name__ == "__main__":
    main()
