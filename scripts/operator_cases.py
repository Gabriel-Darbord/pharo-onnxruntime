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
    <case>/case.json    the values that go in, the ones ONNX expects, and
                        what Python gave: "outputs", or "error"
    <case>/tensors.bin  the elements of these tensors, one after the other

A tensor is {"name", "type", "shape"} and either "offset" and "length", its
place in tensors.bin, or "strings". Its elements are laid out as in the memory
of ONNX Runtime: little-endian, row by row, and packed in bytes from the low
bits for the types smaller than a byte.

A value that is no tensor has a "name", a "type" such as seq(tensor(float)), and
one of these:

    "sequence"          a list of values, in their order
    "keys", "values"    two tensors of the same size: the entries of a map
    "absent"            true, for an optional value that holds nothing

The "type" of an optional value that holds something is the type of what it
holds. A case with such a value has "nested", which names the first one.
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
    if kind == "map_type":
        key, value = type_proto.map_type.key_type, type_proto.map_type.value_type
        return f"map({type_name(key)},{declared_type(value)})"
    raise TypeError(f"no value of the kind {kind} can be written")


def is_tensor(value):
    """Whether a value of case.json is a tensor."""
    return "shape" in value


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

    def add_value(self, name, type_proto, value):
        """Adds a value of any kind, as the type the model declares."""
        kind = type_proto.WhichOneof("value")
        if kind == "tensor_type":
            return self.add(name, type_proto.tensor_type.elem_type, value)
        description = {"name": name, "type": declared_type(type_proto)}
        if kind == "optional_type":
            if value is None:
                return description | {"absent": True}
            return self.add_value(name, type_proto.optional_type.elem_type, value)
        if kind == "sequence_type":
            item_type = type_proto.sequence_type.elem_type
            items = [self.add_value(f"{name}[{n}]", item_type, item) for n, item in enumerate(value, 1)]
            return description | {"sequence": items}
        key_type = type_proto.map_type.key_type
        value_type = type_proto.map_type.value_type.tensor_type.elem_type
        return description | {
            "keys": self.map_tensor(f"{name} keys", key_type, value.keys()),
            "values": self.map_tensor(f"{name} values", value_type, value.values()),
        }

    def map_tensor(self, name, elem_type, elements):
        dtype = object if elem_type == TensorProto.STRING else helper.tensor_dtype_to_np_dtype(elem_type)
        return self.add(name, elem_type, np.array(list(elements), dtype=dtype))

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


def python_value(value, content):
    """What the binding takes for a value of any kind."""
    if is_tensor(value):
        return numpy_value(value, content)
    if "absent" in value:
        return None
    if "sequence" in value:
        return [python_value(item, content) for item in value["sequence"]]
    keys, values = (numpy_value(value[each], content).tolist() for each in ("keys", "values"))
    return dict(zip(keys, values, strict=True))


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
    """What Python gives for a case: an error or the outputs."""
    try:
        session = open_session(model)
    except Exception as error:
        return {"error": error_of("open", error)}, None
    # The binding makes no OrtValue of strings or of nested values, and no array
    # of the types that NumPy lacks: a case with one of the first goes in and out
    # as Python objects, any other as OrtValues.
    objects = (
        any(not is_tensor(value) or value["type"] == "string" for value in inputs)
        or any(not output.type.startswith("tensor(") for output in session.get_outputs())
    )
    convert, run = (
        (python_value, session.run) if objects else (ort_value, session.run_with_ort_values)
    )
    feeds = {value["name"]: convert(value, content) for value in inputs}
    try:
        return None, run(output_names, feeds)
    except Exception as error:
        return {"error": error_of("run", error)}, None


def differences(case, expected, outputs):
    """Where the outputs are not the ones ONNX expects, by its own comparison
    (onnx.backend.test.runner.Runner.assert_similar_outputs)."""
    found = []
    for wanted, given in zip(expected, outputs, strict=True):
        found += value_differences(case, wanted, given)
    return found


def value_differences(case, wanted, given):
    name = wanted["name"]
    if wanted["type"] != given["type"]:
        return [f"{name}: type {given['type']}, expected {wanted['type']}"]
    if is_tensor(wanted):
        return tensor_differences(case, wanted, given)
    if "absent" in wanted or "absent" in given:
        same = "absent" in wanted and "absent" in given
        return [] if same else [f"{name}: only one of the two values is absent"]
    if "sequence" in wanted:
        sizes = len(given["sequence"]), len(wanted["sequence"])
        if sizes[0] != sizes[1]:
            return [f"{name}: {sizes[0]} values, expected {sizes[1]}"]
        pairs = zip(wanted["sequence"], given["sequence"], strict=True)
        return [each for pair in pairs for each in value_differences(case, *pair)]
    return [
        each for part in ("keys", "values") for each in value_differences(case, wanted[part], given[part])
    ]


