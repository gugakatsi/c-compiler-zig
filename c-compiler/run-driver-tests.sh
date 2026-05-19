#!/bin/sh

DIR="./test-compiler-out"

for file in "$DIR"/*.s; do
    [ -e "$file" ] || continue

    exe="${file%.s}"
    out="${file%.s}.txt"

    clang "$file" -o "$exe"

    "$exe" > "$out"
    result=$?

    echo "$(basename "$file") - $result"
done