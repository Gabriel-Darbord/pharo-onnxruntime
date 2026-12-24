# Operator cases

ONNX comes with test cases for its operators: a small model, its inputs, and the
outputs that ONNX expects. This project uses the ones of ONNX 1.23.2, the version
that ONNX Runtime 1.32.0 is built with. They come from the Python package `onnx`
([source](https://github.com/onnx/onnx/tree/v1.23.2/onnx/backend/test/case/node),
licence Apache-2.0).

## What is compared

1. `scripts/operator_cases.py` writes the cases in a directory. It runs each one
   through the official Python binding of ONNX Runtime 1.32.0, and records the
   outputs or the error.
2. The test `ORTOperatorCasesTest` runs the same models from Pharo, on the same
   machine and with the same options. It runs each one twice, with `run:` and with
   `runAsync:`, and compares both with Python.

For every case, Pharo must give the same as Python: the same types, the same
shapes and the same bytes. For a sequence, this means the same number of tensors,
and the same tensor at each place. For a map, the same keys and the same value for
each one. An optional value that is absent is not the same as an empty one. Where
Python fails, Pharo must fail at the same step, with the same code and the same
message. The test also reads each tensor as Pharo values and writes these again:
this must give the same tensor.

One case has an empty sequence as an input, which the
[C API cannot make](limits.md#an-empty-sequence-as-an-input). There the test checks
that Pharo signals the error for it, and then runs the case with an empty sequence
that a model makes. The list names this case apart from the ones that pass.

The script also compares the outputs of Python with the ones that ONNX expects,
with the tolerances of ONNX.

## Sparse values and reusable buffers

The operator corpus does not test the storage formats at the model boundary.
CI also runs the [sparse cases](sparse.md) and the [CPU binding cases](binding.md).
Their inputs and results come from a separate Python program. They are reported
separately so the operator counts remain comparable.

## What happened

[The list](operator-cases-list.md) says how many cases there are of each kind, and
names each case that did not give what ONNX expects, and each case with a sequence or
an optional value. The test writes it. The one in this repository was made on macOS arm64. For Linux, see the
summary of each run of the continuous integration.

Some cases run, and the runtime gives something else than ONNX expects, from
Python as well as from Pharo:

- `cast` and `castlike` from a floating-point type to an integer type of 2 or 4
  bits: the operator is given values that this type cannot hold, and ONNX Runtime
  makes another choice than ONNX.
- `dft` and `stft`: some results are zero in theory. Both give a very small number,
  not the same one.
- `training_dropout`: the operator takes random numbers.
- `attention` with 16-bit floats: a few results are rounded in another way. Two
  other cases of `attention` differ in where the infinities of a mask are.
- `resize` with `align_corners` and a scale, and `maxunpool` with an output shape:
  ONNX Runtime computes something else.

The runtime refuses to open other cases. Most often its CPU part does not have the
operator for that type or that version of the operator set. These cases say nothing
about a run, in the background or not. The list names them apart from the few whose
model opens and whose run fails.

## Run them

You need [uv](https://docs.astral.sh/uv/), which gets the right versions of Python
and of the packages:

```sh
uv run --locked --script scripts/operator_cases.py /path/to/cases
```

Then, in the image:

```smalltalk
report := ORTOperatorReport on: '/path/to/cases' asFileReference.
report different.   "the cases for which Pharo and Python do not agree"
report markdown.    "the list"
```

The test does the same when the environment variable `ONNXRUNTIME_CASES` names the
directory. It writes the list in the file that `ONNXRUNTIME_REPORT` names.
