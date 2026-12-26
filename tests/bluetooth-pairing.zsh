#!/bin/zsh
# Deterministic tests only: no scanning, pairing, UI actions or device changes.
set -euo pipefail
root=${0:A:h:h}
mkdir -p "$root/.compiled/bluetooth-tests"
xcrun swiftc "$root/swift/bluetooth/Support.swift" "$root/tests/bluetooth-pairing.swift" -o "$root/.compiled/bluetooth-tests/state-tests"
"$root/.compiled/bluetooth-tests/state-tests"
for file in _logi-pairing mouse-pairing keyboard-pairing; do
    zsh -n "$root/shell/macos/$file.sh"
done
"$root/shell/macos/mouse-pairing.sh" --help > /dev/null
"$root/shell/macos/keyboard-pairing.sh" --help > /dev/null
for args in '--timeout 0' '--timeout nope' '--timeout nan' '--pair-timeout 301' '--unknown'; do
    rc=0
    "$root/shell/macos/mouse-pairing.sh" ${=args} > /dev/null 2>&1 || rc=$?
    [[ "$rc" == 2 ]] || { print -u2 -- "FAIL: $args returned $rc, expected 2"; exit 1; }
done
# Hold the launcher's exact advisory lock, then verify a second call refuses.
zmodload zsh/system
zsystem flock -t 0 -f lock_fd "$root/.compiled/bluetooth/run.lock"
rc=0
"$root/shell/macos/mouse-pairing.sh" --help > /dev/null 2>&1 || rc=$?
[[ "$rc" == 8 ]] || { print -u2 -- "FAIL: concurrent launcher returned $rc, expected 8"; exit 1; }
print -- 'PASS: launcher syntax, help, invalid arguments and concurrency lock.'
