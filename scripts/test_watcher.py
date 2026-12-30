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
Each one writes the numbers of its processes in the file `processes`.
"""

import contextlib
import ctypes
import io
import os
import pathlib
import sys
import tempfile
import time

sys.dont_write_bytecode = True
import check_async

START = """#!/usr/bin/env python3
import json, os, pathlib, signal, socket, subprocess, sys, time
print("the VM wrote this", flush=True)
processes = pathlib.Path(__file__).parent / "processes"
processes.write_text(str(os.getpid()))
"""
# It waits for a process of its own.
WAIT = """
child = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(60)"])
processes.write_text(f"{os.getpid()} {child.pid}")
child.wait()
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

SILENT = "FAILED: the image did not say 'pong' in 2 s"

CASES = [
    ("it never connects", START + WAIT, "FAILED: the image did not start", []),
]
if check_async.WINDOWS:
    CASES += [("it is silent", START + CONNECT + SLEEP, SILENT, ["Heartbeats until now: 0"])]
else:
    CASES += [
        ("it is silent", START + STACKS + CONNECT + SLEEP, SILENT, ["Heartbeats until now: 0", "the stacks"]),
        (
            "the signal for the stacks ends it",
            START + KILLED + CONNECT + SLEEP,
            SILENT,
            ["Heartbeats until now: 0", "The VM ended when it was asked for its stacks"],
        ),
    ]


def is_alive(pid):
    if check_async.WINDOWS:
        code = ctypes.c_uint32()
        try:
            check_async.ask_windows(pid, "GetExitCodeProcess", ctypes.byref(code))
        except OSError:
            return False
        return code.value == 259  # STILL_ACTIVE
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    return True


def have_ended(pids):
    """Whether none of the processes is left, after at most 5 s."""
    for _ in range(50):
        if not any(map(is_alive, pids)):
            return True
        time.sleep(0.1)
    return False


def write_vm(directory, source):
    """A program that starts as a VM does. Windows needs a file of commands."""
    vm = pathlib.Path(directory) / "vm"
    vm.write_text(source)
    vm.chmod(0o755)
    if not check_async.WINDOWS:
        return vm
    commands = vm.with_suffix(".cmd")
    commands.write_text(f'@"{sys.executable}" "{vm}" %*\n')
    return commands


def failure(vm, directory):
    """What the script says at the end, and what it printed."""
    printed = io.StringIO()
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
    return said, printed.getvalue()


def main():
    check_async.LIMIT = 2
    wrong = 0
    with tempfile.TemporaryDirectory() as directory:
        for name, source, expected, texts in CASES:
            said, printed = failure(write_vm(directory, source), directory)
            problems = [f"it does not print: {text}" for text in ["the VM wrote this", *texts] if text not in printed]
            if not isinstance(said, SystemExit) or str(said) != expected:
                problems.append(f"it ends with {said!r}")
            processes = pathlib.Path(directory) / "processes"
            if not have_ended([int(each) for each in processes.read_text().split()]):
                problems.append("a process is left")
            print(f"{name}: {'; '.join(problems) or 'as it must be'}")
            wrong += bool(problems)
    sys.exit(1 if wrong else 0)


if __name__ == "__main__":
    main()
