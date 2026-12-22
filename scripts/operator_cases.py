# /// script
# requires-python = ">=3.12"
# dependencies = [
#   "onnx==1.23.2",
#   "onnxruntime==1.32.0",
#   "numpy==2.5.5",
#   "ml-dtypes==0.7.0",
# ]
# ///
"""Write the operator test cases of ONNX to disk, with what Python gives for them.

    uv run --locked --script scripts/operator_cases.py <directory>

The cases come from the package onnx 1.23.2 (Apache-2.0,
https://github.com/onnx/onnx/tree/v1.23.2/onnx/backend/test/case/node), which
holds them as code. Each one is run through the official Python binding of
ONNX Runtime 1.32.0, with the options of SESSION_OPTIONS.

What it writes, so that a reader needs no Protobuf library:

    cases.json          the versions, the options and the names of the cases
    <case>/model.onnx   the model
    <case>/case.json    the tensors that go in, the ones ONNX expects, and
                        what Python gave: "outputs", or "error"
    <case>/tensors.bin  the elements of these tensors, one after the other

A tensor is {"name", "type", "shape"} and either "offset" and "length", its
place in tensors.bin, or "strings". Its elements are laid out as in the memory
of ONNX Runtime: little-endian, row by row, and packed in bytes from the low
bits for the types smaller than a byte.
"""

import collections
import ctypes
import json
import os
import pathlib
import platform
import re
import sys
import warnings

# The official builds send usage events to Microsoft unless this is set.
os.environ["ORT_DISABLE_TELEMETRY"] = "1"

import numpy as np
import onnx
import onnxruntime as ort
from onnx import TensorProto, helper, numpy_helper
from onnx.backend.test import loader

SESSION_OPTIONS = {"intraOpThreads": 1, "interOpThreads": 1, "optimization": "all"}

# How many times a case is run, to find those whose outputs change by themselves.
RUNS = 5

STATUS_CODES = {
    "Fail": 1, "InvalidArgument": 2, "NoSuchFile": 3, "NoModel": 4, "EngineError": 5,
    "RuntimeException": 6, "InvalidProtobuf": 7, "ModelLoaded": 8, "NotImplemented": 9,
    "InvalidGraph": 10, "EPFail": 11,
}  # fmt: skip


def type_name(elem_type):
    return TensorProto.DataType.Name(elem_type).lower()


def declared_type(type_proto):
    """The type as ONNX writes it, such as tensor(float) or seq(tensor(float))."""
    kind = type_proto.WhichOneof("value")
    if kind == "tensor_type":
        return f"tensor({type_name(type_proto.tensor_type.elem_type)})"
    if kind == "sequence_type":
        return f"seq({declared_type(type_proto.sequence_type.elem_type)})"
    if kind == "optional_type":
        return f"optional({declared_type(type_proto.optional_type.elem_type)})"
    return str(kind)


class TensorFile:
    """Collects the elements of the tensors of one case."""

    def __init__(self):
        self.content = bytearray()

    def bytes_tensor(self, name, elem_type, shape, data):
        offset = len(self.content)
        self.content += data
        return {
            "name": name,
            "type": type_name(elem_type),
            "shape": [int(dim) for dim in shape],
            "offset": offset,
            "length": len(data),
        }

    def strings_tensor(self, name, shape, strings):
        return {
            "name": name,
            "type": "string",
            "shape": [int(dim) for dim in shape],
            "strings": [s.decode() if isinstance(s, bytes) else str(s) for s in strings],
        }

    def add(self, name, elem_type, value):
        """Adds a value of the package, as the type the model declares."""
        if elem_type == TensorProto.STRING:
            array = np.asarray(value)
            return self.strings_tensor(name, array.shape, array.ravel().tolist())
        shape, data = memory_layout(value, elem_type)
        return self.bytes_tensor(name, elem_type, shape, data)

    def add_output(self, name, value):
        """Adds what Python gave: an OrtValue, or an array for a case with strings."""
        if isinstance(value, np.ndarray):
            return self.add(name, output_type(value), value)
        if value.element_type() == TensorProto.STRING:
            return self.strings_tensor(name, value.shape(), value.numpy().ravel().tolist())
        return self.bytes_tensor(name, value.element_type(), value.shape(), raw_bytes(value))


def output_type(array):
    return TensorProto.STRING if array.dtype.kind in "OUS" else helper.np_dtype_to_tensor_dtype(array.dtype)


