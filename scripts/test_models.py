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

import onnx
from onnx import TensorProto, helper

FLOAT = TensorProto.FLOAT
INT64 = TensorProto.INT64
DOUBLE = TensorProto.DOUBLE
STRING = TensorProto.STRING
OPSETS = [helper.make_opsetid("", 18), helper.make_opsetid("ai.onnx.ml", 3)]
MICROSOFT = helper.make_opsetid("com.microsoft", 1)

# The model mul_1.onnx of the tests of ONNX Runtime 1.32.0, unchanged. MIT licence.
# https://github.com/microsoft/onnxruntime/blob/v1.32.0/onnxruntime/test/testdata/mul_1.onnx
MUL_1 = (
    "CAMSBmNoZW50YTpwChUKAVgKAVcSAVkaBW11bF8xIgNNdWwSCG11bCB0ZXN0KiMIAwgCEAEiGAAAgD8AAABAAABAQA"
    "AAgEAAAKBAAADAQEIBV1oTCgFYEg4KDAgBEggKAggDCgIIAmITCgFZEg4KDAgBEggKAggDCgIIAkIECgAQBw=="
)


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
    used = {node.domain for node in nodes}
    opsets = OPSETS + [each for each in [MICROSOFT] if each.domain in used]
    return helper.make_model(graph, opset_imports=opsets, ir_version=10, **options)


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

    # A graph output can be an input, with no operator to write a buffer.
    x = tensor("X", FLOAT, ["rows", 2])
    yield "direct", model("direct", [], [x], [x])
    yield "mixed", model(
        "mixed", [node("Add", ["X", "X"], ["Y"])], [x], [x, tensor("Y", FLOAT, ["rows", 2])]
    )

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

    yield "sequences", model(
        "sequences",
        [node("Identity", ["tensors"], ["same"]), node("SequenceLength", ["tensors"], ["length"])],
        [value("tensors", helper.make_sequence_type_proto(float_type))],
        [value("same", helper.make_sequence_type_proto(float_type)), tensor("length", INT64, [])],
    )

    # The number of rows has a name, and may differ from one tensor to the next.
    pairs = helper.make_sequence_type_proto(helper.make_tensor_type_proto(FLOAT, ["rows", 2]))
    yield "sequenceOfPairs", model(
        "sequence_of_pairs",
        [node("Identity", ["pairs"], ["same"])],
        [value("pairs", pairs)],
        [value("same", pairs)],
    )

    # Only the number of dimensions is known: two for a table, none for a number.
    tables = helper.make_sequence_type_proto(helper.make_tensor_type_proto(FLOAT, ["rows", "columns"]))
    numbers = helper.make_sequence_type_proto(helper.make_tensor_type_proto(FLOAT, []))
    yield "sequencesOfTablesAndNumbers", model(
        "sequences_of_tables_and_numbers",
        [node("Identity", ["tables"], ["sameTables"]), node("Identity", ["numbers"], ["sameNumbers"])],
        [value("tables", tables), value("numbers", numbers)],
        [value("sameTables", tables), value("sameNumbers", numbers)],
    )

    texts = helper.make_sequence_type_proto(helper.make_tensor_type_proto(STRING, None))
    yield "sequenceOfStrings", model(
        "sequence_of_strings",
        [node("Identity", ["texts"], ["same"])],
        [value("texts", texts)],
        [value("same", texts)],
    )

    # A sequence without a tensor, and one whose only tensor has no element.
    yield "emptySequences", model(
        "empty_sequences",
        [
            node("SequenceEmpty", [], ["nothing"], dtype=FLOAT),
            node("Constant", [], ["empty"], value=helper.make_tensor("empty", FLOAT, [0, 3], [])),
            node("SequenceConstruct", ["empty"], ["emptyTensor"]),
        ],
        [],
        [
            value("nothing", helper.make_sequence_type_proto(float_type)),
            value("emptyTensor", helper.make_sequence_type_proto(float_type)),
        ],
    )

    pair = helper.make_optional_type_proto(helper.make_tensor_type_proto(FLOAT, [2]))
    several = helper.make_optional_type_proto(helper.make_sequence_type_proto(float_type))
    yield "optionals", model(
        "optionals",
        [
            node("Identity", ["pair"], ["samePair"]),
            node("Identity", ["several"], ["sameSeveral"]),
            node("OptionalHasElement", ["pair"], ["hasPair"]),
            node("OptionalHasElement", ["several"], ["hasSeveral"]),
        ],
        [value("pair", pair), value("several", several)],
        [
            value("samePair", pair),
            value("sameSeveral", several),
            tensor("hasPair", TensorProto.BOOL, []),
            tensor("hasSeveral", TensorProto.BOOL, []),
        ],
    )

    # Every map that a model can take. The operator answers the values in the
    # order of its keys, and a zero for a key that the map does not have.
    names = {FLOAT: "Float", DOUBLE: "Double", INT64: "Int64", STRING: "String"}
    maps = [(STRING, INT64), (STRING, FLOAT), (STRING, DOUBLE), (INT64, STRING), (INT64, FLOAT), (INT64, DOUBLE)]
    vocabularies = {
        STRING: {"string_vocabulary": ["b", "\u00e9t\u00e9", "none"]},
        INT64: {"int64_vocabulary": [2**53 + 1, -4, 0]},
    }
    called = {pair: names[pair[0]].lower() + "To" + names[pair[1]] for pair in maps}
    yield "dictionaries", model(
        "dictionaries",
        [
            node("DictVectorizer", [called[pair]], [called[pair] + "Row"], domain="ai.onnx.ml", **vocabularies[pair[0]])
            for pair in maps
        ],
        [
            value(called[pair], helper.make_map_type_proto(pair[0], helper.make_tensor_type_proto(pair[1], [])))
            for pair in maps
        ],
        [tensor(called[pair] + "Row", pair[1], [1, None]) for pair in maps],
    )

    # The end of a classifier: the scores of each row, by class. Neither 2**53 + 1
    # nor the numbers around it have a double of their own.
    def by(key):
        return helper.make_sequence_type_proto(
            helper.make_map_type_proto(key, helper.make_tensor_type_proto(FLOAT, []))
        )

    yield "scoresByClass", model(
        "scores_by_class",
        [
            node("Identity", ["scores"], ["same"]),
            node("ZipMap", ["scores"], ["byNumber"], domain="ai.onnx.ml", classlabels_int64s=[2**53 + 1, -4]),
            node("ZipMap", ["scores"], ["byName"], domain="ai.onnx.ml", classlabels_strings=["\u00e9t\u00e9", "\u51ac"]),
        ],
        [tensor("scores", FLOAT, ["rows", 2])],
        [tensor("same", FLOAT, ["rows", 2]), value("byNumber", by(INT64)), value("byName", by(STRING))],
    )

    # Strings that are not in UTF-8, which nothing refuses before the run.
    yield "brokenStrings", model(
        "broken_strings",
        [
            node("Constant", [], ["names"], value=helper.make_tensor("names", STRING, [2], [b"ok", b"\xff"])),
            node("SequenceConstruct", ["names"], ["several"]),
            node("ZipMap", ["scores"], ["byName"], domain="ai.onnx.ml", classlabels_strings=[b"ok", b"\xc3"]),
        ],
        [tensor("scores", FLOAT, ["rows", 2])],
        [tensor("names", STRING, [2]), value("several", texts), value("byName", by(STRING))],
    )

    # The character that can mark the byte order of a file is an ordinary one in a
    # name, in a label and in an element. Two labels differ only by it.
    yield "markedStrings", model(
        "marked_strings",
        [
            node("Identity", ["\ufefftexts"], ["same\ufeff"]),
            node(
                "ZipMap",
                ["scores"],
                ["byName"],
                domain="ai.onnx.ml",
                classlabels_strings=["\ufeffsetosa", "setosa", "setosa\ufeff"],
            ),
        ],
        [tensor("\ufefftexts", STRING, ["\ufeffcount"]), tensor("scores", FLOAT, ["rows", 3])],
        [tensor("same\ufeff", STRING, ["\ufeffcount"]), value("byName", by(STRING))],
    )

    # A type that the binding does not support.
    yield "sparseInput", model(
        "sparse_input",
        [node("SparseToDenseMatMul", ["sparse", "dense"], ["product"], domain="com.microsoft")],
        [
            value("sparse", helper.make_sparse_tensor_type_proto(FLOAT, [2, 2])),
            tensor("dense", FLOAT, [2, 2]),
        ],
        [tensor("product", FLOAT, [2, 2])],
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

    # A run as long as the caller asks: "steps" products of matrices, one after
    # the other. ONNX Runtime can stop between two nodes, so between two steps.
    # The hyperbolic tangent keeps the numbers small.
    counter = tensor("step", INT64, [])
    condition = tensor("goes_on", TensorProto.BOOL, [])
    body = helper.make_graph(
        [
            node("MatMul", ["before", "x"], ["product"]),
            node("Tanh", ["product"], ["after"]),
            node("Identity", ["goes_on"], ["still_goes_on"]),
        ],
        "body",
        [counter, condition, tensor("before", FLOAT, ["n", "n"])],
        [tensor("still_goes_on", TensorProto.BOOL, []), tensor("after", FLOAT, ["n", "n"])],
    )
    yield "repeatedProduct", model(
        "repeated_product",
        [node("Loop", ["steps", "", "x"], ["y"], body=body)],
        [tensor("steps", INT64, []), tensor("x", FLOAT, ["n", "n"])],
        [tensor("y", FLOAT, ["n", "n"])],
    )

    # One node that takes long: nothing can stop inside it. It multiplies a
    # square matrix of ones by itself, so the answer is the size of a side.
    yield "singleProduct", model(
        "single_product",
        [
            node("ConstantOfShape", ["shape"], ["ones"], value=helper.make_tensor("one", FLOAT, [1], [1])),
            node("MatMul", ["ones", "ones"], ["product"]),
            node("ReduceMax", ["product"], ["largest"], keepdims=0),
        ],
        [tensor("shape", INT64, [2])],
        [tensor("largest", FLOAT, [])],
    )

    # Takes long to open: ONNX Runtime computes what depends on no input while it
    # opens a model, here a chain of products of large matrices. It looks at a
    # cancel after all of them. Each number stays 1/2000, so "y" is "x" plus that.
    share = helper.make_tensor("share", FLOAT, [1], [1 / 2000])
    yield "slowToOpen", model(
        "slow_to_open",
        [
            node("ConstantOfShape", ["shape"], ["0"], value=share),
            *(node("MatMul", [str(index), "0"], [str(index + 1)]) for index in range(4)),
            node("ReduceMax", ["4"], ["largest"], keepdims=0),
            node("Add", ["x", "largest"], ["y"]),
        ],
        [tensor("x", FLOAT, [])],
        [tensor("y", FLOAT, [])],
        initializer=[helper.make_tensor("shape", INT64, [2], [2000, 2000])],
    )

    # Squares its input "X" of the shape 3 x 2 into "Y".
    yield "squares", onnx.load_from_string(base64.b64decode(MUL_1))


if __name__ == "__main__":
    for name, made in models():
        print(name, base64.b64encode(made.SerializeToString()).decode())
