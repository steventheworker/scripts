#!/bin/zsh
# Shared launcher. Compiles Apple's frameworks only; never installs dependencies.
set -euo pipefail

root=${0:A:h:h:h}

if (( $# == 0 )); then
    choice=$(/usr/bin/osascript -e 'button returned of (display dialog "Which Logitech device do you want to pair?" buttons {"Cancel", "Keyboard", "Mouse"} default button "Mouse")') || exit 0
    case "$choice" in
        Mouse) set -- mouse ;;
        Keyboard) set -- keyboard ;;
        Cancel) exit 0 ;;
        *) print -u2 -- "Unexpected device choice: $choice"; exit 2 ;;
    esac
fi

source_dir="$root/swift/bluetooth"
cache="$root/.compiled/bluetooth"
# Do not reuse a copied binary built against another Mac's OS/architecture.
platform="$(/usr/bin/uname -m)-$(/usr/bin/sw_vers -buildVersion)"
binary="$cache/logi-pairing-$platform"

mkdir -p "$cache"
# One mouse/keyboard operation (including builds) at a time in this checkout.
# zsh/system ships with macOS. The lock is released even on interruption.
zmodload zsh/system
: >> "$cache/run.lock"
if ! zsystem flock -t 0 -f lock_fd "$cache/run.lock"; then
    print -u2 -- 'Another Logitech pairing command is running; wait for it to finish.'
    exit 8
fi

sources=("$source_dir/Support.swift" "$source_dir/Consent.swift" "$source_dir/main.swift")
rebuild=0
[[ -x "$binary" ]] || rebuild=1
for source_file in "${sources[@]}"; do
    [[ -f "$source_file" ]] || { print -u2 -- "Missing source: $source_file"; exit 7; }
    [[ "$source_file" -nt "$binary" ]] && rebuild=1
done
if (( rebuild )); then
    if ! /usr/bin/xcrun --find swiftc >/dev/null 2>&1; then
        print -u2 -- 'Swift compiler unavailable. Install Apple Command Line Tools with your consent, or copy a compatible prebuilt helper. Nothing was installed.'
        exit 69
    fi
    print -- '[build] Compiling the local Swift Bluetooth helper (first run or changed source).'
    temporary="$cache/logi-pairing.build.$$"
    trap 'rm -f -- "$temporary"' EXIT
    /usr/bin/xcrun swiftc -swift-version 5 -O "${sources[@]}" -o "$temporary"
    mv -f -- "$temporary" "$binary"
fi
# Keep the shell alive to hold its advisory lock throughout the helper's run.
"$binary" "$@"
