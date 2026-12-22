# Limits

## A run blocks the image

The call is made in the thread of the VM. Until the run ends, no other process of
the image works and the windows do not answer. ONNX Runtime itself can use several
threads for the run. There is no way to stop a run from Pharo.

## What is not covered

- **Other devices than the CPU.** ONNX Runtime has execution providers for GPUs
  and other processors. None can be chosen here.
- **Training.**
- **Custom operators** and libraries of operators.
- **Tokenizers** and other steps before or after the model. A model for text often
  takes numbers that a tokenizer makes from the text: you must give the numbers.
- **Sequences, maps, optional values and sparse tensors.** `inputs` and `outputs`
  describe them. Running a model that needs one, or asking for an output that is
  one, signals an `ORTUnsupportedTypeError` that names the type, such as
  `seq(tensor(float))`. An input that the model declares optional cannot be given
  either.
- **Reading or changing the graph** of a model.
- **Memory shared with Pharo.** The elements of a tensor are copied in and out.

Converters often have an option to answer tensors instead. For example, `skl2onnx`
makes a classifier that answers a sequence of maps, unless you give it the option
`zipmap=False`.

## Systems

The continuous integration runs on Linux x64. The project is also tested by hand
on macOS arm64. The code for Windows follows the documentation of ONNX Runtime, and
nobody ran it yet.
