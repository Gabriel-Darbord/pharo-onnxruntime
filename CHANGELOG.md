# Changelog

## Unreleased

- Open a model in the background. `onFile:`, `onBytes:` and `reopen` stop only the
  process that sends them, and no longer the whole image. `onFileAsync:` and
  `onBytesAsync:` answer an [`ORTOpening`](docs/background-openings.md), which can be waited
  for and cancelled. A save or the end of the image cancels the openings first.
- A session keeps a copy of the `ORTSessionOptions` that it is opened with. The object can be
  changed for the next model at once.
- Work on Windows x64. The tests, the operator cases and the other checks run there in the
  continuous integration, on every version of Pharo.
- On Windows, load ONNX Runtime from the file of the user, and never the older one of the
  system. The libraries that it needs are not searched in `PATH`. An error says when the
  Visual C++ Redistributable is missing.
- On Windows, refuse a library whose file is cut short or damaged, before it is loaded.
- `ORTDownloader` keeps the files that have the right bytes already, and says when a
  library that is in use cannot be replaced.
- Repair the runs in the background after `ORTRuntime reset`: they could fail for ever,
  because they got the native thread of the runtime of before.
- Read and run sparse matrices in COO, CSR and block sparse storage. See the
  [kernel limits](docs/sparse.md) and the feature scoring example.
- [Bind CPU inputs and outputs](docs/binding.md), refill native buffers and
  reuse them across ordinary and background runs. This also works when a
  graph returns an input directly. Failed or cancelled runs leave reusable
  inputs writable and invalidate reserved outputs.

- Call the functions of the C API of ONNX Runtime by name. Their positions are
  generated from the header of the release 1.32.0. An error status becomes a
  Pharo error with its code and message.
- Find the library at a given path, in an environment variable or in the usual
  directories. `ORTDownloader` downloads the official release when asked, and
  checks it.
- Make dense tensors from Pharo arrays or bytes, and read them, for 24 element
  types.
- Open a model from a file or from bytes, read what it declares and its metadata,
  and run it for all its outputs or some. An input with a default value can be left
  out. Choose the number of threads and the optimization level.
- Signal an error when something closed is used, also after the image was saved
  and started again. Open a session on a file again with `reopen`.
- Run models with sequences, maps and optional values, from Pharo arrays,
  dictionaries and `nil`, or from an `ORTSequence` and an `ORTMap`. A classifier
  that was converted with `ZipMap` answers its probabilities by name. The declared
  type of an input or an output says what is inside it.
- Name the place in an input or an output where a value is wrong. A wrong
  name, a missing input or an absent value for a required input signals
  `ORTInvalidValueError`. This includes an `ORTAbsentValue` without a type.
  `ORTInvalidTensorError` is now a subclass of `ORTInvalidValueError`.
- Signal an `ORTInvalidStringError` for a string of a model that is not in UTF-8.
- Run a model in the background with `evaluateAsync:` and `runAsync:`, while the image
  works. The run can be waited for by several processes, with a time limit or without,
  and cancelled. It keeps the memory of the session and of its inputs until ONNX
  Runtime has returned. A queue makes the runs one after the other and refuses more
  than it can hold. A save or the end of the image cancels them first.
- Add an example: small models, trained in Python, that classify iris flowers.
  `ORTIrisGuess` follows a flower whose measures change.
