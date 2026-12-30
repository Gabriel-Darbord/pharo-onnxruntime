# Limits

## `evaluate:` and `run:` stop the image

They call ONNX Runtime in the thread of the VM. Until the run ends, no other process
of the image works and the windows do not answer. ONNX Runtime itself can use several
threads for the run. Nothing in Pharo can stop such a run.

[Runs in the background](background-runs.md) do not have this limit. They have
others:

- One run works at a time. The others wait in a queue, and a full queue refuses the
  next one.
- A cancel, a save of the image and its end wait until ONNX Runtime has finished the
  operator that it computes. When a model spends a long time in one operator, this
  takes as long.
- A wait that ends because its time is over does not stop the run.

## Opening a model

ONNX Runtime opens a model [in the background](background-openings.md), one at a time.
These limits stay:

- `onFile:` stops the process that sends it. When this is the process of the user
  interface, the windows do not answer until the model is open. Use `onFileAsync:`
  there.
- A cancel, a save of the image and its end wait until ONNX Runtime has finished the
  step that it does. One optimization of the model can be a long step.
- The first use of the library loads it in the thread of the image.

## What is not covered

- **Other devices than the CPU.** ONNX Runtime has execution providers for GPUs
  and other processors. None can be chosen here.
- **Training.**
- **Custom operators** and libraries of operators.
- **Tokenizers** and other steps before or after the model. A model for text often
  takes numbers that a tokenizer makes from the text: you must give the numbers.
- **Sparse storage outside the [matrix formats](sparse.md).** Packed elements
  smaller than one byte are excluded. The runtime cannot multiply every format.
- **Preallocated sparse or string outputs.** Ask the [binding](binding.md) to
  allocate the output on the CPU.
- **Opaque values.** `inputs` and `outputs` name their type.
  Running a model that needs one, or asking for an output that is one, signals an
  `ORTUnsupportedTypeError`.
- **Sequences and maps that ONNX Runtime does not have.** A sequence holds tensors
  or maps, not other sequences. The keys of a map are strings or `int64` numbers.
  Its values are strings, or `int64`, `float` or `double` numbers. In a sequence of
  maps, the values are `float` numbers.
- **Reading or changing the graph** of a model.
- **Memory shared with Pharo.** The elements of a tensor are copied in and out.

## An empty sequence as an input

The function `CreateValue` of the C API makes a sequence from its values, and
refuses to make one without a value. `scripts/empty_sequence.c` shows it without
Pharo. The Python binding does not use this function, so it does not have this
limit.

`evaluate:` signals an `ORTEmptySequenceError` then. It never gives something else
in the place of the empty sequence. A model can make an empty sequence of tensors,
and the binding holds one that does only that:

```smalltalk
ORTSequence emptyOf: #float do: [ :sequence |
	session run: { 'tensors' -> sequence } ].
```

The limit is only there: reading an empty sequence works, and so does an empty map
or a tensor without an element. For an empty sequence of maps, give one that a model
answered.

## Systems

| System | What was run | Where |
| --- | --- | --- |
| Linux x64 | everything | in the continuous integration, on Pharo 13, 14 and 15 |
| Windows x64 | everything, and that another `onnxruntime.dll` is not taken | in the continuous integration and on a computer with Windows 11, on Pharo 13, 14 and 15 |
| macOS arm64 | the tests, the operator cases and the runs in the background | by hand, before the openings in the background existed |
| Linux arm64, Windows arm64 | nothing | |

*Everything* is the download of the library, the tests, the
[operator cases](operator-cases.md), the sparse and binding cases that Python computes
too, a save and a restart of the image, and what
[an image does while it is watched](development.md#tests).

On Windows:

- The official release needs the
  [Microsoft Visual C++ Redistributable](library.md#on-windows). Most computers have it.
- A library that is loaded cannot be replaced or deleted. `ORTDownloader` keeps a file
  that has the right bytes already, and signals an error for another one that a program
  uses.
