# Development

## Packages

| Package | Group | What it holds |
| --- | --- | --- |
| `ONNXRuntime` | `Core` | the binding |
| `ONNXRuntime-Examples` | `Examples` | the models of the example |
| `ONNXRuntime-Development` | `Development` | what reads the C header |
| `ONNXRuntime-Tests` | `Tests` | the tests |

The group `default` is `Core` and `Examples`. The group `all` is everything.

The tags of `ONNXRuntime` go from the C API to what the user sees:

- `Native`: the function table, the library, and `ORTHandle`, which owns one
  native object.
- `Tensors`: `ORTTensor` and the element types.
- `Types`: what a model declares: a tensor, a sequence, a map or an optional value.
- `Values`: `ORTSequence`, `ORTMap`, and what they share with `ORTTensor`.
- `Sessions`: `ORTSession` and what describes a model, then what makes a run:
  `ORTRunFrame` is the memory of one call. `ORTTask` is work in the background: `ORTRun`
  is a run, and `ORTOpening` is the opening of a model. An `ORTRunQueue` gives them to a
  native thread.
- `Errors`.

## The function table

The C API is a struct of function pointers. The binding calls a function by its
name, and needs its position in the struct. No position is written by hand:
`ORTHeaderReader` reads the header `onnxruntime_c_api.h` of the release and writes
the methods of `ORTApiDeclarations`.

To do it again, take the directory `include` that `ORTDownloader` unpacks:

```smalltalk
(ORTHeaderReader readDirectory: ORTDownloader defaultDirectory / 'include') install.
```

`ORTFunctionTableTest` compares the positions with what a small C program says. The
test writes this program and compiles it with the same header, so it needs a C
compiler: `cc`, or on Windows the one of Visual Studio, which the test finds by itself.
Another test checks the SHA-256 of the header.
The same compiler builds `scripts/empty_sequence.c`, which shows a
[limit of the C API](limits.md#an-empty-sequence-as-an-input).

## A new release of ONNX Runtime

1. In `ORTDownloader`, change the version, and the names and the SHA-256 of the
   archives.
2. Download it and generate the declarations again, as above.
3. In the scripts, change the versions of `onnxruntime` and of `onnx`, then make
   the lock files again with `uv lock --script`.
4. Run the tests with the [operator cases](operator-cases.md). A new element type
   appears there as a difference.
5. Copy the new list to `docs/operator-cases-list.md`.

## Tests

```smalltalk
Metacello new
	baseline: 'ONNXRuntime';
	repository: 'tonel:///path/to/pharo-onnxruntime/src';
	load: #( 'all' ).
```

A test that needs something absent is skipped and says why. When the environment
variable `CI` is set, it fails instead.

| Environment variable | Meaning |
| --- | --- |
| `ONNXRUNTIME_LIBRARY` | where the library is |
| `ONNXRUNTIME_DOWNLOAD` | when set, the first test that needs the library downloads it |
| `ONNXRUNTIME_CASES` | where the operator cases are |
| `ONNXRUNTIME_REFERENCES` | directory written by `scripts/sparse_reference.py` |
| `ONNXRUNTIME_SINGLE_THREAD` | set to 1 to override both ONNX session thread counts for the checks |
| `ONNXRUNTIME_STRESS` | set to 1 for the longer reuse benchmark |
| `ONNXRUNTIME_BENCHMARK` | file for median time, sampled resident memory and calls |
| `ONNXRUNTIME_REPORT` | the file where the list of the operator cases is written |

`ORTLedgerTable` stands between the binding and the library in the tests of
ownership. It counts what each call allocates and releases, and can make any call
fail. So these tests do not wait for the garbage collector.

`ORTRunRaces` starts runs in the background and disturbs them: other processes
cancel them, wait too short a time, and close what they use, at moments that a seed
chooses. The processors decide who wins. Each run must end once, and nothing may be
left. The test plays 100 seeds, and you can play others:

```smalltalk
races := ORTRunRaces new.
1000 to: 2000 do: [ :seed | races playWith: seed ].
races outcomes.
races problems.
```

A test cannot save the image and start it again. A script does it, on a copy of an
image that holds the tests. It saves, quits and leaves the image while a model runs and
another one opens. On Windows, start it in Git Bash:

```sh
scripts/check_restart.sh /path/to/vm /path/to/Pharo.image
```

An image cannot tell either whether it was frozen. Another script starts it and
watches it from outside. It measures how long the image does not answer, cancels
runs, closes what they use, and compares the answers with Python. It also opens a model of
512 MiB, and measures [how late another process is](background-openings.md#measured):

```sh
uv run --locked --script scripts/check_async.py /path/to/vm /path/to/Pharo.image
```

On Windows, give the program `PharoConsole.exe` as the VM. A last script, for Windows and
Git Bash, checks that [the right library](library.md#on-windows) is loaded when another one
is where Windows looks first. It works with a copy of the VM:

```sh
scripts/check_library.sh /path/to/PharoConsole.exe /path/to/Pharo.image
```

## Scripts

They have their versions pinned, and run with
[uv](https://docs.astral.sh/uv/): `uv run --locked --script <script>`.

| Script | What it makes |
| --- | --- |
| `scripts/sparse_reference.py` | [sparse cases](sparse.md) and [CPU binding comparisons](binding.md) |
| `scripts/operator_cases.py` | the operator cases, with what Python gives |
| `scripts/test_models.py` | the small models of `ORTTestModels`: it prints the name and the bytes of each one, in Base64 |
| `scripts/check_async.py` | nothing: it checks the runs and the openings in the background from outside, and prints what it measured |
| `scripts/test_watcher.py` | nothing: it checks, without Pharo, that `check_async.py` reports an image that fails |
| `examples/iris/iris.py` | the models of the example, and what Python answers with them |

## Continuous integration

`ci.yml` runs the tests, the operator cases, the restart and the runs watched from
outside on each version of Pharo, on Linux and on Windows. The jobs on Windows also run
`check_library.sh`. `test.yml` holds the steps of one job. smalltalkCI does not run Pharo on
Windows, so there a step gets the image and the VM from `files.pharo.org`, loads the
project, and runs the tests from the command line.

`optional.yml` does the same on the development version of Pharo, which can break for
reasons that are not in this project: a failure there stops no merge.
Both skip their jobs when a change touches only documentation.
