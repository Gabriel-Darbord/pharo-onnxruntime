#!/bin/sh
# Saves an image with open sessions, tensors, sequences and maps, while a model
# runs and another one opens, and starts it again. Checks that each one signals an
# error, that what was read from them is still there, that the runs and the
# openings were cancelled, that a new one works, and that a session opens its file
# again. Then leaves an image during such work.
#
#     scripts/check_restart.sh <vm> <image>
#
# The image must hold the group Tests of the baseline, and find ONNX Runtime.
# The check works on a copy of the image, beside it. Each process has a time
# limit, because a save or an end that waits for ever is what this looks for.
set -eu

vm=$1
directory=$(cd "$(dirname "$2")" && pwd)
name=$(basename "$2" .image)
copy=restart-check
seconds=60

if command -v timeout > /dev/null; then
	limit="timeout -k 5 $seconds"
else
	echo "There is no command 'timeout' here: the processes have no time limit."
	limit=
fi

pharo() {
	$limit "$vm" --headless "$copy.image" --no-default-preferences "$@"
}

fresh() {
	cp "$name.image" "$copy.image"
	cp "$name.changes" "$copy.changes"
}

cd "$directory"
trap 'rm -f "$copy.image" "$copy.changes"' EXIT

echo "== Save and quit during the work, then start again"
fresh
pharo eval --save "ORTRestartCheck prepare"
pharo eval "ORTRestartCheck verify"

echo "== Save during the work and go on, then start the saved image"
fresh
pharo eval "ORTRestartCheck saveAndGoOn"
# The saved image goes on by itself, and ends before this does.
pharo eval "30 seconds wait. Smalltalk exit: 1"

echo "== Leave during the work"
fresh
pharo eval "ORTRestartCheck leaveBy: [ Smalltalk snapshot: false andQuit: true ]"
pharo eval "ORTRestartCheck leaveBy: [ Smalltalk exit: 0 ]"

echo "The save, the restart and the end are as they must be."
