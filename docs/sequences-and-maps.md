# Sequences, maps and optional values

Most models take and answer tensors. ONNX has three other kinds of values:

| Kind | In Pharo | Example of its type |
| --- | --- | --- |
| a sequence of tensors, or of maps | an array | `seq(tensor(float))` |
| a map | a dictionary | `map(string,tensor(float))` |
| an optional tensor or sequence | the value, or `nil` when it is absent | `optional(tensor(float))` |

## Probabilities by name

A classifier of scikit-learn, converted by `skl2onnx` without any option, ends
with the operator `ZipMap`. It answers a sequence with a map for each row: the
keys are the labels, and the values are the probabilities. `ORTIris` holds such a
model:

```smalltalk
ORTSession onBytes: ORTIris modelWithZipMap do: [ :session |
	| results |
	results := session evaluate: {
		'flowers' -> #( #( 5.1 3.5 1.4 0.2 ) #( 6.7 3.0 5.2 2.3 ) ) }.
	(results at: 'output_label') first.                          "'setosa'"
	(results at: 'output_probability') first at: 'setosa' ].     "0.978097140789032"
```

The labels are strings or integers, as in the training. An integer label is a Pharo
integer, also when it is too large for a `Float`.

## What the model declares

`valueType` tells the type, with the types inside it:

```smalltalk
info := session outputs last.
info typeDescription.                  "'seq(map(string,tensor(float)))'"
info valueType isSequence.             "true"
info valueType itemType isMap.         "true"
info valueType itemType keyType.       "#string"
info valueType itemType itemType type. "#float"
```

| Message | Answered by |
| --- | --- |
| `isTensor` `isSequence` `isMap` `isOptional` `isSupported` | every type |
| `itemType` | a sequence, a map (the type of its values) and an optional value |
| `keyType` | a map: `#string` or `#int64` |
| `type` `shape` | a tensor; the tensors of a sequence have a shape too, when the model declares it |

## Run it with Pharo values

Give an array for a sequence. Each element becomes a tensor of its own, so the
shapes can differ:

```smalltalk
session evaluate: { 'tensors' -> #( #( 1 2 3 ) #( 4 ) ) }.
```

Two tensors of the same shape stay two tensors. They do not become one larger
tensor.

Give a dictionary for a map, and `nil` for an optional value that is absent. In the
answer, `nil` is an output that is absent.

## Absent, empty, or left out

These are different things, and the binding never takes one for another:

| What you mean | What you give | What happens |
| --- | --- | --- |
| an optional value that is absent | `'x' -> nil` | the model sees no value |
| an input that you forgot | nothing | an error names it, also when it is optional |
| an input with a default value | nothing | the model uses its default value |
| a tensor without an element | `'x' -> #( )`, when the model declares one dimension, or a tensor of the shape `#( 0 4 )` | the model sees this tensor |
| a sequence without a value | `ORTSequence emptyOf: #float`, with `run:` | the model sees an empty sequence |

The C API of ONNX Runtime cannot make an empty sequence. `evaluate:` signals an
`ORTEmptySequenceError` for one. [Limits](limits.md#an-empty-sequence-as-an-input)
says what to do. An empty sequence in an answer is an empty array.

## Run it with native values

`run:` takes an `ORTTensor`, an `ORTSequence` or an `ORTMap` for each input, and
answers one for each output. For an absent output it answers an `ORTAbsentValue`,
so you can close all the results in the same way:

```smalltalk
sequence := ORTSequence from: #( #( 1 2 3 ) #( 4 ) ) type: #float.
results := session run: { 'tensors' -> sequence }.
results collect: [ :each | each asPharoValue ].
results do: [ :each | each close ].
sequence close.
```

`isAbsent` tells an absent value from the others, and `asPharoValue` copies any
value to Pharo.

You can pass an `ORTAbsentValue` to an optional input, just like `nil`.
For a required input, `run:`, `runAsync:` and `bindInput:to:` signal
`ORTInvalidValueError` with the input name even if the absent value has
no type of its own.

### ORTSequence

```smalltalk
ORTSequence from: #( #( 1 2 3 ) #( 4 ) ) type: #float.
ORTSequence withAll: { firstTensor. secondTensor }.
ORTSequence emptyOf: #float.

sequence size.           "2"
sequence itemShapes.     "#(#(3) #(1))"
sequence at: 1.          "an ORTTensor, that you close"
sequence do: [ :each | each values ].   "closes each tensor after the block"
```

### ORTMap

```smalltalk
map := ORTMap
	from: { 'cat' -> 0.75. 'dog' -> 0.25 } asDictionary
	keyType: #string
	valueType: #float.
map keys.      "#('cat' 'dog')"
map values.    "#(0.75 0.25)"
map size.      "2"
```

The order of the keys is the one of ONNX Runtime.

Each message that makes a sequence or a map also exists with `do:`, which closes it
after the block. [Ownership](ownership.md) says who closes what, and how to give the
sequence that a model answers to another model.

## Errors say where

What is wrong is found before the model runs. The error names the input and the
place in it:

```smalltalk
session evaluate: { 'tensors' -> #( #( 1 2 ) #( 3 'four' ) ) }.
"ORTInvalidTensorError: input tensors[2]: 'four' does not fit in the element type float: …"
```

`location` answers this place, such as `'input tensors[2]'`.

When the model declares a shape for the tensors of a sequence, the binding checks
each tensor: the number of dimensions, and each dimension that the model fixes. ONNX
Runtime does not, and neither does Python.
