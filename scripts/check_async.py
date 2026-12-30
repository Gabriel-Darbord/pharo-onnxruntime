# /// script
# requires-python = ">=3.12"
# dependencies = [
#   "onnx==1.23.2",
#   "onnxruntime==1.32.0",
#   "numpy==2.5.5",
# ]
# ///
"""Watch a Pharo image from outside while it runs and opens models, and compare with Python.

    uv run --locked --script scripts/check_async.py <vm> <image> [options]

    --runs N      how many long runs to watch in each way (3 when not given)
    --only-sync   watch only `run:`, for an image without `runAsync:`

The image must hold the group Tests of the baseline, and find ONNX Runtime. The
script starts it, without saving it, and stops it at the end. Both talk through
a socket of this machine: see the class ORTRemoteRuns. The times are the ones of
this script, so they are right also when the image is frozen.

What is checked:

- A run of some seconds with `run:`, then with `runAsync:`. The image sends a
  heartbeat every 50 ms. The script waits until the processor time of the VM
  shows that the runtime works, and then sends a request. With `runAsync:`, the
  reply must come before the end of the run, with at least ten heartbeats.
- What a run answers when its inputs and its session are closed or forgotten
  before it starts or while it works. Python gives the right answer. The script
  also spoils each answer, to show that the comparison sees it.
- A run to its end, one that is cancelled before it starts, and one that is
  cancelled while it works, in Python and in Pharo.
- The memory of the VM over batches of runs.
- The opening of a model of 512 MiB, once in the thread of the image, as the
  library did it before, and then with `onFile:`. A process of the image ticks
  every 10 ms. With `onFile:` it must never be more than 100 ms late.

It prints Markdown, and fails when something is not as it must be.
"""

import argparse
import copy
import ctypes
import hashlib
import json
import os
import pathlib
import platform
import queue
import signal
import socket
import subprocess
import sys
import tempfile
import threading
import time

# The official builds send usage events to Microsoft unless this is set.
os.environ["ORT_DISABLE_TELEMETRY"] = "1"

import numpy as np
import onnxruntime as ort
from onnx import TensorProto, helper

sys.dont_write_bytecode = True
import test_models

ZIPMAP = pathlib.Path(__file__).parent.parent / "examples/iris/zipmap/strings.onnx"
TYPES = {"tensor(float)": np.float32, "tensor(int64)": np.int64}

WINDOWS = sys.platform == "win32"

# The time that a long run should take, and the least that counts.
LONG, SHORTEST = 2.8, 2.0
# Nothing that is waited for should take as long.
LIMIT = 20
# How late a process of the image may be, in milliseconds, while a model opens.
LATE = 100

# The products of this matrix stay near 0.8. With numbers around zero they would
# shrink at each step, and become too small for a normal 32-bit float. Some
# processors need 70 times as long for those, so a long run would never end there.
MATRIX = np.random.default_rng(1).uniform(0, 0.01, (256, 256)).astype(np.float32).tolist()


def product(steps):
    return {"steps": steps, "x": MATRIX}


def check(condition, text):
    if not condition:
        raise SystemExit(f"FAILED: {text}")


# ---- Python ----------------------------------------------------------------


def session(path):
    options = ort.SessionOptions()
    options.intra_op_num_threads = 1
    return ort.InferenceSession(str(path), options, providers=["CPUExecutionProvider"])


def feeds(of, inputs):
    """The inputs as arrays of the types that the model declares."""
    made = {}
    for each in of.get_inputs():
        value = inputs[each.name]
        if each.type.startswith("seq("):
            made[each.name] = [np.array(item, TYPES[each.type[4:-1]]) for item in value]
        else:
            made[each.name] = np.array(value, TYPES[each.type])
    return made


def plain(value):
    if isinstance(value, (np.ndarray, np.generic)):
        return value.tolist()
    if isinstance(value, list):
        return [plain(each) for each in value]
    if isinstance(value, dict):
        return {key: plain(each) for key, each in value.items()}
    return value


def python_answer(path, inputs, options=None):
    of = session(path)
    names = [each.name for each in of.get_outputs()]
    return dict(zip(names, map(plain, of.run(names, feeds(of, inputs), options))))


