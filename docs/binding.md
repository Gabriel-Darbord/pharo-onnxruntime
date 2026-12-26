# Reusable CPU buffers

A binding keeps one session and its named inputs and outputs ready for
another prediction. This example keeps the sparse features, changes the
weights and writes both scores to the same output buffer.

```smalltalk
| rows |
rows := ORTSparseData csr: #(2 3) type: #float
    values: #(2 1 4) columns: #(0 2 1) offsets: #(0 2 3).
ORTSession onBytes: ORTFeatureScores model do: [ :session |
    rows asNative closeAfter: [ :features |
        ORTTensor from: #(#(3) #(-1) #(2)) type: #float do: [ :weights |
            ORTTensor from: #(#(0) #(0)) type: #float do: [ :scores |
                session binding closeAfter: [ :io |
                    | first |
                    io bindInput: 'A' to: features;
                       bindInput: 'B' to: weights;
                       bindOutput: 'Y' to: scores.
                    first := io evaluate at: 'Y'.
                    weights refill: #(1 2 3).
                    { first. io evaluateAsync wait at: 'Y' } ] ] ] ] ].
    "#(#(#(8.0) #(-4.0)) #(#(5.0) #(8.0)))"
```

The answers are independent Pharo copies. Read `scores values` for the
latest successful write. In an application, wait for a background run in
a process separate from the user interface.

## Choosing the outputs

- `bindOutput: 'Y'` lets the CPU runtime allocate the result on each run.
  Use this for changing shapes and sparse outputs.
- `bindOutput: 'Y' to: scores` reuses a tensor that you made. The type and
  shape must match. Some dimensions can only be checked during a run.
  A graph can return an input directly under the same name. The CPU
  runtime can then leave a supplied output buffer untouched. For that
  output the binding fetches the actual result, checks its type and shape
  and copies its bytes into your tensor.
  You can mix both ways in one binding. Ask for at least one output.
- A name can be bound once. Use `rebindInput:to:` or `rebindOutput:to:` to
  replace it. Pass `nil` as the new output to return to runtime allocation.
  `clearInputs` and `clearOutputs` forget the names on one side.
- The binding checks names and types before calling `RunWithBinding`.
  All native values must come from the runtime that opened the session.
  Give `nil` for an absent optional input. An absent value for a required
  input raises `ORTInvalidValueError` with the input name. An empty
  sequence or a sparse tensor with no stored elements is present.

## Lifetime and writes

Keep the session, binding and native tensors open while you need more runs.
You own each of them. A binding keeps references to its values. Replacing
or clearing a value releases the binding's reference. Closing a binding
does not close the values. Closing a session prevents new submissions,
including after reopening the file. Make a new binding then.

`refill:` takes a flat array in row order. It copies into the allocation of
a dense tensor made from a Pharo array or bytes. String storage, run results
and shared values are read-only. A successful `run:` or `runAsync:` makes
its input tensors read-only. Creating a sequence also makes its members
read-only. A native result or sequence can still refer to their memory.
Failed construction, queue refusal, failure and cancellation do not
make an input read-only. Wait for the run to end before refilling it.

A binding takes one run at a time. Submission reserves the inputs for
reading and the fixed outputs for writing, including time in the queue.
Other readers can share an input. An output cannot be another output or
an input of that run. You cannot read or refill an output during the write,
refill a live input or change a busy binding. The binding releases its
reservations when the run ends. You can close the objects earlier. Their
native memory stays until the last use, including output conversion.

A failed or cancelled write invalidates every reserved target. If one
target is closed, the other available targets are invalidated in either
binding order. Reading an invalid target signals
`ORTInvalidValueError` until a successful write or refill. A previously
returned dictionary stays valid. A timeout only ends the wait.
[Cancellation](background-runs.md) also covers a queued run, a caller
that exits and saving the image. Native handles expire on restart.

## CPU comparisons

The [reference program](../scripts/sparse_reference.py) adapts the ten
methods of the [ONNX Runtime 1.32.0 binding suite](https://github.com/microsoft/onnxruntime/blob/v1.32.0/onnxruntime/test/python/onnxruntime_test_python_iobinding.py)
(Microsoft, [MIT](../scripts/ONNXRuntime-LICENSE)). It uses only the CPU provider.
`ORTBindingTest` uses the same model bytes and data.

| Method | CPU check and exclusions |
| --- | --- |
| `test_bind_input_to_cpu_arr` | Bind the 3 by 2 float array, allocate and read the product. |
| `test_bind_input_types` | Run the CPU branch with OrtValues and typed addresses for twelve types. Omit CUDA and DML. |
| `test_bind_onnx_types_supported_by_numpy` | Bind both addresses with ONNX type codes. Compare the bytes for all twelve types. |
| `test_bind_onnx_types_not_supported_by_numpy` | Use ml_dtypes for the same eight values in bfloat16, float8e4m3fn and float8e5m2. |
| `test_bind_input_rejects_string_tensor` | Python rejects the ONNX string code and Unicode, byte string and object dtypes. Pharo exposes no raw pointer constructor. |
| `test_bind_input_only` | CPU input address and allocated output. Omit the device transfer. |
| `test_bind_input_and_preallocated_output` | CPU addresses and direct read of the written buffer. Omit GPU copies. |
| `test_bind_input_and_non_preallocated_output` | CPU allocation, two reads and replacement input. Omit device placement. |
| `test_bind_input_and_bind_output_with_ortvalues` | Reuse the CPU output with two different inputs. Omit device streams. |
| `test_cuda_rms_norm_fp16_offset_buffers` | Excluded. It specifically checks CUDA alignment and disables CPU fallback. |

The CPU variants check exact shapes, types and bytes. For the arithmetic
cases, both absolute and relative tolerance are zero. The products and
sums are small integers that float32 represents exactly.

## Measuring reuse

Run `ORTBindingTest new measure: 10000` after loading the tests. The first
row is ordinary evaluation, the second is bound evaluation. Each row gives
median microseconds, maximum sampled resident bytes and counts by C API
function. CI runs the longer sample on Pharo 14.

The model is the upstream `mul_1.onnx`. The first element changes on
every call and must equal the iteration number in the output. The test
also checks every answer against ordinary execution and compares both
native data addresses before and after the loop. The ledger checks the
allocations and releases visible at the API boundary. It cannot count the
allocator's internal work. Samples include the VM and saved reference
answers. Memory is sampled before each loop and every hundred predictions.
The timings include the ledger and conversion to Pharo. They depend on
the model and the computer.
