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
import os
import sys
from pathlib import Path

os.environ["ORT_DISABLE_TELEMETRY"] = "1"

import numpy as np
import onnx
import onnxruntime as rt
from onnx import TensorProto as T, helper as h

# Microsoft ONNX Runtime v1.32.0, onnxruntime/test/testdata (MIT).
MUL = "CAMSBmNoZW50YTpwChUKAVgKAVcSAVkaBW11bF8xIgNNdWwSCG11bCB0ZXN0KiMIAwgCEAEiGAAAgD8AAABAAABAQAAAgEAAAKBAAADAQEIBV1oTCgFYEg4KDAgBEggKAggDCgIIAmITCgFZEg4KDAgBEggKAggDCgIIAkIECgAQBw=="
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
        model = graph([], [], [output], sparse_initializer=[data])
        result = session(model).run_with_ort_values(["values"], {})[0]
        np.testing.assert_array_equal(result.as_sparse_tensor().as_coo_view().indices(), [2, 3, 5])
        print(name, result.data_type())
    try:
        session(product(T.STRING))
    except Exception as error:
        assert "sparse_tensor(string)" in str(error)
        print("string", error)
    else:
        raise AssertionError("Unexpected string kernel")
    s = session(product())
    cpu = rt.OrtDevice.make("cpu", 0)
    for shape, count in [((2, 2), 1), ((2, 2), 0), ((0, 2), 0), ((2, 0), 0)]:
        for form in ["linear", "pairs", "csr"]:
            values = np.ones(count, np.float32)
            indices = np.zeros(count, np.int64)
            expected_error = None
            if form == "csr" and not count:
                expected_error = "Outer size must be M + 1"
            elif form == "linear" and count:
                expected_error = "Expecting COO 2-D indices shape"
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
                output = s.run_with_ort_values(["Y"], feed)[0].numpy()
            except Exception as error:
                if not expected_error or expected_error not in str(error):
                    raise
                print(error)
            else:
                assert not expected_error
                expected = np.zeros((shape[0], 1), dtype=np.float32)
                if count:
                    expected[0] = 1
                np.testing.assert_array_equal(output, expected, strict=True)
                print(output.ravel())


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


def binding_types(directory):
    # CPU cases of onnxruntime_test_python_iobinding.py, Microsoft, MIT, v1.32.0.
    # ml_dtypes produces the same bytes as torch.arange(8).to(dtype).
    import ml_dtypes as ml

    opset = max(v for (d, v) in h.OP_SET_ID_VERSION_MAP if d == "ai.onnx")
    cases = []
    for dtype in [np.float32, np.float64, np.int32, np.uint32, np.int64, np.uint64,
                  np.int16, np.uint16, np.int8, np.uint8, np.float16, np.bool_,
                  ml.bfloat16, ml.float8_e4m3fn, ml.float8_e5m2]:
        extended = dtype in (ml.bfloat16, ml.float8_e4m3fn, ml.float8_e5m2)
        x = np.arange(8).astype(dtype)
        if not extended:
            x = x.reshape(4, 2)
        code = h.np_dtype_to_tensor_dtype(x.dtype)
        shape = [None] if extended else [None, 2]
        model = h.make_model(
            h.make_graph([h.make_node("Identity", ["X"], ["Y"])], "lr",
                         [h.make_tensor_value_info("X", code, shape)],
                         [h.make_tensor_value_info("Y", code, shape)]),
            producer_name="dummy", producer_version="0", ir_version=10 if extended else 7,
            opset_imports=[h.make_opsetid("", opset)],
        ).SerializeToString()
        s = session(model)
        io = s.io_binding()
        y = np.zeros_like(x)
        io.bind_input("X", "cpu", 0, code, x.shape, x.ctypes.data)
        io.bind_output("Y", "cpu", 0, code, y.shape, y.ctypes.data)
        s.run_with_iobinding(io)
        assert y.tobytes() == x.tobytes()
        if not extended:
            value = rt.OrtValue.ortvalue_from_numpy(x)
            io = s.io_binding()
            io.bind_ortvalue_input("X", value)
            io.bind_output("Y")
            s.run_with_iobinding(io)
            np.testing.assert_array_equal(io.get_outputs()[0].numpy(), x)
            io.bind_input("X", "cpu", 0, dtype, x.shape, value.data_ptr())
            s.run_with_iobinding(io)
            np.testing.assert_array_equal(io.get_outputs()[0].numpy(), x)
        cases.append([code, list(x.shape), list(x.tobytes()), base64.b64encode(model).decode()])
    (directory / "bindings.json").write_text(json.dumps(cases))
    print(len(cases), "CPU element types")


def binding_product():
    s = session(base64.b64decode(MUL))
    x = np.arange(1, 7, dtype=np.float32).reshape(3, 2)
    io = s.io_binding()
    io.bind_cpu_input("X", x)
    io.bind_output("Y")
    s.run_with_iobinding(io)
    io.synchronize_outputs()
    np.testing.assert_array_equal(io.copy_outputs_to_cpu()[0], x * x)
    for dtype in (int(T.STRING), np.dtype("U1"), np.dtype("S1"), np.dtype(object)):
        try:
            io.bind_input("X", "cpu", 0, dtype, [1], x.ctypes.data)
        except RuntimeError as err:
            assert "Only binding non-string Tensors" in str(err)
        else:
            raise AssertionError("Raw string accepted")
    for mode in ("pointer", "value", "allocated"):
        io = s.io_binding()
        y = rt.OrtValue.ortvalue_from_shape_and_type(x.shape, x.dtype)
        if mode == "value":
            io.bind_ortvalue_output("Y", y)
        elif mode == "pointer":
            io.bind_output("Y", "cpu", 0, x.dtype, x.shape, y.data_ptr())
        else:
            io.bind_output("Y")
        for scale in (1, 2):
            a = rt.OrtValue.ortvalue_from_numpy(scale * x)
            if mode == "value":
                io.bind_ortvalue_input("X", a)
            else:
                io.bind_input("X", "cpu", 0, x.dtype, x.shape, a.data_ptr())
            io.synchronize_inputs()
            s.run_with_iobinding(io)
            io.synchronize_outputs()
            for _ in range(2):
                out, = io.get_outputs()
                assert out.device_name().lower() == "cpu"
                np.testing.assert_array_equal(out.numpy(), x * x * scale)
            if mode != "allocated":
                np.testing.assert_array_equal(y.numpy(), x * x * scale)
    print("CPU binding, replacement, repeated reads and string rejection passed")


if __name__ == "__main__":
    root = Path(sys.argv[1])
    root.mkdir(exist_ok=True)
    probe(root)
    upstream(root)
    matrices(root, int(sys.argv[2]) if len(sys.argv) > 2 else 5000)
    binding_types(root)
    binding_product()