def same(one, other):
    """The same structure and the same numbers. A 32-bit float is the same
    number in both, as Pharo and Python write all the digits it needs."""
    if isinstance(one, dict) and isinstance(other, dict):
        return one.keys() == other.keys() and all(same(one[key], other[key]) for key in one)
    if isinstance(one, list) and isinstance(other, list):
        return len(one) == len(other) and all(map(same, one, other))
    return one == other


def spoiled(answer):
    """The answer with one number changed, the last one."""
    answer = copy.deepcopy(answer)

    def spoil(holder):
        key = list(holder)[-1] if isinstance(holder, dict) else len(holder) - 1
        if isinstance(holder[key], (dict, list)):
            spoil(holder[key])
        else:
            holder[key] += 0.001

    spoil(answer)
    return answer


# ---- The processes of Windows ------------------------------------------------


def ask_windows(pid, function, answer, *arguments):
    """What a function of Windows writes into this memory about a process."""
    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel.OpenProcess.restype = ctypes.c_void_p
    limited = 0x1000  # PROCESS_QUERY_LIMITED_INFORMATION
    process = ctypes.c_void_p(kernel.OpenProcess(limited, False, pid))
    if not process:
        raise ctypes.WinError(ctypes.get_last_error())
    try:
        if not getattr(kernel, function)(process, answer, *arguments):
            raise ctypes.WinError(ctypes.get_last_error())
    finally:
        kernel.CloseHandle(process)
    return answer


# ---- The image ---------------------------------------------------------------


