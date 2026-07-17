#!/bin/sh

SCRIPT_DIR="$(CDPATH= cd "$(dirname "$0")" && pwd)"
DIR="$SCRIPT_DIR/test-compiler-out"
LINKAGE="$SCRIPT_DIR/test-compiler-helpers/stack_alignment_check_osx.s"

if [ ! -f "$LINKAGE" ]; then
    echo "Missing linkage file: $LINKAGE"
    exit 1
fi

for file in "$DIR"/*.s; do
    [ -e "$file" ] || continue

    exe="${file%.s}"
    out="${file%.s}.txt"
    name="$(basename "$file")"

    # Link the helper whenever the generated assembly calls its functions.
    if grep -Eq 'call[[:space:]]+_(even|odd)_arguments' "$file"; then
        if ! clang -arch x86_64 "$file" "$LINKAGE" -o "$exe"; then
            echo "$name - linkage failed"
            continue
        fi
    else
        if ! clang -arch x86_64 "$file" -o "$exe"; then
            echo "$name - linkage failed"
            continue
        fi
    fi

    "$exe" >"$out" 2>&1
    result=$?

    echo "$name - $result"
done