def tensor_differences(case, wanted, given):
    name = wanted["name"]
    if wanted["shape"] != given["shape"]:
        return [f"{name}: shape {given['shape']}, expected {wanted['shape']}"]
    if wanted["type"] == "string":
        return [] if wanted["strings"] == given["strings"] else [f"{name}: other strings than expected"]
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
        return [f"{name}: " + "; ".join(lines[:2])]
    return []


def same_value(value, content, other, other_content):
    """Whether two values have the same types, sizes, order and bytes."""
    if isinstance(value, list):
        return len(value) == len(other) and all(
            same_value(one, content, two, other_content) for one, two in zip(value, other, strict=True)
        )
    if not isinstance(value, dict):
        return value == other
    if value.keys() != other.keys():
        return False
    if "offset" in value and (
        content[value["offset"] : value["offset"] + value["length"]]
        != other_content[other["offset"] : other["offset"] + other["length"]]
    ):
        return False
    return all(
        same_value(value[key], content, other[key], other_content) for key in value if key != "offset"
    )


class Case:
    def __init__(self, test_case):
        self.name = test_case.name
        self.model = test_case.model
        self.rtol, self.atol = test_case.rtol, test_case.atol
        ((self.inputs, self.expected),) = test_case.data_sets
        self.tensors = TensorFile()

    def nested(self):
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
        nested = self.nested()
        if nested:
            description["nested"] = nested

        names = [value.name for value in graph.input]
        initialized = {initializer.name for initializer in graph.initializer}
        if len(self.inputs) != len(names):
            names = [name for name in names if name not in initialized]
        types = {value.name: value.type for value in [*graph.input, *graph.output]}
        output_names = [value.name for value in graph.output]
        inputs = [
            self.tensors.add_value(name, types[name], value)
            for name, value in zip(names, self.inputs, strict=True)
        ]
        expected = [
            self.tensors.add_value(name, types[name], value)
            for name, value in zip(output_names, self.expected, strict=True)
        ]
        description |= {"inputs": inputs, "expected": expected}

        error, values = python_result(model, inputs, output_names, self.tensors.content)
        if error:
            description["python"] = error
            return model, description
        outputs = self.outputs(self.tensors, output_names, values)
        description["python"] = {"outputs": outputs}
        changing = self.changing_outputs(model, inputs, outputs)
        if changing:
            description["changing"] = changing
        found = differences(self, expected, outputs)
        if found:
            description["unexpected"] = found
        return model, description

    def outputs(self, tensors, names, values):
        """What Python gave, written in a file. A nested value has only the type
        that the model declares; a tensor says its own."""
        types = {value.name: value.type for value in self.model.graph.output}
        return [
            tensors.add_output(name, value)
            if types[name].WhichOneof("value") == "tensor_type"
            else tensors.add_value(name, types[name], value)
            for name, value in zip(names, values, strict=True)
        ]

    def changing_outputs(self, model, inputs, outputs):
        """The names of the outputs that are not the same at every run."""
        changing = set()
        names = [output["name"] for output in outputs]
        for _ in range(RUNS - 1):
            _, values = python_result(model, inputs, names, self.tensors.content)
            again = TensorFile()
            for output, other in zip(outputs, self.outputs(again, names, values), strict=True):
                if not same_value(output, self.tensors.content, other, again.content):
                    changing.add(output["name"])
        return sorted(changing)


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
    for test_case in cases:
        case = Case(test_case)
        model, description = case.description()
        target = directory / case.name
        target.mkdir(parents=True)
        (target / "model.onnx").write_bytes(model)
        (target / "tensors.bin").write_bytes(case.tensors.content)
        write_json(target / "case.json", description)
        names.append(case.name)
        kind = "nested" if "nested" in description else "dense"
        counts[kind] += 1
        counts[f"{kind}, {'failed' if 'error' in description['python'] else 'ran'}"] += 1
        if "changing" in description:
            counts[f"{kind}, ran, outputs change"] += 1
        if "unexpected" in description:
            counts[f"{kind}, ran, not as ONNX expects"] += 1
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
