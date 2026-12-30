# Open a model in the background

ONNX Runtime reads and optimizes a model when it opens it. For a large model, this
takes seconds. It does this in a thread of its own, and the image goes on.

| Messages | Who waits |
| --- | --- |
| `onFile:`, `onBytes:`, the same with `options:` or `do:`, and `reopen` | the process that sends them |
| `onFileAsync:`, `onFileAsync:options:`, `onBytesAsync:`, `onBytesAsync:options:` | nobody |

With `onFile:`, there is nothing else to do: the other processes of the image work
until the session is there. But a process that waits does not do its own work. **The
process of the user interface should not send `onFile:` for a large model**: the
windows would not answer until the end. This also concerns a playground.

The other messages answer an `ORTOpening` at once:

```smalltalk
opening := ORTSession onFileAsync: 'model.onnx'.
[ | session |
session := opening wait.
presenter defer: [ presenter useSession: session ] ] fork.
```

An argument that is wrong signals its error at once, and so does a library that is not
found. What ONNX Runtime says of the model comes with `wait`.

## Waiting

An `ORTOpening` is waited for like [a run](background-runs.md#waiting), with the same
messages: `wait`, `waitAtMost:`, `waitAtMost:ifTimedOut:`, `awaitEnd`, `isFinished` and
`state`.

Any number of processes can wait. They all get the same session, and close it once.
When the opening failed, each of them gets the error of ONNX Runtime.

| What ends | What happens to the opening |
| --- | --- |
| the time of `waitAtMost:` | it goes on; wait again, or cancel it |
| a process that waits for an `ORTOpening` | it goes on, for the others and for a later `wait` |
| a process that waits in `onFile:`, `onBytes:` or `reopen` | it is cancelled, because nobody else can get the session |

In the last case, the process ends at once. It does not wait for ONNX Runtime.

## Cancelling

`cancel` does not wait. It answers `true` when nobody will get a session, and `wait`
signals an `ORTRunCancelledError` then. It answers `false` when the opening had ended
before. `discard` does the same, and also closes a session that is there already.

**ONNX Runtime looks at the cancel between the steps of the opening**: when the graph is
read, between two optimizations, and between the weights that it prepares. It never
looks inside one step. Most often it stops after a part of a second. A model for which
one optimization computes a lot stops only after it. The image works meanwhile.

What was made until then is released before the opening ends.

## What the opening uses

- **The bytes of `onBytesAsync:` are not copied**, because a model can be large. Do not
  change them before the end.
- The options are copied when you send the message. You can change the object and open
  another model with it at once.
- The file must stay where it is until the end.
- You can forget the opening. It goes on to its end, and then the garbage collector
  releases the session. Use `discard` when you know that you do not need it.

## The order

One native thread opens the models, one after the other. It is not the thread of
[the runs](background-runs.md#the-queue): a long run does not delay an opening, and an
opening does not delay a run. They share the processors. There is no limit on the
number of openings that wait.

`evaluate:` and `run:` still stop the whole image, also the process that waits for a
session.

## Saving and quitting

No opening survives the save or the end of the image, as for
[the runs](background-runs.md#saving-and-quitting):

1. No new opening starts. It signals an `ORTRunRefusedError`.
2. All the openings are cancelled. Those who wait get an `ORTRunCancelledError`, which
   says that the image was saved or quit. This also concerns `onFile:`.
3. The image waits until ONNX Runtime has returned. A long step delays the save.

After the save, models can be opened again. Nothing is opened again by itself: the one
that got the error decides.

## Measured

`scripts/check_async.py` makes a model of 512 MiB, eight matrices that a row of numbers
is multiplied by, and opens it in two ways. A process of the image ticks every 10 ms
meanwhile, at the priority of the user interface. The script fails when `onFile:` makes
a tick more than 100 ms late.

- *Before* is the opening in the thread of the image. The versions before this one
  worked like that.
- *After* is `onFile:`.

This is what it printed with ONNX Runtime 1.32.0, for three openings in each way:

| System | Pharo | Opening, before | Latest tick, before | Opening, after | Latest tick, after |
| --- | --- | --- | --- | --- | --- |
| Windows 11 x64 | 13 | 0.63 to 0.68 s | 661 ms late | 0.64 to 0.66 s | 22 ms late |
| Windows 11 x64 | 14 | 0.65 to 0.69 s | 682 ms late | 0.65 to 0.68 s | 22 ms late |
| Windows 11 x64 | 15 | 0.65 to 0.68 s | 683 ms late | 0.65 to 0.66 s | 22 ms late |
| Windows x64, continuous integration | 13 | 0.78 to 0.96 s | 946 ms late | 0.96 s | 29 ms late |
| Windows x64, continuous integration | 14 | 0.91 to 0.93 s | 921 ms late | 0.91 to 0.92 s | 24 ms late |
| Windows x64, continuous integration | 15 | 0.74 to 0.78 s | 798 ms late | 0.77 to 0.79 s | 23 ms late |
| Linux x64, continuous integration | 13 | 1.11 to 1.12 s | 1114 ms late | 1.09 to 1.14 s | 33 ms late |
| Linux x64, continuous integration | 14 | 1.47 to 1.62 s | 1623 ms late | 1.48 to 1.51 s | 38 ms late |
| Linux x64, continuous integration | 15 | 1.28 to 1.30 s | 1293 ms late | 1.26 to 1.31 s | 14 ms late |

On Windows, a wait of 10 ms takes about 15 ms, also when nothing else happens.

The first use of the library in an image also loads and checks the library itself, in
the thread of the image. On Windows, with this included, the latest tick was 55 ms late.

Each run of the continuous integration shows its own numbers in its summary, for both
systems.