def memory_layout(value, elem_type):
    """The shape and the bytes of a value, as ONNX Runtime keeps them in memory."""
    if isinstance(value, TensorProto):
        proto = value
    else:
        proto = numpy_helper.from_array(np.asarray(value))
    if proto.data_type != elem_type:
        raise TypeError(f"{type_name(proto.data_type)} given for {type_name(elem_type)}")
    if not proto.HasField("raw_data"):
        proto = numpy_helper.from_array(numpy_helper.to_array(proto))
    return list(proto.dims), proto.raw_data


def raw_bytes(value):
    size = value.tensor_size_in_bytes()
    return ctypes.string_at(value.data_ptr(), size) if size else b""


def ort_value(tensor, content):
    elem_type = TensorProto.DataType.Value(tensor["type"].upper())
    value = ort.OrtValue.ortvalue_from_shape_and_type(tensor["shape"], elem_type)
    data = bytes(content[tensor["offset"] : tensor["offset"] + tensor["length"]])
    if value.tensor_size_in_bytes() != len(data):
        raise ValueError(f"{len(data)} bytes given for {value.tensor_size_in_bytes()}")
    if data:
        ctypes.memmove(value.data_ptr(), data, len(data))
    return value


def numpy_value(tensor, content):
    if tensor["type"] == "string":
        return np.array(tensor["strings"], dtype=object).reshape(tensor["shape"])
    return array_of(tensor, content)


def array_of(tensor, content):
    proto = TensorProto(
        data_type=TensorProto.DataType.Value(tensor["type"].upper()),
        dims=tensor["shape"],
        raw_data=bytes(content[tensor["offset"] : tensor["offset"] + tensor["length"]]),
    )
    return numpy_helper.to_array(proto)


def open_session(model):
    options = ort.SessionOptions()
    options.intra_op_num_threads = SESSION_OPTIONS["intraOpThreads"]
    options.inter_op_num_threads = SESSION_OPTIONS["interOpThreads"]
    options.graph_optimization_level = ort.GraphOptimizationLevel.ORT_ENABLE_ALL
    options.log_severity_level = 4
    return ort.InferenceSession(model, options, providers=["CPUExecutionProvider"])


def error_of(step, error):
    """The code and the message of the status that the binding made an exception of."""
    code = STATUS_CODES.get(type(error).__name__)
    if code is None:
        raise error
    message = re.sub(r"^\[ONNXRuntimeError\] : \d+ : \w+ : ", "", str(error))
    return {"step": step, "code": code, "message": message}


def python_result(model, inputs, output_names, content):
    """What Python gives for a case whose values are all dense tensors."""
    try:
        session = open_session(model)
    except Exception as error:
        return {"error": error_of("open", error)}, None
    # The binding makes no OrtValue of strings, and no array of the types that
    # NumPy lacks: a case with strings goes in as arrays, any other as OrtValues.
    strings = any(tensor["type"] == "string" for tensor in inputs)
    convert, run = (
        (numpy_value, session.run) if strings else (ort_value, session.run_with_ort_values)
    )
    feeds = {tensor["name"]: convert(tensor, content) for tensor in inputs}
    try:
        return None, run(output_names, feeds)
    except Exception as error:
        return {"error": error_of("run", error)}, None


def differences(case, expected, outputs):
    """Where the outputs are not the ones ONNX expects, by its own comparison
    (onnx.backend.test.runner.Runner.assert_similar_outputs)."""
    found = []
    for wanted, given in zip(expected, outputs, strict=True):
        name = wanted["name"]
        if wanted["type"] != given["type"]:
            found.append(f"{name}: type {given['type']}, expected {wanted['type']}")
        elif wanted["shape"] != given["shape"]:
            found.append(f"{name}: shape {given['shape']}, expected {wanted['shape']}")
        elif wanted["type"] == "string":
            if wanted["strings"] != given["strings"]:
                found.append(f"{name}: other strings than expected")
        else:
            content = case.tensors.content
            x, y = array_of(given, content), array_of(wanted, content)
            try:
                if np.issubdtype(y.dtype, np.floating) or y.dtype.kind == "V":
                    np.testing.assert_allclose(
                        x.astype(np.float64), y.astype(np.float64), rtol=case.rtol, atol=case.atol
                    )
                else:
                    np.testing.assert_array_equal(x, y)
            except AssertionError as error:
                lines = [line.strip() for line in str(error).splitlines() if line.strip()]
                found.append(f"{name}: " + "; ".join(lines[:2]))
    return found