class Image:
    """A Pharo image that this script started, and what it says, with the time."""

    def __init__(self, vm, image, directory):
        # stop() can come at any time after the start of the VM, and reads these.
        self.pid = None
        self.asked = []
        self.beats = []
        self.events = queue.Queue()
        self.ids = 0
        self.directory = pathlib.Path(directory)
        listener = socket.create_server(("127.0.0.1", 0))
        listener.settimeout(LIMIT)
        port = listener.getsockname()[1]
        self.output = tempfile.TemporaryFile("w+", errors="replace")
        # The VM can be a script that only a shell starts, as the one of
        # smalltalkCI. Its processes make a group, which stop() ends. Windows
        # has no such group, and ends a process with the ones that it started.
        shell = [] if WINDOWS else ["sh", "-c", '"$0" "$@"']
        self.process = subprocess.Popen(
            [*shell, vm, "--headless", image, "--no-default-preferences", "eval", f"ORTRemoteRuns serveOn: {port}"],
            cwd=pathlib.Path(image).parent,
            stdout=self.output,
            stderr=subprocess.STDOUT,
            start_new_session=True,
        )
        try:
            self.connection, _ = listener.accept()
        except TimeoutError:
            self.stop()
            raise SystemExit("FAILED: the image did not start")
        finally:
            listener.close()
        self.connection.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        threading.Thread(target=self.read, daemon=True).start()
        try:
            _, event = self.expect("ready")
        except SystemExit:
            self.stop()
            raise
        self.pid = event["pid"]

    def read(self):
        try:
            with self.connection.makefile("r", encoding="utf-8") as lines:
                for line in lines:
                    now = time.perf_counter()
                    event = json.loads(line)
                    if event["event"] == "beat":
                        self.beats.append(now)
                    else:
                        self.events.put((now, event))
        except (ConnectionError, ValueError) as error:
            print(f"The connection to the image is lost: {error}", file=sys.stderr)
        self.events.put((time.perf_counter(), {"event": "gone"}))

    def ask(self, do, **what):
        self.connection.sendall((json.dumps({"do": do, **what}) + "\n").encode())
        now = time.perf_counter()
        self.asked.append((now, do, what))
        return now

    def run(self, way, model, inputs, **what):
        self.ids += 1
        self.ask("run", id=self.ids, way=way, model=str(model), inputs=self.written(inputs), answer=str(self.answer_of(self.ids)), **what)
        return self.ids

    def written(self, inputs):
        """The name of a file with these inputs."""
        text = json.dumps(inputs)
        file = self.directory / f"{hashlib.sha256(text.encode()).hexdigest()}.json"
        if not file.exists():
            file.write_text(text)
        return str(file)

    def expect(self, name, of=None):
        """The next event with this name, for this run. The others stay."""
        kept = []
        limit = time.perf_counter() + LIMIT
        try:
            while True:
                try:
                    now, event = self.events.get(timeout=max(0, limit - time.perf_counter()))
                except queue.Empty:
                    raise SystemExit(f"FAILED: the image did not say '{name}' in {LIMIT} s")
                if event["event"] == name and (of is None or event["id"] == of):
                    return now, event
                check(event["event"] != "gone", f"the image ended before it said '{name}'")
                kept.append((now, event))
        finally:
            for each in kept:
                self.events.put(each)

    def answer(self, of):
        """When this run ended, and with what."""
        end, _ = self.expect("ended", of)
        self.expect("answer", of)
        return end, json.loads(self.answer_of(of).read_text())

    def answer_of(self, of):
        return self.directory / f"answer-{of}.json"

    def processor_time(self):
        """The seconds of processor time that the VM used until now."""
        if sys.platform == "linux":
            fields = pathlib.Path(f"/proc/{self.pid}/stat").read_text().rsplit(")", 1)[1].split()
            return (int(fields[11]) + int(fields[12])) / os.sysconf("SC_CLK_TCK")
        if WINDOWS:
            # When it started, when it ended, and its time in the kernel and out of it, in units of 100 ns.
            times = (ctypes.c_uint64 * 4)()
            parts = [ctypes.byref(times, 8 * index) for index in range(1, 4)]
            ask_windows(self.pid, "GetProcessTimes", times, *parts)
            return (times[2] + times[3]) / 1e7
        text = subprocess.check_output(["ps", "-o", "time=", "-p", str(self.pid)], text=True)
        seconds = 0.0
        for part in text.strip().split(":"):
            seconds = seconds * 60 + float(part)
        return seconds

    def memory(self):
        """What the VM holds in memory, in MiB."""
        if WINDOWS:
            # The structure PROCESS_MEMORY_COUNTERS: WorkingSetSize is at 16.
            counters = (ctypes.c_uint64 * 9)(72)
            return ask_windows(self.pid, "K32GetProcessMemoryInfo", counters, 72)[2] / 2**20
        text = subprocess.check_output(["ps", "-o", "rss=", "-p", str(self.pid)], text=True)
        return int(text) / 1024

    def quit(self):
        self.ask("quit")
        try:
            code = self.process.wait(10)
        except subprocess.TimeoutExpired:
            code = "none, after 10 s"
        check(code == 0, f"the image ended with the code {code}")

    def stop(self):
        """After a failure: show what the image does and what the VM wrote, and
        end the processes that this script started. It signals no error, which
        would hide the failure."""
        if self.process.poll() is None:
            if self.pid:
                self.describe()
            try:
                if WINDOWS:
                    subprocess.run(["taskkill", "/t", "/f", "/pid", str(self.process.pid)], capture_output=True)
                else:
                    os.killpg(self.process.pid, signal.SIGKILL)
            except (ProcessLookupError, PermissionError):
                # They ended meanwhile. macOS refuses the signal to a process
                # that ended and that nobody waited for yet.
                pass
            self.process.wait()
        self.output.seek(0)
        print(self.output.read()[-20000:], file=sys.stderr)

    def describe(self):
        """Tell an image that is stuck from one that works or that waits. At
        SIGUSR1, the VM writes the stacks of all processes of the image. On
        macOS, this can end a VM that is inside ONNX Runtime, so it comes last.
        Windows has no such signal."""
        now, beats = time.perf_counter(), len(self.beats)
        for asked, do, what in self.asked[-3:]:
            print(f"Request {now - asked:.1f} s ago: {do} {what}", file=sys.stderr)
        last = f", the last one {now - self.beats[-1]:.1f} s ago" if beats else ""
        print(f"Heartbeats until now: {beats}{last}", file=sys.stderr)
        print(f"What the image said and nobody read: {[event for _, event in list(self.events.queue)]}", file=sys.stderr)
        try:
            used = self.processor_time()
            time.sleep(1)
            used = self.processor_time() - used
            print(f"In one more second: {len(self.beats) - beats} heartbeats, {used:.2f} s of processor time", file=sys.stderr)
            if WINDOWS:
                return
            os.kill(self.pid, signal.SIGUSR1)
            time.sleep(1)
            if self.process.poll() is not None:
                print("The VM ended when it was asked for its stacks, so they can be missing.", file=sys.stderr)
        except (OSError, subprocess.CalledProcessError) as error:
            print(f"The VM is gone: {error}", file=sys.stderr)


