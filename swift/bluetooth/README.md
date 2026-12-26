# Logitech single-host Bluetooth pairing

Run on the **destination Mac**, while logged in and unlocked:

```zsh
~/scripts/shell/macos/mouse-pairing.sh
~/scripts/shell/macos/keyboard-pairing.sh
```

**Mouse: verified end to end on the M4 Air (macOS 27.3.1).**
**Keyboard: implemented with the shared helper, but successful pairing is not yet verified.** Its 90-second test timed out; the K250 remained connected to house. See [FEASIBILITY.md](FEASIBILITY.md) for exact results and limitations.

## What happens

1. Already paired, connected and active as a system HID here → exit `0`, without changing anything.
2. Otherwise, start a CoreBluetooth scan and explicitly prompt you to hold the device's pairing button for about 3 seconds, until blinking. Default discovery limit: **60 seconds**.
3. Select the exact advertised name (`Logi M196` or `Logi K250`), check briefly for another same-name advertiser, then request a BLE connection.
4. If Accessibility is allowed, press **Connect** only in Apple's `BluetoothUIServer` window with the exact title `Connection Request from: <device name>`, an independent exact device label, and the expected Connect/Cancel buttons. No coordinate clicks, typing, Settings navigation, or clicks on unrelated dialogs.
5. Verify **all three**: a connected local bond, `system_profiler`'s connected entry, and an active system HID whose address and peripheral UUID match the selected device. Release this tool's own GATT connection, then verify that the system HID connection persists. Only then exit `0`.

Pairing/verification has a separate **45-second limit**. Every stage is bounded; a final watchdog also covers unexpectedly stuck framework calls. A `didConnect` callback alone is never considered successful pairing.

If automatic approval is unavailable or the dialog layout/language differs, the script explains the limitation and gives you the remaining time to click Connect manually. If a keyboard passcode appears, type the displayed code on the **K250**, then Return. Passcodes are not guessed or automatically typed.

## Dependencies and one-time permissions

- macOS, its built-in zsh and frameworks, and an **existing Apple Swift compiler** (Xcode or Command Line Tools). Both Macs already had a compiler during this investigation.
- No Homebrew package, `blueutil`, Python, AppleScript, background daemon or third-party library.
- The launcher builds one local helper into `.compiled/bluetooth/`, caching by OS build/architecture and source modification times. **Copy source, not the binary**, between different macOS releases.
- Bluetooth: allow the terminal/host app when macOS prompts. If denied: **System Settings → Privacy & Security → Bluetooth** → enable the app named by macOS (iTerm2 in this local session).
- Optional automatic Connect approval: **System Settings → Privacy & Security → Accessibility** → enable the terminal/host app. Accessibility was already granted for this session. Direct Accessibility API calls are used, so AppleScript Automation permission is not needed.
- Permissions can be attributed differently under SSH. First run locally in the other Mac's terminal; do not assume an SSH process inherits iTerm2's permissions.

Permission setup may need a one-time manual Settings visit. Device pairing itself does not navigate Settings. The script never edits Bluetooth preferences or TCC databases, restarts `bluetoothd`, runs `sudo`, or installs anything.

## Options

```zsh
# Read-only state/session/permission diagnostics; no scan or connection attempt:
~/scripts/shell/macos/mouse-pairing.sh --doctor

# Give yourself more time to press the button:
~/scripts/shell/macos/mouse-pairing.sh --timeout 120 --pair-timeout 60

# Bypass the already-connected no-op and wait for advertising (useful for testing):
~/scripts/shell/macos/mouse-pairing.sh --pair

# Explicitly leave Connect to you:
~/scripts/shell/macos/mouse-pairing.sh --manual
```

Timeout values must be 1–300 seconds. `--pair` does **not** forget or disconnect an existing device; it only bypasses the no-op. If the connected device does not advertise and you do nothing, it times out. `--help` lists options and exit codes.

| Exit | Meaning |
|---|---|
| 0 | Verified success/no-op; or successful `--doctor`/`--help` execution |
| 2 | Invalid arguments |
| 3 | Console session, permission, Bluetooth power or initialization problem |
| 4 | Discovery timeout |
| 5 | Ambiguous same-name devices; no guessing |
| 6 | Connection/pairing failure or pairing/verification deadline expired |
| 7 | Profiler/HID verification or other runtime error |
| 8 | Another pairing command holds this checkout's lock |
| 69 | Swift compiler unavailable; nothing installed |
| 124 | Overall watchdog expired |
| 130 | Interrupted |

Compiler failures also propagate a nonzero compiler exit status.

## Copy to the other Mac

No files were deployed to house during these tests; SSH was used for read-only state checks. To install identical source there, from this checkout:

```zsh
cd ~/scripts
rsync -avR -- \
  shell/macos/_logi-pairing.sh \
  shell/macos/mouse-pairing.sh \
  shell/macos/keyboard-pairing.sh \
  swift/bluetooth/ \
  'house:~/scripts/'
```

Review any existing destination versions before overwriting them. On house, log in, open its terminal and run:

```zsh
~/scripts/shell/macos/mouse-pairing.sh --doctor
~/scripts/shell/macos/mouse-pairing.sh
```

The first run compiles with **that Mac's** toolchain. No hostnames, home-directory paths, MAC addresses or peripheral UUIDs are embedded in executable source. Both wrappers resolve the helper relative to their own location, so the same files work on either Mac.

## Mental model and limitations

- These peripherals are single-host. This command is **not Easy-Switch**: run it on the destination Mac and physically enter pairing mode when asked. Merely moving the mouse or tapping Ctrl does not enter pairing mode.
- Keep the destination Mac's trackpad and built-in keyboard available. This is an interactive logged-in-session workflow, not a login-window or unattended SSH solution.
- Re-pairing the mouse produced a different address and UUID and left old saved entries. The command ignores disconnected historical records instead of deleting them. Actual live advertisers are matched by name; the chosen identity is used only for that invocation's verification.
- No unpair/forget operation exists on the happy path. Re-pairing on the M4 succeeded with old local records still present. A full return trip through house, and behavior when a stale bond truly blocks pairing, remain untested. If blocked, the command reports failure and leaves bonds intact rather than invoking an untested removal API.
- The hardware pairing-window maximum is **not measured**. Initial advertising was observed continuously across at least 74.62 seconds; the script's timeouts are software limits, not a claim about the device's window.
- Auto-approval supports the observed **English** macOS BluetoothUIServer connection-request dialog. Other layouts/languages fall back to a manual click.
- The helper's session check does not create or unlock a GUI login. Another app, notification or keyboard numeric-code request is never broadly auto-approved.
- Two same-name devices advertising within the one-second selection window are rejected. Name matching is not a cryptographic device identity and cannot disambiguate a second device that starts advertising only later.

## Tests

```zsh
~/scripts/tests/bluetooth-pairing.zsh
```

These deterministic tests do **not** touch Bluetooth devices: they cover profiler parsing, stale records, cross-identity false positives, HID/bond verification, exact consent scope, invalid arguments and launcher locking.

Real M4 mouse tests separately verified connected no-op, a no-action discovery timeout, automatic Connect approval, fresh pairing with old records retained, and persistence after the tool released its own connection. The K250 has only the real discovery-timeout test so far. The initial manual-click path worked in the feasibility probe; production `--manual` has not separately had a fresh-pair hardware test.
