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
- Opening a session still stops the image.
- A wait that ends because its time is over does not stop the run.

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

The continuous integration runs on Linux x64. The project is also tested by hand
on macOS arm64. The code for Windows follows the documentation of ONNX Runtime, and
nobody ran it yet.
