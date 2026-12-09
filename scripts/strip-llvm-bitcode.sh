#!/usr/bin/env bash
# Strips the LLVM bitcode Rust's std objects embed, which Go 1.26.11+ refuses to link
# (GO-2026-6853). Edits archives in place; safe to rerun.
#
# Only embedded bitcode is removed. Other LTO sections may be an object's only code, so if
# one shows up we want check-go-linkable.sh to fail rather than strip it.
#
# Usage: strip-llvm-bitcode.sh <archive>...
# llvm-objcopy: $LLVM_OBJCOPY, else rustup's llvm-tools, else PATH.
set -euo pipefail

# ELF and Mach-O names; ones that don't exist are ignored.
SECTIONS=(.llvmbc .llvmcmd "__LLVM,__bitcode" "__LLVM,__cmdline")

usage() {
    echo "usage: $0 <path/to/libmongosqlwrapper.a>..." >&2
    exit 2
}

find_llvm_objcopy() {
    if [ -n "${LLVM_OBJCOPY:-}" ]; then
        echo "$LLVM_OBJCOPY"
        return
    fi
    if command -v rustc >/dev/null; then
        local host bundled
        host=$(rustc -vV | sed -n 's/^host: //p')
        bundled="$(rustc --print sysroot)/lib/rustlib/${host}/bin/llvm-objcopy"
        if [ -x "$bundled" ]; then
            echo "$bundled"
            return
        fi
    fi
    if command -v llvm-objcopy; then
        return
    fi
    echo "error: llvm-objcopy not found: run 'rustup component add llvm-tools' or set LLVM_OBJCOPY" >&2
    return 1
}

[ "$#" -ge 1 ] || usage
for archive in "$@"; do
    if [ ! -f "$archive" ]; then
        echo "error: $archive: no such file" >&2
        exit 1
    fi
done

OBJCOPY=$(find_llvm_objcopy)
ARGS=()
for s in "${SECTIONS[@]}"; do
    ARGS+=("--remove-section=$s")
done

for archive in "$@"; do
    before=$(wc -c <"$archive")
    "$OBJCOPY" "${ARGS[@]}" "$archive"
    after=$(wc -c <"$archive")
    if [ "$after" -lt "$before" ]; then
        echo "Stripped LLVM bitcode from $archive: $((before)) -> $((after)) bytes"
    else
        echo "warning: $archive didn't shrink ($((before)) -> $((after)) bytes): already stripped, or no bitcode under the names we know" >&2
    fi
done
