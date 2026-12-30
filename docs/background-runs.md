# Runs in the background

`evaluate:` and `run:` stop the whole image until the model has run. The messages
of this page answer at once. The image goes on, and you can cancel the run.

```smalltalk
run := session evaluateAsync: { 'x' -> #( #( 1 2 ) #( 3 4 ) ) }.
"The windows answer, and other processes work."
run wait.   "the same dictionary as #evaluate: answers"
```

| In the image | In the background |
| --- | --- |
| `evaluate:`, `evaluate:outputs:` | `evaluateAsync:`, `evaluateAsync:outputs:` |
| `run:`, `run:outputs:` | `runAsync:`, `runAsync:outputs:` |

[Open a model in the background](background-openings.md) says the same of the opening.

They take the same arguments, and answer an `ORTRun`. All kinds of values work:
dense and sparse tensors, sequences, maps and optional values that are absent.
A [binding](binding.md) also answers a run with `evaluateAsync`. It reserves
the buffers before it enters the same queue.

The process of the user interface must not send `wait`, because the windows would
stop. Fork a process that waits:

```smalltalk
[ | results |
results := run wait.
presenter defer: [ presenter show: results ] ] fork.
```

`ORTIrisGuess` is a complete example. It classifies a flower whose measures change,
and gives up the run for the measures of before.

## The inputs

Everything about the inputs happens before `evaluateAsync:` or `runAsync:` answers.
A wrong name, a missing input or a value of the wrong type signals its error there.

- `evaluateAsync:` copies your arrays and dictionaries. You can change them at once.
- `runAsync:` keeps the memory of your native values, and does not copy it. You can
  close them at once, and the session too. For you they are closed. Their memory is
  released when the run has ended.

You can also forget the values, the session and the run. The run goes on to its end,
and the garbage collector cannot release what it uses.

## The outputs

The run answers one dictionary. `wait` answers this same dictionary each time, to
every process that waits.

- With `evaluateAsync:`, it holds Pharo objects. There is nothing to close.
- With `runAsync:`, it holds native values. They belong to those who wait. Close
  them once, when the last one has read them.

`run discard` says that nobody needs the results: it cancels the run, or closes the
native values that it answered already. When you forget the run and its results, the
garbage collector releases them some time later, like
[any native value](ownership.md).

## Waiting

| Message | What it does |
| --- | --- |
| `wait` | waits for the end, and answers the results or signals the error |
| `waitAtMost: 2 seconds` | the same, and signals an `ORTRunTimeoutError` when the time is over |
| `waitAtMost: 2 seconds ifTimedOut: [ … ]` | the same, and answers the value of the block |
| `awaitEnd` | waits for the end, and signals nothing |
| `isFinished`, `state` | do not wait |

When the time of a wait is over, **the run goes on**. Only the wait has ended. To
end the run as well, cancel it:

```smalltalk
run waitAtMost: 2 seconds ifTimedOut: [ run cancel. nil ]
```

You can terminate a process that waits. This changes nothing for the run, nor for
the other processes that wait. You can also terminate a process that asks for runs: a
run that is in the queue goes on, and nothing is left of the others.

When the run fails, `wait` signals the same error as `evaluate:` would, with the
function, the code and the message of ONNX Runtime. Each process that waits gets a
copy of its own.

## Cancelling

`cancel` does not wait, also when the results of another run are being read. It
answers `true` when nobody will get a result, and `false` when the run had completed
or failed before. After `true`, `wait` signals an `ORTRunCancelledError`.

| When the cancel comes | What happens |
| --- | --- |
| before the start | the run leaves the queue at once; ONNX Runtime never sees it |
| while ONNX Runtime works | ONNX Runtime is asked to stop, and the run ends when its function has returned |
| after the work, before the results are read | the results are released; the run is cancelled |
| after the end | nothing; the results stay valid |

The error says which one it was: `hasStarted` tells whether ONNX Runtime got the
work, and `runtimeError` holds what ONNX Runtime said, or `nil`.

The state of a run changes from `#queued` to `#running`, and then once to
`#completed`, `#failed` or `#cancelled`. A run that is cancelled during the work stays
`#running` until ONNX Runtime has returned.

A cancel concerns one run only. The session stays open, and its next run gives the
right answer.

The run releases its inputs before it reports `#cancelled`, even when it
never started. Once `awaitEnd` returns or `wait` signals cancellation, a
waiting process can refill a [reusable input](binding.md) or bind it as an
output if no other run or reader holds it.

