#!/bin/sh
# Checks on Windows that ONNX Runtime is loaded from the file of the user, and
# not from another onnxruntime.dll. Windows has an older one in its system
# directory, but it looks first beside the program that asks. So this puts a
# decoy there, in a copy of the VM.
#
#     scripts/check_library.sh <vm> <image>
#
# The image must hold the group Tests of the baseline, and find ONNX Runtime.
# It is not changed. This needs Git Bash.
set -eu

program=$(basename "$1")
directory=$(mktemp -d)
trap 'rm -rf "$directory"' EXIT
cp -R "$(dirname "$1")" "$directory/vm"
image=$(cygpath -m "$2")

pharo() {
	timeout -k 5 60 "$directory/vm/$program" --headless "$image" --no-default-preferences eval "$1"
}

echo "== Put another library beside the program"
pharo "ORTLibraryCheck writeDecoy"
echo "== Load the library of the user"
pharo "ORTLibraryCheck verify"
echo "== Load the other one first"
pharo "ORTLibraryCheck verifyAfterDecoy"
