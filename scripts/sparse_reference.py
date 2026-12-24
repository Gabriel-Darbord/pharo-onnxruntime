# /// script
# requires-python = ">=3.12"
# dependencies = [
#   "onnx==1.23.2",
#   "onnxruntime==1.32.0",
#   "numpy==2.5.5",
#   "ml-dtypes==0.7.0",
# ]
# ///
"""Generate CPU probes and references independently of the Pharo binding."""
import base64
import sys
from pathlib import Path

import numpy as np
import onnx
import onnxruntime as rt
from onnx import TensorProto as T, helper as h

# Microsoft ONNX Runtime v1.32.0, onnxruntime/test/testdata (MIT).
CONSTANT = "CAcSCGRtaXRyaXNtOpQBCmQSBnZhbHVlcxoIQ29uc3RhbnQiCENvbnN0YW50KkQKBXZhbHVloAELsgE3ChwIAxABIgx4zOE/aOHMPpOOej9CCENvbnN0YW50EhMIAxAHOgMCAwVCCGluZGljaWVzGAMYAzoAEhJDb25zdGFudE5vZGVPdXRwdXRiGAoGdmFsdWVzEg5CDAgBEggKAggDCgIIA0IECgAQDA=="
MATMUL = "CAcSCGRtaXRyaXNtOqABCkYKCHNwYXJzZV9BCgdkZW5zZV9CEgdkZW5zZV9ZGgRTcE1NIhNTcGFyc2VUb0RlbnNlTWF0TXVsOg1jb20ubWljcm9zb2Z0EgRTcE1NWhoKCHNwYXJzZV9BEg5CDAgBEggKAggJCgIICVoZCgdkZW5zZV9CEg4KDAgBEggKAggJCgIICWIZCgdkZW5zZV9ZEg4KDAgBEggKAggJCgIICUIRCg1jb20ubWljcm9zb2Z0EAE="


def session(model):
    options = rt.SessionOptions()
    options.intra_op_num_threads = options.inter_op_num_threads = 1
    options.log_severity_level = 4
    return rt.InferenceSession(model, options, providers=["CPUExecutionProvider"])


def graph(nodes, inputs, outputs, **kwargs):
    return h.make_model(
        h.make_graph(nodes, "probe", inputs, outputs, **kwargs),
        ir_version=10,
        opset_imports=[h.make_opsetid("", 18), h.make_opsetid("com.microsoft", 1)],
    ).SerializeToString()


def sparse(name, dtype=T.FLOAT):
    return h.make_value_info(name, h.make_sparse_tensor_type_proto(dtype, [None, None]))


def product(dtype=T.FLOAT):
    return graph(
        [h.make_node("SparseToDenseMatMul", ["A", "B"], ["Y"], domain="com.microsoft")],
        [sparse("A", dtype), h.make_tensor_value_info("B", dtype, [None, None])],
        [h.make_tensor_value_info("Y", dtype, [None, None])],
    )


def probe(directory):
    (directory / "product.onnx").write_bytes(product())
    for dtype in [T.FLOAT, T.STRING]:
        (directory / f"echo{dtype}.onnx").write_bytes(graph([], [sparse("A", dtype)], [sparse("A", dtype)]))
    constant = base64.b64decode(CONSTANT)
    (directory / "constant.onnx").write_bytes(constant)
    data = onnx.load_from_string(constant).graph.node[0].attribute[0].sparse_tensor
    data.values.name = "values"
    dense = h.make_tensor_value_info("values", T.FLOAT, [3, 3])
    for name, output in [("initializer", dense), ("declared-sparse", sparse("values"))]:
        try:
            model = graph([], [], [output], sparse_initializer=[data])
            result = session(model).run_with_ort_values(["values"], {})[0]
            print(name, result.data_type(), result.shape() if result.is_tensor() else "sparse")
        except Exception as error:
            print(name, error)
    try:
        session(product(T.STRING))
    except Exception as error:
        print("string", error)
    s = session(product())
    cpu = rt.OrtDevice.make("cpu", 0)
    for shape, count in [((2, 2), 1), ((2, 2), 0), ((0, 2), 0), ((2, 0), 0)]:
        for form in ["linear", "pairs", "csr"]:
            values = np.ones(count, np.float32)
            indices = np.zeros(count, np.int64)
            try:
                if form == "csr":
                    outer = np.array([0, 1, 1] if count else [], np.int64)
                    a = rt.SparseTensor.sparse_csr_from_numpy(shape, values, indices, outer, cpu)
                    view = a.as_csrc_view().inner()
                else:
                    if form == "pairs":
                        indices = np.zeros((count, 2), np.int64)
                    a = rt.SparseTensor.sparse_coo_from_numpy(shape, values, indices, cpu)
                    view = a.as_coo_view().indices()
                print(shape, form, a.values().shape, view.shape, end=" ")
                feed = {"A": rt.OrtValue.ort_value_from_sparse_tensor(a),
                        "B": rt.OrtValue.ortvalue_from_numpy(np.ones((shape[1], 1), np.float32))}
                print(s.run_with_ort_values(["Y"], feed)[0].numpy().ravel())
            except Exception as error:
                print(shape, form, error)


if __name__ == "__main__":
    root = Path(sys.argv[1])
    root.mkdir(exist_ok=True)
    probe(root)
