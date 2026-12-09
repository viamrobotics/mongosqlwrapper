#!/usr/bin/env bash
# Fails unless Go accepts each archive from a cgo package, using Go's own check (go build on a
# copy of scripts/check-go-linkable/). Works for any target on any host. Needs Go 1.26.11+ and
# a C compiler.
#
# Usage: check-go-linkable.sh [--expect-reject] <archive>...
#   --expect-reject: pass only if Go refuses each archive for an LTO section.
set -euo pipefail

usage() {
    echo "usage: $0 [--expect-reject] <path/to/libmongosqlwrapper.a>..." >&2
    exit 2
}

expect=accept
if [ "${1:-}" = "--expect-reject" ]; then
    expect=reject
    shift
fi
[ "$#" -ge 1 ] || usage

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
cp "$SCRIPT_DIR"/check-go-linkable/* "$WORK/"
mkdir "$WORK/lib"

# go.mod asks for 1.26.11, so an older Go fails here unless it can fetch a newer toolchain.
# (go env alone doesn't check go.mod; go list -m does.)
if ! gover=$(cd "$WORK" && go list -m >/dev/null && go env GOVERSION); then
    echo "error: need Go 1.26.11+ (see above)" >&2
    exit 1
fi
echo "Checking with $gover"
failed=0
n=0
for archive in "$@"; do
    n=$((n + 1))
    if [ ! -f "$archive" ]; then
        echo "FAIL: $archive: no such file" >&2
        failed=1
        continue
    fi
    cp "$archive" "$WORK/lib/libmongosqlwrapper.a"

    # Fresh cache per archive: the check isn't part of Go's cache key, so a hit could skip it.
    if output=$(cd "$WORK" && GOCACHE="$WORK/cache-$n" CGO_ENABLED=1 go build ./... 2>&1); then
        if [ "$expect" = accept ]; then
            echo "OK: cmd/go accepts $archive"
        else
            echo "FAIL: cmd/go accepted $archive, but it was expected to be refused for an LTO section." >&2
            echo "      Either the check is no longer running, or the archive has no bitcode to strip." >&2
            failed=1
        fi
    else
        if [ "$expect" = reject ] && grep -q 'disallowed .*LTO' <<<"$output"; then
            echo "OK: cmd/go refuses $archive: $(grep -m1 'disallowed' <<<"$output")"
        else
            echo "FAIL: $archive:" >&2
            echo "$output" >&2
            failed=1
        fi
    fi
done
exit "$failed"
