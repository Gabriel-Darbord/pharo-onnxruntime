# Sessions

A session is a model that is loaded and ready to run.

## Open a model

```smalltalk
session := ORTSession onFile: 'model.onnx'.
session := ORTSession onBytes: aByteArray.
session close.
```

`onFile:do:` and `onBytes:do:` close the session after the block, also when the
block signals an error:

```smalltalk
ORTSession onFile: 'model.onnx' do: [ :session | … ].
```

The process that sends these messages waits until the model is open. The other processes
of the image go on. `onFileAsync:` and `onBytesAsync:` answer at once an `ORTOpening`,
which you can wait for or cancel. Use them in the process of the user interface. See
[Open a model in the background](background-openings.md).

A model can keep its weights in other files. Open it from its file then, so that
ONNX Runtime finds them beside it.

## What the model declares

`inputs` and `outputs` answer an `ORTValueInfo` for each value:

```smalltalk
info := session inputs first.
info name.              "'images'"
info type.              "#float"
info shape.             "#('batch' 3 224 224)"
info typeDescription.   "'tensor(float)'"
```

A dimension is an integer when the model fixes it, a string when the model only
names it, and `nil` when the model says nothing. The shape is `nil` when the
model declares none.

These messages are for tensors. For the other types, `info valueType` says what is
inside: see [Sequences, maps and optional values](sequences-and-maps.md).

A model can give a default value to an input. Such an input is not in `inputs`, but
in `inputsWithDefault`. A run can give it another value, or leave it out:

```smalltalk
session inputs collect: [ :each | each name ].              "#('x')"
session inputsWithDefault collect: [ :each | each name ].   "#('offset')"
session evaluate: { 'x' -> #( 1 2 ) }.
session evaluate: { 'x' -> #( 1 2 ). 'offset' -> #( 5 6 ) }.
```

`metadata` answers what the author wrote: `producer`, `version`, `domain`,
`description`, `graphName`, `graphDescription`, and `custom`, a dictionary.

## Run it with arrays

`evaluate:` takes the name and the value of each input, and answers a dictionary
from the name of each output to its value:

```smalltalk
session evaluate: { 'x' -> #( #( 1 2 ) #( 3 4 ) ) }.
session evaluate: { 'x' -> #( #( 1 2 ) #( 3 4 ) ) } outputs: #( 'y' ).
```

The model says the type of each input. A sequence is an array, a map is a
dictionary, and `nil` is an optional value that is absent. With `outputs:`, you
get only the outputs that you name, in that order, and the model computes only
what they need.

## Run it with native values

`run:` and `run:outputs:` take tensors and answer tensors, in the memory of ONNX
Runtime. Use them to run a model many times on the same input, or to read only a
part of the results. You close the tensors that you made and the ones that you got:

```smalltalk
input := ORTTensor from: #( #( 1 2 ) #( 3 4 ) ) type: #float.
results := session run: { 'x' -> input }.
(results at: 'y') values.
results do: [ :each | each close ].
input close.
```

[Tensors](tensors.md) says how to make them. A sequence or a map has a
[native object](sequences-and-maps.md#run-it-with-native-values) too.

## Run it in the background

`evaluate:` and `run:` stop the image until the run ends. `evaluateAsync:` and
`runAsync:` take the same arguments, and answer at once an `ORTRun`, which you can
wait for or cancel. See [Runs in the background](background-runs.md).

## Options

```smalltalk
ORTSession
	onFile: 'model.onnx'
	options: (ORTSessionOptions new
			 intraOpThreads: 2;
			 interOpThreads: 1;
			 optimizationLevel: #basic;
			 yourself).
```

| Option | Meaning |
| --- | --- |
| `intraOpThreads:` | how many threads share the work of one operator |
| `interOpThreads:` | how many operators can run at the same time; with more than one, the parallel mode of ONNX Runtime is used |
| `optimizationLevel:` | `#none`, `#basic`, `#extended`, `#layout` or `#all`: each one adds to the one before |

What you do not set is left to ONNX Runtime. A session keeps a copy of the options, which
`reopen` uses too: a later change of the object that you gave does not reach it.

## Errors

- `ORTInvalidValueError`: a name that the model does not have, an input that is
  missing, a value of another type than the model declares. Nothing was run. It has
  two subclasses: `ORTInvalidTensorError`, for an array with the wrong shape or an
  element that its type cannot hold, and `ORTEmptySequenceError`, for an
  [empty sequence](limits.md#an-empty-sequence-as-an-input).
- `ORTUnsupportedTypeError`: an input or an output of a type that the binding
  cannot use, such as an opaque value. You can still ask for the other outputs with
  `outputs:`.
- `ORTInvalidStringError`: the model holds or answers a string that is not in UTF-8,
  such as a label. `bytes` answers its bytes. When it is in an output, you can still
  ask for the other ones with `outputs:`.
- `ORTStatusError`: ONNX Runtime refused the model or failed to run it. The error
  has the `function` that failed, a `code`, a `codeName` such as
  `ORT_INVALID_ARGUMENT`, and the `runtimeMessage`.
- `ORTClosedError`: see [Ownership](ownership.md).
- `ORTRunCancelledError`, `ORTRunTimeoutError` and `ORTRunRefusedError`: for
  [runs](background-runs.md) and [openings](background-openings.md) in the background.
  `onFile:` signals the first one when the image is saved while the model opens, and the
  last one when the save has begun already.

They are all subclasses of `ORTError`. The message starts with the input or the
output where the problem is, and `location` answers it, such as
`'input images[2]'`. It is empty when there is no such place.

## With DataFrame

[DataFrame](https://github.com/PolyMathOrg/DataFrame) is a library for tables. It
is not a dependency of this project. When it is loaded in the image, the rows of
a data frame are the input of a model, and an output becomes a column:

```smalltalk
| flowers |
flowers := DataFrame
	withRows: #( #( 5.1 3.5 1.4 0.2 ) #( 6.7 3.0 5.2 2.3 ) )
	columnNames: #( sepalLength sepalWidth petalLength petalWidth ).
flowers addColumn: (ORTIris classify: flowers asArrayOfRows) named: #species.
flowers
```

This loads it:

```smalltalk
Metacello new
	baseline: 'DataFrame';
	repository: 'github://PolyMathOrg/DataFrame/src';
	load.
```
