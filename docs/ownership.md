# Ownership

A session and a tensor hold memory that is not in the image. The garbage
collector does not see how large it is. So close them when you no longer need
them.

## Who closes what

| What | Who closes it |
| --- | --- |
| A session or a tensor that you made | you, with `close` |
| A session or a tensor of a method with `do:` | the method, after the block |
| The tensors that `run:` and `run:outputs:` answer | you |
| The tensors that `evaluate:` makes | `evaluate:` itself; its answer is made of arrays |

The outputs of a run stay valid after the session is closed.

When an error happens halfway, what was made until then is released. For example,
when one output of a run cannot be read, all the outputs of that run are released.

If you forget to close an object, the garbage collector releases its memory some
time after nobody uses the object. Do not count on it: the memory of a session is
large, and the image may see no reason to collect.

## After the close

Any use of a closed session or tensor signals an `ORTClosedError`. Closing it
again does too. `isClosed` tells whether it is closed. What a session said of its
`inputs` and `outputs` is still there, because it is in the image.

A native call and the check before it are one step for the other processes of the
image. So a process cannot close a tensor while another one reads it.

## When the image starts again

The memory of ONNX Runtime does not survive the end of the process. After you save
the image and start it again, each session and each tensor of before is closed:
using it signals an `ORTClosedError`. ONNX Runtime itself is loaded again at the
next use.

A session that you opened from a file opens it again when you ask:

```smalltalk
session isClosed ifTrue: [ session reopen ].
```

A session that you opened from bytes does not keep them. Give them again to a new
session.
