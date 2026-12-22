# Changelog

## Unreleased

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
- Add an example: a small model, trained in Python, that classifies iris flowers.