### How long it takes

**ONNX Runtime looks at the cancel between two operators, also inside the body of a
`Loop`, and never inside one operator.** A model with many short operators stops
after some milliseconds. A model that spends ten seconds in one large matrix
multiplication stops after these ten seconds. Nothing can stop it before: the
operator still reads the inputs, so their memory must stay. The image works
meanwhile.

## The queue

One native thread makes the runs, one after the other, in the order in which they
were asked. ONNX Runtime shares the work of one run between its own threads, as with
`evaluate:`.

The queue takes 16 runs that have not ended. The next one signals an
`ORTRunRefusedError`, and nothing is left of it. Each run in the queue keeps its
inputs in memory. Cancel the ones that are no longer useful, or change the limit:

```smalltalk
ORTRuntime current runQueue capacity: 4.
```

You can send `evaluate:` during a run in the background. It does not go through the
queue: it stops the image, as always.

## Saving and quitting

No run survives the save or the end of the image, and no
[opening of a model](background-openings.md#saving-and-quitting). Before the image is
saved or quits:

1. The queue takes no new run. It signals an `ORTRunRefusedError`.
2. All the runs are cancelled. Their error says that the image was saved or quit.
3. The image waits until ONNX Runtime has returned. **One long operator delays the
   save**, because the memory that it uses must not be saved or released under it.

After the save, the queue takes runs again. Your sessions are still open.

In an image that is started again, the runs of before are cancelled: waiting for one
signals the error at once. Their native results are closed, like
[all that is native](ownership.md#when-the-image-starts-again). A new run works as
soon as you open a session again.

`Smalltalk exit:` ends the process without these steps. The system then stops the
native thread, and nothing is saved.

## What still stops the image

- Changing large arrays into tensors, and tensors into arrays. This is work in Pharo:
  other processes of the same priority wait during it. The queue reads the results at
  a lower priority than the one of the windows, and other processes can ask for runs
  and cancel them meanwhile. Large inputs are better given as an `ORTTensor`, with
  `runAsync:`.
- `evaluate:` and `run:`.
- The first use of the library, which loads it.

## Why a thread of Pharo

ONNX Runtime has a function `RunAsync`, and the binding does not use it. Both ways
were tried on Pharo 13, 14 and 15, with the same model:

| | A worker thread that calls `Run` | `RunAsync` |
| --- | --- | --- |
| Threads of the session | any number | refused when the session has one thread for its operators |
| End of the run | the VM signals a semaphore | a function of the image is called from a thread of ONNX Runtime, which waits for its answer |
| When the image is not ready for it | the thread waits | with the callbacks that Pharo runs in the thread of the VM, the VM crashes |
| Cancel | the same function, `RunOptionsSetTerminate` | the same |
| Memory of the call | needed until the function returns | needed until the callback was called |

`RunAsync` brings one thing more: several runs at the same time. This is not a goal
here. The worker is the `TFWorker` that every supported VM has.

## Measured

`scripts/check_async.py` watches an image from another process. The image sends a
heartbeat every 50 ms. While ONNX Runtime works, which the processor time of the VM
shows, the script sends a request. The model makes thousands of small matrix
multiplications in one thread for more than two seconds, ten times in each way. This
is what it saw with ONNX Runtime 1.32.0 on macOS arm64:

| Pharo | Way | Runs | Time of a run | Heartbeats in a run | Longest gap | Longest wait for the reply | Replies before the end |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 13 | `run:` | 10 | 2.7 to 3.5 s | 1 | 3453 ms | after the end | 0 |
| 13 | `runAsync:` | 10 | 2.4 to 3.4 s | 37 to 51 | 86 ms | under 1 ms | 10 |
| 14 | `run:` | 10 | 2.7 to 3.5 s | 1 | 3446 ms | after the end | 0 |
| 14 | `runAsync:` | 10 | 2.4 to 4.6 s | 36 to 69 | 87 ms | under 1 ms | 10 |
| 15 | `run:` | 10 | 2.6 to 3.4 s | 1 | 3351 ms | after the end | 0 |
| 15 | `runAsync:` | 10 | 2.3 to 3.0 s | 32 to 46 | 86 ms | under 1 ms | 10 |

The version before this one had only `run:`, and was as frozen as `run:` is now. On
Linux and on Windows, the continuous integration does the same with fewer runs, and
shows the times in its summary.