# ---- The checks --------------------------------------------------------------


def watch(image, way, path, steps):
    """One long run: how long it took, the heartbeats, and the reply."""
    run = image.run(way, path, product(steps))
    start, _ = image.expect("running", run)
    used = image.processor_time()
    # Only the runtime can use so much. A frozen image needs no more proof, but
    # it is watched in the same way.
    while (busy := image.processor_time() - used) < 0.3:
        check(time.perf_counter() < start + LIMIT, "the runtime does not work")
        time.sleep(0.02)
    asked = image.ask("ping")
    end, event = image.answer(run)
    replied, _ = image.expect("pong")
    beats = [each for each in list(image.beats) if start <= each <= end]
    gaps = [after - before for before, after in zip([start, *beats], [*beats, end])]
    return {
        "seconds": end - start,
        "beats": len(beats),
        "gap": max(gaps),
        "asked": asked - start,
        "busy": busy,
        "reply": replied - asked,
        "answered": replied < end,
        "outputs": event["outputs"],
    }


def calibrate(image, way, path):
    """How many steps take long enough here."""
    steps = 1000
    while True:
        run = image.run(way, path, product(steps))
        start, _ = image.expect("running", run)
        end, _ = image.answer(run)
        if end - start > 0.4:
            return int(steps * LONG / (end - start))
        steps *= 4


def check_responses(image, ways, path, count):
    steps = calibrate(image, ways[-1], path)
    answers = {}
    print("\n## A long run on one thread\n")
    print(f"{steps} steps should take {LONG} s.\n")
    print("| Way | Run | Steps | Time | Heartbeats | Longest gap | Request sent at | Reply after | Reply before the end |")
    print("| --- | --- | --- | --- | --- | --- | --- | --- | --- |")
    for way in ways:
        for number in range(1, count + 1):
            for _ in range(5):
                seen = watch(image, way, path, steps)
                if seen["seconds"] >= SHORTEST:
                    break
                # The processor is faster than when the steps were counted.
                steps = int(steps * LONG / seen["seconds"])
            print(
                f"| `{way}` | {number} | {steps} | {seen['seconds']:.2f} s | {seen['beats']} | {seen['gap'] * 1000:.0f} ms "
                f"| {seen['asked']:.2f} s | {seen['reply'] * 1000:.0f} ms | {'yes' if seen['answered'] else 'no'} |"
            )
            check(seen["seconds"] >= SHORTEST, "the run is too short to say something")
            if steps not in answers:
                answers[steps] = python_answer(path, product(steps))
            check(same(seen["outputs"], answers[steps]), "a long run answers something else than Python")
            if way != "run:":
                check(seen["answered"], "the reply came after the end of the run")
                check(seen["beats"] >= 10, "fewer than ten heartbeats during a run")
    return steps


def check_lifetimes(image, models):
    print("\n## Inputs and sessions that are closed or forgotten\n")
    print("| Model | What happens | Answer |\n| --- | --- | --- |")
    flowers = {"flowers": [[5.1, 3.5, 1.4, 0.2], [6.7, 3.0, 5.2, 2.3]]}
    cases = [
        ("mul_1.onnx", models["squares"], {"X": [[1, 2], [3, 4], [5, 6]]}),
        ("a sequence", models["sequences"], {"tensors": [[1.5, 2.5], [3.5]]}),
        ("a classifier with ZipMap", ZIPMAP, flowers),
    ]
    blocker = models["repeatedProduct"]
    for name, path, inputs in cases:
        expected = python_answer(path, inputs)
        check(not same(spoiled(expected), expected), f"{name}: a spoiled answer passes")
        for do in ("forget", "close"):
            # Another run is before it, so it is still in the queue.
            first = image.run("runAsync:", blocker, product(10**12))
            image.expect("running", first)
            run = image.run("runAsync:", path, inputs, fresh=True)
            image.ask(do, id=run)
            image.expect("collected")
            image.ask("cancel", id=first)
            image.expect("asked")
            _, event = image.answer(run)
            check(event["state"] == "completed", f"{name}: {event}")
            check(same(event["outputs"], expected), f"{name}: {event['outputs']} in Pharo, {expected} in Python")
            image.answer(first)
            print(f"| {name} | {do} before the start | the same as Python |")
    expected = python_answer(blocker, product(20000))
    for do in ("forget", "close"):
        run = image.run("runAsync:", blocker, product(20000), fresh=True)
        image.expect("running", run)
        image.ask(do, id=run)
        collected, _ = image.expect("collected")
        end, event = image.answer(run)
        check(collected < end, "the run ended before its inputs were closed")
        check(same(event["outputs"], expected), f"{do} while it works: another answer than Python")
        check(not same(spoiled(event["outputs"]), expected), "a spoiled answer passes")
        print(f"| the long product | {do} while it works | the same as Python |")


