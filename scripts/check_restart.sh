#!/bin/sh
# Saves an image with an open session and an open tensor, starts it again, and
# checks that both signal an error and that the session opens its file again.
#
#     scripts/check_restart.sh <vm> <image>
#
# The image must hold the group Tests of the baseline, and find ONNX Runtime.
# The check works on a copy of the image, beside it.
set -eu

vm=$1
directory=$(cd "$(dirname "$2")" && pwd)
name=$(basename "$2" .image)
copy=restart-check

cd "$directory"
trap 'rm -f "$copy.image" "$copy.changes"' EXIT
cp "$name.image" "$copy.image"
cp "$name.changes" "$copy.changes"
"$vm" --headless "$copy.image" --no-default-preferences eval --save "ORTRestartCheck prepare"
"$vm" --headless "$copy.image" --no-default-preferences eval "ORTRestartCheck verify"
