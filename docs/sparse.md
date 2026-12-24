# Sparse matrices

## What the CPU runtime accepts

These are results of the [native probe](../scripts/sparse_probe.cc) and
[Python probe](../scripts/sparse_reference.py) with ONNX Runtime 1.32.0.
The native probe uses the inline C++ wrappers for the C API. It fills an
allocator-owned value, reads it, and runs a graph which returns its input
unchanged. It then binds the inputs of
`com.microsoft.SparseToDenseMatMul` and tests both ways to get its dense
output. Python also runs the multiplication without binding.

| Float input | Fill and read | Return directly or bind to CPU | Product, allocated or preallocated |
| --- | --- | --- | --- |
| COO linear, one entry | yes | yes | FAIL, Expecting COO 2-D indices shape |
| COO pairs, one entry | yes | yes | yes |
| Either COO form, no entries | yes | yes, indices have shape [0,2] | yes, all zero |
| CSR, one entry | yes | yes | yes |
| CSR, no entries | yes, both index arrays empty | yes | FAIL, Outer size must be M + 1 |
| Block sparse, one block or empty | yes | yes | INVALID_ARGUMENT, Currently support only COO and CSR(x64) formats |
| String in any of these layouts | yes | yes | INVALID_GRAPH, sparse_tensor(string) is invalid |

The empty trials use shapes [2,2], [0,2] and [2,0]. A product with zero
rows has zero rows. The C API requires both CSR index arrays to be empty
together. An array of row offsets filled with zeros cannot fix the kernel
error. The Python API has no block sparse constructor.

A sparse initializer belongs to the graph. It needs no sparse input from
the caller. The Python probe makes a graph that returns such an initializer
directly. The runtime returns sparse COO even with a dense output declaration.
The upstream file named `sparse_initializer_as_output.onnx` instead uses a
Constant node with a sparse attribute and a sparse output declaration.
Binding that output to the CPU returns COO. Binding an unfilled sparse
OrtValue also fills it once. This does not establish that its storage can
be reused.

To repeat, use the headers and library from the same official release.
From the checkout on Linux or macOS, with ORT set to its unpacked directory:

```sh
dir=$(mktemp -d)
uv run --locked --script scripts/sparse_reference.py "$dir"
c++ -std=c++17 -I"$ORT/include" scripts/sparse_probe.cc -L"$ORT/lib" \
    -lonnxruntime -Wl,-rpath,"$ORT/lib" -o "$dir/probe"
(cd "$dir" && ./probe)
```

Kinds 0 through 3 are linear COO, pair COO, CSR and block sparse.
Trial 0 stores one entry. Trials 1 through 3 use the empty shapes above.
The upstream [models and tests](https://github.com/microsoft/onnxruntime/tree/v1.32.0/onnxruntime/test)
are from Microsoft ONNX Runtime 1.32.0 under the [MIT licence](../scripts/ONNXRuntime-LICENSE).
