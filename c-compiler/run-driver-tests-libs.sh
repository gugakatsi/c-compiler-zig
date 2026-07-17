#!/bin/sh

SCRIPT_DIR="$(CDPATH= cd "$(dirname "$0")" && pwd)"

DIR="$SCRIPT_DIR/test-compiler-out"
TEST_ROOT="$SCRIPT_DIR/../writing-a-c-compiler-tests/tests/chapter_9/valid"
LIB_DIR="$TEST_ROOT/libraries"
STACK_HELPER="$SCRIPT_DIR/test-compiler-helpers/stack_alignment_check_osx.s"

for file in "$DIR"/*.s; do
    [ -e "$file" ] || continue

    exe="${file%.s}"
    out="${file%.s}.txt"
    name="$(basename "$file")"
    header="$(sed -n '1p' "$file")"
    linkage=""

    # Library clients such as addition_client.c require addition.c.
    case "$header" in
        *"/libraries/"*"_client.c")
            source_name="$(basename "$header")"
            library_name="${source_name%_client.c}.c"
            linkage="$LIB_DIR/$library_name"
            ;;
    esac

    # The stack-alignment test uses an assembly helper.
    if grep -Eq 'call[[:space:]]+_(even|odd)_arguments' "$file"; then
        linkage="$STACK_HELPER"
    fi

    if [ -n "$linkage" ]; then
        if [ ! -f "$linkage" ]; then
            echo "$name - missing linkage: $linkage"
            continue
        fi

        if ! clang -arch x86_64 "$file" "$linkage" -o "$exe"; then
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