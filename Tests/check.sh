#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
workspace=$(mktemp -d)
trap 'rm -f "$workspace/checks"; rmdir "$workspace"' EXIT
sources=()
for source in Sources/*.swift; do
    if [[ "$source" != Sources/LiZhang.swift ]]; then sources+=("$source"); fi
done
xcrun swiftc -parse-as-library -swift-version 5 -target "$(uname -m)-apple-macosx14.0" "${sources[@]}" Tests/Checks.swift -o "$workspace/checks"
"$workspace/checks" "$@"
