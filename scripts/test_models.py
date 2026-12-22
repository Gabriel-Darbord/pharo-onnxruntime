# /// script
# requires-python = ">=3.12"
# dependencies = [
#     "onnx==1.23.2",
# ]
# ///
"""Print the small models that the tests of the binding use.

Usage: uv run --locked --script scripts/test_models.py

Each line is the name of a method of the class ORTTestModels, and the model
that the method holds, in base64.
"""

import base64

from onnx import TensorProto, helper

FLOAT = TensorProto.FLOAT
INT64 = TensorProto.INT64
STRING = TensorProto.STRING
OPSETS = [helper.make_opsetid("", 18), helper.make_opsetid("ai.onnx.ml", 3)]


def tensor(name, type, shape):
    return helper.make_tensor_value_info(name, type, shape)


def value(name, type):
    return helper.make_value_info(name, type)


def model(name, nodes, inputs, outputs, **options):
    graph = helper.make_graph(
        nodes,
        name,
        inputs,
        outputs,
        doc_string=options.pop("graph_doc", ""),
        initializer=options.pop("initializer", None),
    )
    return helper.make_model(graph, opset_imports=OPSETS, ir_version=10, **options)


def models():
    node = helper.make_node
    float_type = helper.make_tensor_type_proto(FLOAT, None)

    arithmetic = model(
        "arithmetic",
        [node("Add", ["a", "b"], ["sum"]), node("Mul", ["a", "b"], ["product"])],
        [tensor("a", FLOAT, ["rows", 2]), tensor("b", FLOAT, ["rows", 2])],
        [tensor("sum", FLOAT, ["rows", 2]), tensor("product", FLOAT, ["rows", 2])],
        producer_name="test_models.py",
        domain="org.example",
        model_version=7,
        doc_string="Adds and multiplies",
        graph_doc="Two nodes",
    )
    helper.set_model_props(arithmetic, {"author": "nobody", "place": "d\u00e9j\u00e0 vu"})
    yield "arithmetic", arithmetic

    # Declares no shape at all.
    yield "strings", model(
        "strings",
        [node("Identity", ["text"], ["same"])],
        [tensor("text", STRING, None)],
        [tensor("same", STRING, None)],
    )

    # Fails when the shape does not fit the data: nothing says it before the run.
    yield "reshape", model(
        "reshape",
        [node("Reshape", ["data", "shape"], ["reshaped"])],
        [tensor("data", FLOAT, [None]), tensor("shape", INT64, [None])],
        [tensor("reshaped", FLOAT, None)],
    )

    yield "otherOutputs", model(
        "other_outputs",
        [
            node("Identity", ["x"], ["dense"]),
            node("SequenceConstruct", ["x", "x"], ["sequence"]),
            node("ZipMap", ["x"], ["maps"], domain="ai.onnx.ml", classlabels_int64s=[0, 1]),
            node("Optional", ["x"], ["optional"]),
        ],
        [tensor("x", FLOAT, [1, 2])],
        [
            tensor("dense", FLOAT, [1, 2]),
            value("sequence", helper.make_sequence_type_proto(float_type)),
            value(
                "maps",
                helper.make_sequence_type_proto(helper.make_map_type_proto(INT64, helper.make_tensor_type_proto(FLOAT, []))),
            ),
            value("optional", helper.make_optional_type_proto(float_type)),
        ],
    )

    yield "sequenceInput", model(
        "sequence_input",
        [
            node("Constant", [], ["zero"], value=helper.make_tensor("zero", INT64, [], [0])),
            node("SequenceAt", ["sequence", "zero"], ["first"]),
        ],
        [value("sequence", helper.make_sequence_type_proto(float_type))],
        [tensor("first", FLOAT, None)],
    )

    # The input "offset" is also an initializer, which gives its default value.
    # "scale" is only an initializer: it is a constant, and no input.
    yield "defaultInput", model(
        "default_input",
        [node("Mul", ["x", "scale"], ["scaled"]), node("Add", ["scaled", "offset"], ["y"])],
        [tensor("x", FLOAT, [2]), tensor("offset", FLOAT, [2])],
        [tensor("y", FLOAT, [2])],
        initializer=[
            helper.make_tensor("offset", FLOAT, [2], [10, 20]),
            helper.make_tensor("scale", FLOAT, [1], [2]),
        ],
    )


if __name__ == "__main__":
    for name, made in models():
        print(name, base64.b64encode(made.SerializeToString()).decode())