class Case:
    def __init__(self, test_case):
        self.name = test_case.name
        self.model = test_case.model
        self.rtol, self.atol = test_case.rtol, test_case.atol
        ((self.inputs, self.expected),) = test_case.data_sets
        self.tensors = TensorFile()

    def not_dense(self):
        """The first value of the model that is no dense tensor, or None."""
        for value in [*self.model.graph.input, *self.model.graph.output]:
            if value.type.WhichOneof("value") != "tensor_type":
                return f"{value.name} is {declared_type(value.type)}"
        return None

    def description(self):
        graph = self.model.graph
        description = {
            "name": self.name,
            "operators": sorted({node.op_type for node in graph.node}),
            "rtol": self.rtol,
            "atol": self.atol,
            "options": SESSION_OPTIONS,
        }
        model = self.model.SerializeToString()
        reason = self.not_dense()
        if reason:
            description["notDense"] = reason
            description["python"] = self.not_dense_result(model)
            return model, description

        names = [value.name for value in graph.input]
        initialized = {initializer.name for initializer in graph.initializer}
        if len(self.inputs) != len(names):
            names = [name for name in names if name not in initialized]
        types = {value.name: value.type.tensor_type.elem_type for value in [*graph.input, *graph.output]}
        output_names = [value.name for value in graph.output]
        inputs = [
            self.tensors.add(name, types[name], value)
            for name, value in zip(names, self.inputs, strict=True)
        ]
        expected = [
            self.tensors.add(name, types[name], value)
            for name, value in zip(output_names, self.expected, strict=True)
        ]
        description |= {"inputs": inputs, "expected": expected}

        error, values = python_result(model, inputs, output_names, self.tensors.content)
        if error:
            description["python"] = error
            return model, description
        outputs = [
            self.tensors.add_output(name, value)
            for name, value in zip(output_names, values, strict=True)
        ]
        description["python"] = {"outputs": outputs}
        changing = self.changing_outputs(model, inputs, outputs)
        if changing:
            description["changing"] = changing
        found = differences(self, expected, outputs)
        if found:
            description["unexpected"] = found
        return model, description

    def changing_outputs(self, model, inputs, outputs):
        """The names of the outputs that are not the same at every run."""
        changing = set()
        for _ in range(RUNS - 1):
            _, values = python_result(
                model, inputs, [output["name"] for output in outputs], self.tensors.content
            )
            for output, value in zip(outputs, values, strict=True):
                again = TensorFile()
                tensor = again.add_output(output["name"], value)
                same = tensor["shape"] == output["shape"] and (
                    tensor["strings"] == output["strings"]
                    if output["type"] == "string"
                    else again.content
                    == self.tensors.content[output["offset"] : output["offset"] + output["length"]]
                )
                if not same:
                    changing.add(output["name"])
        return sorted(changing)

    def not_dense_result(self, model):
        """Whether Python runs it at all: its values are not compared."""
        try:
            session = open_session(model)
        except Exception as error:
            return {"error": error_of("open", error)}
        names = [value.name for value in session.get_inputs()]
        try:
            session.run(None, dict(zip(names, self.inputs, strict=True)))
        except Exception as error:
            if type(error).__name__ in STATUS_CODES:
                return {"error": error_of("run", error)}
            return {"error": {"step": "run", "code": 0, "message": str(error)}}
        return {"ran": True}


def write_json(path, value):
    path.write_text(json.dumps(value, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")


def main(directory):
    if directory.exists() and any(directory.iterdir()):
        sys.exit(f"{directory} is not empty: give a new directory.")
    with warnings.catch_warnings():
        # The package computes infinities and NaN on purpose.
        warnings.simplefilter("ignore", RuntimeWarning)
        cases = loader.load_node_model_tests()
    counts = collections.Counter()
    names = []
    unexpected = {}
    for test_case in cases:
        case = Case(test_case)
        model, description = case.description()
        target = directory / case.name
        target.mkdir(parents=True)
        (target / "model.onnx").write_bytes(model)
        (target / "tensors.bin").write_bytes(case.tensors.content)
        write_json(target / "case.json", description)
        names.append(case.name)
        kind = "not dense" if "notDense" in description else "dense"
        counts[kind] += 1
        counts[f"{kind}, {'failed' if 'error' in description['python'] else 'ran'}"] += 1
        if "changing" in description:
            counts["dense, ran, outputs change"] += 1
        if "unexpected" in description:
            unexpected[case.name] = description["unexpected"]
    counts["dense, ran, not as ONNX expects"] = len(unexpected)
    index = {
        "onnx": onnx.__version__,
        "onnxruntime": ort.__version__,
        "platform": f"{platform.system()} {platform.machine()}",
        "options": SESSION_OPTIONS,
        "counts": dict(counts),
        "cases": names,
    }
    write_json(directory / "cases.json", index)
    print(f"{len(names)} cases of onnx {onnx.__version__}, onnxruntime {ort.__version__}")
    for kind, count in counts.items():
        print(f"{count:6} {kind}")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(pathlib.Path(sys.argv[1]))
