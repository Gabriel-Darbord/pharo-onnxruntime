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
import json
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



def upstream(directory):
    # Reproduce all three cases of onnxruntime_test_python_sparse_matmul.py
    # (Microsoft, MIT, v1.32.0). The fixture uses exactly representable sums.
    s = session(base64.b64decode(CONSTANT))
    from onnxruntime.capi.onnxruntime_pybind11_state import OrtValueVector, RunOptions
    assert isinstance(s._sess.run_with_ort_values({}, ["values"], RunOptions()), OrtValueVector)
    result, = s.run_with_ort_values(["values"], {})
    output = result.as_sparse_tensor()
    assert output.dense_shape() == [3, 3]
    assert output.values().dtype == np.float32
    np.testing.assert_array_equal(output.values(), np.array(
        [1.764052391052246, 0.40015721321105957, 0.978738009929657], np.float32))
    np.testing.assert_array_equal(output.as_coo_view().indices(), [2, 3, 5])
    model = base64.b64decode(MATMUL)
    (directory / "upstream.onnx").write_bytes(model)
    a = np.zeros((9, 9), np.float32)
    a[:3, [0, 1, 2, 6, 7, 8]] = np.arange(18).reshape(3, 6)
    a[3:6, 3:] = np.arange(18, 36).reshape(3, 6)
    a[6:, :6] = np.arange(36, 54).reshape(3, 6)
    b = a.copy()
    pairs = np.ascontiguousarray(np.argwhere(a), np.int64)
    values = a[a != 0].copy()
    sparse_a = rt.SparseTensor.sparse_coo_from_numpy([9, 9], values, pairs, rt.OrtDevice.make("cpu", 0))
    y, = session(model).run_with_ort_values(["dense_Y"], {
        "sparse_A": rt.OrtValue.ort_value_from_sparse_tensor(sparse_a),
        "dense_B": rt.OrtValue.ortvalue_from_numpy(b),
    })
    assert y.shape() == [9, 9] and y.data_type() == "tensor(float)"
    expected = a @ b
    np.testing.assert_allclose(y.numpy(), expected, rtol=0, atol=0)
    (directory / "upstream.json").write_text(json.dumps(
        [values.tolist(), pairs.ravel().tolist(), b.tolist(), expected.tolist()]))
    print("3 upstream sparse cases passed")


def matrices(directory, count):
    rng = np.random.default_rng(20261224)
    with (directory / "matrices.jsonl").open("w") as stream:
        for _ in range(count):
            m, n = map(int, rng.integers(1, 10, 2))
            pairs = np.argwhere(rng.random((m, n)) < rng.random())
            values = rng.integers(-8, 9, len(pairs)).astype(np.float32)
            offsets = [0, *np.bincount(pairs[:, 0], minlength=m).cumsum().tolist()] if len(pairs) else []
            a = np.zeros((m, n), np.float32)
            a[tuple(pairs.T)] = values
            b = rng.integers(-8, 9, (n, 2)).astype(np.float32)
            print(json.dumps([[m, n], values.tolist(), pairs.ravel().tolist(),
                              (pairs[:, 0] * n + pairs[:, 1]).tolist(),
                              pairs[:, 1].tolist(), offsets, pairs.T.ravel().tolist(),
                              b.tolist(), (a @ b).tolist()]), file=stream)
    print(count, "seeded products")


if __name__ == "__main__":
    root = Path(sys.argv[1])
    root.mkdir(exist_ok=True)
    probe(root)
    upstream(root)
    matrices(root, int(sys.argv[2]) if len(sys.argv) > 2 else 5000)