def python_cancel(path, steps, after):
    """The time until the run gave up, and what the runtime says."""
    of = session(path)
    options = ort.RunOptions()
    inputs = feeds(of, product(steps))
    asked = [time.perf_counter()]

    def terminate():
        asked[0] = time.perf_counter()
        options.terminate = True

    if after is None:
        terminate()
    else:
        threading.Timer(after, terminate).start()
    try:
        of.run(None, inputs, options)
    except Exception as error:
        took = time.perf_counter() - asked[0]
        message = str(error).strip().splitlines()[0]
    else:
        raise SystemExit("FAILED: Python was not interrupted")
    again = dict(zip(["y"], map(plain, of.run(["y"], feeds(of, product(100))))))
    return took, message, again


def check_cancels(image, models, steps):
    path = models["repeatedProduct"]
    reference = python_answer(path, product(100))
    print(f"\n## Cancelling the same run of {steps} steps\n")
    print("| Where | What | Ended after | What it says |\n| --- | --- | --- | --- |")

    start = time.perf_counter()
    python_answer(path, product(steps))
    full = time.perf_counter() - start
    print(f"| Python | to its end | {full:.2f} s | |")
    for what, after in (("marked before the start", None), ("cancelled after 0.5 s", 0.5)):
        took, message, again = python_cancel(path, steps, after)
        check(same(again, reference), "Python answers something else after a cancel")
        print(f"| Python | {what} | {took * 1000:.0f} ms after the cancel | {message} |")

    run = image.run("runAsync:", path, product(steps))
    start, _ = image.expect("running", run)
    waiting = image.run("runAsync:", path, product(steps))
    # Its inputs are read when the image replies.
    image.ask("ping")
    image.expect("pong")
    asked = image.ask("cancel", id=waiting)
    end, event = image.answer(waiting)
    check(event["state"] == "cancelled" and not event["hasStarted"], f"before the start: {event}")
    print(f"| Pharo | cancelled before the start | {(end - asked) * 1000:.0f} ms after the cancel | {event['error']} |")
    end, event = image.answer(run)
    check(event["state"] == "completed", f"to its end: {event}")
    print(f"| Pharo | to its end | {end - start:.2f} s | |")

    run = image.run("runAsync:", path, product(steps))
    start, _ = image.expect("running", run)
    time.sleep(0.5)
    asked = image.ask("cancel", id=run)
    end, event = image.answer(run)
    check(event["state"] == "cancelled" and event["hasStarted"], f"while it works: {event}")
    check(end - start < full * 0.75, "the run was cancelled, and still took its whole time")
    print(f"| Pharo | cancelled after 0.5 s | {(end - asked) * 1000:.0f} ms after the cancel | {event['error']} |")
    run = image.run("runAsync:", path, product(100))
    _, event = image.answer(run)
    check(same(event["outputs"], reference), "the session answers something else than Python after a cancel")
    print("| Pharo | the same session, 100 steps | | the same as Python |")

    shape = {"shape": [5000, 5000]}
    run = image.run("runAsync:", models["singleProduct"], shape)
    start, _ = image.expect("running", run)
    time.sleep(0.05)
    asked = image.ask("cancel", id=run)
    end, event = image.answer(run)
    check(event["state"] == "cancelled", f"one operator: {event}")
    print(f"| Pharo | one long operator, cancelled after 50 ms | {(end - asked) * 1000:.0f} ms after the cancel | |")


