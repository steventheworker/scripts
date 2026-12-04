#!/bin/sh
# Thin wrapper: compile the Swift source once, then run the binary.
set -e
cd "$(dirname "$0")"
if [ ! -x ./restore-clamshell ] || [ ./restore-clamshell.swift -nt ./restore-clamshell ]; then
    xcrun swiftc -O restore-clamshell.swift -o restore-clamshell
fi
exec ./restore-clamshell "$@"
