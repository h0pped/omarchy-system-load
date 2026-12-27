#!/bin/sh
# sampler.sh LIMITS...: builds sampler.c and becomes it.
#
# It is built anew at each start, which takes a blink, and deleted before it
# runs. So there is never a build lying around that could be out of date or
# swapped for something else, and without a good build nothing runs at all.
set -eu
source=${0%/*}/sampler.c
dir=$(mktemp -d "${XDG_RUNTIME_DIR:?}/h0pped.system-load.XXXXXXXXXX")
trap 'rm -rf "$dir"' EXIT
trap 'exit 1' HUP INT TERM
cc -O1 -o "$dir/sampler" "$source" -lm
exec 3<"$dir/sampler"
rm -rf "$dir"
exec /proc/self/fd/3 "$@"
