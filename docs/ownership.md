# Ownership

A session, a tensor, a sequence and a map hold memory that is not in the image.
The garbage collector does not see how large it is. So close them when you no
longer need them.

## Who closes what

| What | Who closes it |
| --- | --- |
| A [binding](binding.md) and its input and output tensors | you close each separately |
| A sparse native tensor made with `asNative` | you, or `closeAfter:` |
| An `ORTSparseData` or the answer of a bound evaluation | ordinary Pharo objects, nothing to close |
| A session, a tensor, a sequence or a map that you made | you, with `close` |
| The session that an `ORTOpening` answers | those who wait for it, once, or `discard` of the opening |
| The same, of a method with `do:` | the method, after the block |
| The values that `run:` and `run:outputs:` answer | you |
| The values that `evaluate:` makes | `evaluate:` itself; its answer is made of Pharo objects |
| The values that a run of `runAsync:` answers | those who wait for it, once, or `discard` of the run |
| The values that `evaluateAsync:` makes | the run; its answer is made of Pharo objects |
| The values that you give to `ORTSequence withAll:` | you, and you can close them at once |
| The value that `at:` of a sequence answers | you |
| The value that `do:` of a sequence gives to its block | the sequence, after the block |

The outputs of a run stay valid after the session is closed. A value that `at:`
answered stays valid after its sequence is closed. What `asPharoValue` answered is
a copy, and stays after everything is closed.

An `ORTAbsentValue` holds no memory. You can close it like the other results of a
run, and nothing happens.

When an error happens halfway, what was made until then is released. For example,
when one output of a run cannot be read, all the outputs of that run are released.

If you forget to close an object, the garbage collector releases its memory some
time after nobody uses the object. Do not count on it: the memory of a session is
large, and the image may see no reason to collect.

## During a run in the background

You can close a session, and the values that you gave to `runAsync:`, while the run
uses them. For you they are closed at once: any use signals an `ORTClosedError`. The
run holds their memory, and it is released when the function of ONNX Runtime has
returned. It is the same when you forget them. [Runs in the
background](background-runs.md) says more.

## From one model to the next

An output of a run can be the input of another one. Nothing goes through Pharo:

```smalltalk
results := first run: { 'x' -> tensor }.
[ next run: { 'tensors' -> (results at: 'sequence') } ]
	ensure: [ results do: [ :each | each close ] ].
```

You close what `next` answers, like the results of any other run. This works for
every kind of value. It is also a way to give an empty sequence to a model. Both
sessions must use the same library.

## After the close

Any use of a closed session, tensor, sequence or map signals an `ORTClosedError`.
Closing it again does too. `isClosed` tells whether it is closed. What a session
said of its `inputs` and `outputs` is still there, because it is in the image.

A native call and the check before it are one step for the other processes of the
image. When a process closes a tensor that another one reads, the tensor is closed at
once for everybody, and its memory is released after the read.

## When the image starts again

The memory of ONNX Runtime does not survive the end of the process. After you save
the image and start it again, each session and each native value of before is
closed: using it signals an `ORTClosedError`. ONNX Runtime itself is loaded again
at the next use. The runs and the openings in the background were
[cancelled before the save](background-runs.md#saving-and-quitting).

A session that you opened from a file opens it again when you ask:

```smalltalk
session isClosed ifTrue: [ session reopen ].
```

A session that you opened from bytes does not keep them. Give them again to a new
session.