def check_memory(image, models):
    print("\n## Memory of the VM over batches of 300 runs\n")
    print("| Model | After each batch |\n| --- | --- |")
    row = [[0.5] * 1000] * 50
    for name, inputs in (("squares", {"X": [[1, 2], [3, 4], [5, 6]]}), ("sequences", {"tensors": row})):
        seen = []
        for _ in range(6):
            image.ask("repeat", model=str(models[name]), inputs=image.written(inputs), count=300)
            image.expect("collected")
            seen.append(image.memory())
        print(f"| `{name}` | {', '.join(f'{each:.0f}' for each in seen)} MiB |")
        # One batch of "sequences" answers 57 MiB of numbers.
        check(seen[-1] - seen[2] < 30, f"{name}: the memory grows")


def write_large_model(path, layers=8, side=4096):
    """Matrices of 64 MiB each. A row of numbers is multiplied by all of them."""
    random = np.random.default_rng(1)
    names = ["x", *(f"h{index}" for index in range(1, layers)), "y"]
    weights = [
        # The products stay near the numbers of the row.
        helper.make_tensor(f"w{index}", TensorProto.FLOAT, [side, side], (random.random((side, side), np.float32) * (2 / side)).tobytes(), raw=True)
        for index in range(layers)
    ]
    row = [1, side]
    graph = helper.make_graph(
        [helper.make_node("MatMul", [names[index], f"w{index}"], [names[index + 1]]) for index in range(layers)],
        "large",
        [helper.make_tensor_value_info("x", TensorProto.FLOAT, row)],
        [helper.make_tensor_value_info("y", TensorProto.FLOAT, row)],
        initializer=weights,
    )
    made = helper.make_model(graph, opset_imports=[helper.make_opsetid("", 18)], ir_version=10)
    path.write_bytes(made.SerializeToString())


def check_opening(image, path):
    write_large_model(path)
    print(f"\n## Opening a model of {path.stat().st_size / 2**20:.0f} MiB\n")
    print("A process of the image ticks every 10 ms.\n")
    print("| Way | Opening | Time | Ticks | Latest tick | Longest gap between heartbeats |")
    print("| --- | --- | --- | --- | --- | --- |")
    for way in ("inTheImage", "onFile:"):
        for number in range(1, 4):
            image.ask("open", way=way, model=str(path))
            start, _ = image.expect("opening")
            end, event = image.expect("opened")
            beats = [each for each in list(image.beats) if start <= each <= end]
            gap = max(after - before for before, after in zip([start, *beats], [*beats, end]))
            late = max(event["late"])
            name = "in the thread of the image" if way == "inTheImage" else f"`{way}`"
            print(f"| {name} | {number} | {event['seconds']:.2f} s | {len(event['late'])} | {late:.0f} ms late | {gap * 1000:.0f} ms |")
            if way == "onFile:":
                check(late <= LATE, f"a process was {late:.0f} ms late while a model opened")
            else:
                # Otherwise the ticks would show nothing.
                check(late >= event["seconds"] * 500, "the thread of the image was not busy")
    inputs = {"x": [[1] * 4096]}
    run = image.run("runAsync:", path, inputs)
    _, event = image.answer(run)
    check(same(event["outputs"], python_answer(path, inputs)), "the large model answers something else than Python")
    print("\nIt answers the same as in Python.")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("vm")
    parser.add_argument("image")
    parser.add_argument("--runs", type=int, default=3)
    parser.add_argument("--only-sync", action="store_true")
    arguments = parser.parse_args()
    sys.stdout.reconfigure(line_buffering=True)
    print(f"# Runs of ONNX Runtime {ort.__version__} watched from outside, {platform.system()} {platform.machine()}")
    with tempfile.TemporaryDirectory() as directory:
        models = {}
        for name, made in test_models.models():
            models[name] = pathlib.Path(directory) / f"{name}.onnx"
            models[name].write_bytes(made.SerializeToString())
        image = Image(arguments.vm, str(pathlib.Path(arguments.image).resolve()), directory)
        try:
            ways = ["run:"] if arguments.only_sync else ["run:", "runAsync:"]
            steps = check_responses(image, ways, models["repeatedProduct"], arguments.runs)
            if not arguments.only_sync:
                check_lifetimes(image, models)
                check_cancels(image, models, steps)
                check_memory(image, models)
                check_opening(image, pathlib.Path(directory) / "large.onnx")
            image.quit()
        except BaseException:
            image.stop()
            raise
    print("\nAll as it must be.")


if __name__ == "__main__":
    main()
