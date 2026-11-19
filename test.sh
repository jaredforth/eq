#!/bin/sh
# Compiles the pure logic (Eq/Filter.swift) with tools/test/main.swift and runs it.
set -e
cd "$(dirname "$0")"
t=$(mktemp -d)
swiftc -O Eq/Filter.swift tools/test/main.swift -o "$t/test"
"$t/test"; rm -rf "$t"
