# Finding the library

ONNX Runtime is a native library. This repository does not hold it.

## Where it is looked for

The library is loaded at the first use. The first of these that is set, or that
holds the library, is used:

1. The path given by `ORTLibrary path:`. It is a file, or a directory that holds
   the library itself or in its directory `lib`, as an archive of a release does.
2. The path in the environment variable `ONNXRUNTIME_LIBRARY`.
3. The directory where `ORTDownloader` puts it: `pharo-local/onnxruntime/` and
   the version, beside the image.
4. The directories of the system:
   - macOS: `/opt/homebrew/lib` and `/usr/local/lib`.
   - Linux: `/usr/local/lib`, `/usr/lib`, `/usr/lib64`, and the directory of the
     processor in `/usr/lib`, such as `/usr/lib/x86_64-linux-gnu`.
   - Windows: none. Windows has an older ONNX Runtime of its own in its system
     directory, which must not be taken by mistake: see [below](#on-windows).

A path that you give and that is wrong is an error. The other places are then
not looked at.

`ORTLibrary path:` also works when a library is loaded already. New sessions and
tensors use the new library, and those of before go on with theirs. A session
refuses a tensor made by another library than its own. When the new library cannot
be loaded, that is an error: the old one does not take its place.

## Downloading it

Nothing is downloaded unless you ask. This downloads the release from GitHub:

```smalltalk
ORTDownloader new download.
```

The SHA-256 of the archive must be the one written in `ORTDownloader`. Only then
is the archive unpacked. You get the library, its C headers and its licences.

There is an archive for Linux (x64 and arm64), for macOS (arm64) and for Windows
(x64 and arm64). **The release has none for macOS on an Intel processor.** There, build
the library from its source.

Without a network, download the archive elsewhere. `install:` makes the same
check:

```smalltalk
ORTDownloader new install: '/path/to/onnxruntime-linux-x64-1.32.0.tgz'.
```

`directory:` chooses another place, which you then give to `ORTLibrary path:`.

## Versions

This project asks for version 32 of the C API, the one of ONNX Runtime 1.32.0.
A newer release has it too, because ONNX Runtime keeps the older versions of its
API. An older release does not. The tests run with 1.32.0.

## Errors

They are all subclasses of `ORTLibraryError`. Each message says what to do.

| Error | When |
| --- | --- |
| `ORTLibraryNotFoundError` | no library is where you said, or in any of the directories |
| `ORTWrongArchitectureError` | the library is for another system or processor; its file is read before it is loaded |
| `ORTLibraryTooOldError` | the library does not have the version of the C API |
| `ORTLibraryError` | the file is not ONNX Runtime, it is cut short or damaged, the download failed, or the archive is not the expected one |

An interrupted copy leaves a file that is cut short, or that ends with zeros.
Loading such a file can end the VM, so its end is checked before it is loaded:

- On Linux, the file must hold all that its header describes.
- On macOS, the hashes of the code signature, which are at the end of the file,
  must not be zeros. The system itself refuses a file that is cut short.
- On Windows, the file must hold all that its header describes. The header of an
  official release also has a sum of all the bytes, which must be right. A library
  without this sum must not end with zeros.

Other damage is not looked for on Linux and macOS: `ORTDownloader` checks the SHA-256 of
the archive that it unpacks.

## On Windows

Windows has an `onnxruntime.dll` of its own in its system directory, and other programs
bring one too. When a program asks only for the name, Windows gives the one that is
loaded already, or the one beside the program, or its own. So the library is always
loaded by its full path, and the functions are taken from this file only. When it cannot
be loaded, that is an error, and no other one is tried.

`scripts/check_library.sh` checks this: it puts another `onnxruntime.dll` beside a copy of
the VM, where Windows looks first, and once it loads that one before.

The libraries that ONNX Runtime needs are searched in its own directory, in the one of
the VM and in the one of the system. **They are not searched in the directories of
`PATH`.** Put a library that yours needs beside it.

The official release needs the Microsoft Visual C++ Redistributable. When it is missing,
the error says so, and where Microsoft gives it.

## Usage events

The official builds of ONNX Runtime can send usage events to Microsoft; the file
`Privacy.md` of the release describes them. This project turns them off. It sets
the environment variable `ORT_DISABLE_TELEMETRY` before it loads the library, and
calls `DisableTelemetryEvents` after.
