# ONNX Runtime for Pharo

[![Pharo](https://img.shields.io/badge/Pharo-13--15-%23aac9ff.svg)](https://github.com/pharo-project/pharo)
[![CI](https://github.com/Gabriel-Darbord/pharo-onnxruntime/actions/workflows/ci.yml/badge.svg?branch=main&event=push)](https://github.com/Gabriel-Darbord/pharo-onnxruntime/actions/workflows/ci.yml?query=branch%3Amain+event%3Apush)
[![License](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

Run a trained model from Pharo, without Python.

Many tools can write a trained model in the [ONNX](https://onnx.ai) format:
PyTorch, scikit-learn, TensorFlow and others.
[ONNX Runtime](https://onnxruntime.ai) runs these models. This project calls
its C API from a Pharo image. It needs no other process and no C compiler.

## Install

Load the project in Pharo 13, 14 or 15, on Linux, macOS or Windows:

```smalltalk
Metacello new
	baseline: 'ONNXRuntime';
	repository: 'github://Gabriel-Darbord/pharo-onnxruntime:main/src';
	load.
```

The library ONNX Runtime is not in this repository. If you do not have it, this
downloads the official release from GitHub, checks it, and puts it in the
directory `pharo-local` of your image:

```smalltalk
ORTDownloader new download.
```

If you have it, say where it is:

```smalltalk
ORTLibrary path: '/path/to/libonnxruntime.so'.
```

[Finding the library](docs/library.md) says which versions work, and
[Limits](docs/limits.md#systems) what was run on each system.

## Example

The project holds a small model, trained in Python, that tells the species of an
iris flower from the length and the width of its sepal and of its petal:

```smalltalk
ORTSession onBytes: ORTIris model do: [ :session |
	session evaluate: {
		'flowers' -> #( #( 5.1 3.5 1.4 0.2 ) #( 6.7 3.0 5.2 2.3 ) ) } ].
```

It answers a dictionary with the outputs of the model. `label` is
`#( 'setosa' 'virginica' )`, and `probabilities` holds the probability of each
species for each flower.

A classifier that scikit-learn trained and `skl2onnx` converted without any option
gives the name of each probability. This works too:

```smalltalk
(ORTIris probabilitiesOf: #( #( 5.1 3.5 1.4 0.2 ) )) first at: 'setosa'.
	"0.978097140789032"
```

A long run does not have to stop the image. `evaluateAsync:` answers at once, the
windows go on, and you can cancel the run when its answer is no longer useful:

```smalltalk
| session run |
session := ORTSession onBytes: ORTIris model.
run := session evaluateAsync: { 'flowers' -> #( #( 5.1 3.5 1.4 0.2 ) ) }.
(run waitAtMost: 1 second ifTimedOut: [ run cancel. nil ])
	ifNotNil: [ :results | results at: 'label' ].	"#('setosa')"
```

[Runs in the background](docs/background-runs.md) says who owns what, and how long
a cancel takes. `ORTIrisGuess` classifies a flower whose measures change, and gives
up each answer that comes too late.

With a model of your own, use `ORTSession onFile: 'model.onnx' do: [ … ]`. A large
model takes seconds to open, and the other processes of the image go on meanwhile.
`onFileAsync:` answers at once, so the windows go on too: see
[Open a model in the background](docs/background-openings.md).

A session says what its model needs and what it answers:

```smalltalk
ORTSession onBytes: ORTIris model do: [ :session |
	session inputs collect: [ :each | { each name. each type. each shape } ] ].
	"#(#('flowers' #float #(nil 4)))"
```

## What it does not do

- It runs models on the CPU. There is no GPU, no training, no tokenizer and no
  custom operator.
- Sparse inputs and outputs are matrices. Only some storage formats work
  with each operator. The binding never converts them to dense tensors.
- `evaluate:` and `run:` stop the whole image until the run ends. In the background,
  the runs are made one after the other. A cancel waits for the end of the operator
  that ONNX Runtime computes at that moment.

[Limits](docs/limits.md) gives the details.

## Related projects

- [Rudesheim Neural Network](https://github.com/devid-rudesheim/NeuralNetwork-Rudesheim-Pharo)
  trains and runs networks that are written in Pharo itself. It also imports ONNX
  files, for the kinds of layers that it implements.
- [PharoInfer](https://github.com/pharo-llm/pharo-infer) runs language models in the
  format GGUF, with llama.cpp.
- [HeuristicCompletion](https://github.com/omarabedelkader/HeuristicCompletion-Benchmarks-Multiples)
  compares ways to complete Pharo code. It asks language models through a separate
  server.

They compute with other engines. None of them runs a model through ONNX Runtime, or
cancels such a run.

## Documentation

- [Finding the library](docs/library.md): where it is looked for, the download,
  the errors, and the usage events that are turned off.
- [Sessions](docs/sessions.md): open a model, read what it declares, run it, and
  its options. With an example that uses DataFrame.
- [Runs in the background](docs/background-runs.md): let the image work during a
  run, wait for it, cancel it, and what happens when the image is saved.
- [Open a model in the background](docs/background-openings.md): let the image work
  while a large model opens, wait for it or cancel it, with measurements.
- [Sparse matrices](docs/sparse.md) and a feature scoring example.
- [Reusable CPU buffers](docs/binding.md) for repeated predictions.
- [Tensors](docs/tensors.md): from and to arrays, and every element type.
- [Sequences, maps and optional values](docs/sequences-and-maps.md): the
  probabilities of a classifier by name, and what is absent, empty or left out.
- [Ownership](docs/ownership.md): what to close, and what happens when the image
  starts again.
- [Limits](docs/limits.md): what is not covered.
- [Operator cases](docs/operator-cases.md): how the results are compared with
  Python, and the cases that the runtime itself fails.
- [Development](docs/development.md): the packages, the tests and the scripts.
- [Changelog](CHANGELOG.md)

## Licence

This project has the [MIT](LICENSE) licence. What comes from somewhere else:

- ONNX Runtime has the
  [MIT](https://github.com/microsoft/onnxruntime/blob/v1.32.0/LICENSE) licence.
  The declarations of its C API, in `ORTApiDeclarations`, are generated from the
  header of its release 1.32.0.
- The [Iris data set](examples/iris/README.md) has the licence CC BY 4.0.
- The operator cases of ONNX have the licence
  [Apache-2.0](https://github.com/onnx/onnx/blob/v1.23.2/LICENSE). They are not
  in the repository: a script writes them from the Python package `onnx`.
