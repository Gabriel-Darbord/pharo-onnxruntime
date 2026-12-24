# Sparse matrices

Score two rows of three features. The first row contains two occurrences
of feature 0 and one of feature 2. The second row contains four occurrences
of feature 1. The weights are 3, −1 and 2.

```smalltalk
| rows |
rows := ORTSparseData csr: #(2 3) type: #float
    values: #(2 1 4) columns: #(0 2 1) offsets: #(0 2 3).
ORTSession onBytes: ORTFeatureScores model do: [ :session |
    (session evaluate: { 'A' -> rows. 'B' -> #(#(3) #(-1) #(2)) }) at: 'Y' ].
    "#(#(8.0) #(-4.0))"
```

`ORTFeatureScores scores` runs this example. Compare it with
`ORTFeatureScores denseScores`, which computes the dot products directly.

## Storage

All indices start at zero. Give flat arrays. Order the coordinates by row,
then column. The constructors reject duplicate coordinates, invalid lengths,
out-of-range indices and decreasing offsets. They preserve explicit zeros.
An error such as `indices[3]` identifies the third member of the Pharo array.

These constructors describe the same rows as the example.

```smalltalk
ORTSparseData coo: #(2 3) type: #float values: #(2 1 4) linear: #(0 2 4).
ORTSparseData coo: #(2 3) type: #float values: #(2 1 4) pairs: #(0 0 0 2 1 1).
ORTSparseData blocks: #(2 3) type: #float values: #(2 1 4)
    blockShape: #(1 1) indices: #(0 0 1 0 2 1).
```

- COO takes a linear offset in row order, or a row and column pair per
  value. Both use signed 64-bit integers.
- CSR takes column numbers and row offsets, both signed 64-bit. Each row
  starts at its offset and stops before the next. The first offset is zero.
  The last is the number of stored values. For no values give two empty arrays.
- Block sparse takes signed 32-bit block coordinates. Give all block rows,
  then all block columns. Equal rectangles must divide the matrix dimensions.
  The native values shape is [height,width,count] and the index shape is
  [2,count]. Supply the flat values in that storage order, with the last
  dimension varying fastest. For no blocks give empty arrays including
  `blockShape: #()`. Both native shapes are then [0].

`shape` is the logical matrix shape. `type`, `format`, `values`, `indices`,
`offsets` and `blockShape` describe the stored entries. A matrix with no
stored entries is present. Only an absent optional value is `nil`.

Use `ORTSparseData` with `evaluate:` and `evaluateAsync:`. For `run:`,
`runAsync:` and [binding](binding.md), send `asNative` and close the resulting
`ORTSparseTensor` after use. Its `asPharoValue` copies just the stored data.
On a session input or output, ask `isSparseTensor` to distinguish a sparse
matrix from a dense tensor. Unsupported kernel combinations signal the
runtime error. There is no conversion to dense storage.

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

## Comparing results

The [Python program](../scripts/sparse_reference.py) also reproduces the
[three upstream tests](https://github.com/microsoft/onnxruntime/blob/v1.32.0/onnxruntime/test/python/onnxruntime_test_python_sparse_matmul.py).
It reads the native result vector and its one sparse value, and multiplies
the upstream 9 by 9 matrices. `ORTSparseTest` checks the same values and
indices and the complete product. Set `ONNXRUNTIME_REFERENCES` to the
directory the script wrote before starting the image.

A fixed seed produces small matrices with signed integer values, including
explicit zeros. The tests read the stored entries back through the C API
and compare supported products with NumPy. They use exact equality
(absolute and relative tolerance zero). The sums fit exactly in float32.
A separate round trip stores one value in a matrix whose dense float32
representation would take four terabytes. The check allows four GiB for
the whole process.
