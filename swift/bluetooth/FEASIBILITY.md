# Logitech BLE pairing: feasibility and implementation results

## Current result: mouse automatic approval verified; keyboard pending

The user approved automating the connection-request dialog. A Swift Accessibility probe found Apple's `com.apple.BluetoothUIServer` with:

```text
AXTitle=Connection Request from: Logi M196
AXButton / AXTitle=Connect
AXButton / AXTitle=Cancel
AXStaticText / AXValue=Logi M196
```

A narrowly scoped Accessibility action returned:

```text
AXPress Connect for exact Logi M196 dialog -> 0
```

An independent process subsequently reported the new mouse record as `paired=true connected=true`. The old disconnected record remained. A read-only IORegistry query confirmed a `Bluetooth Low Energy` HID with the matching new address, matching CoreBluetooth `PhysicalDeviceUniqueID`, and `DeviceOpenedByEventSystem=1`. The connection persisted after the temporary probe exited.

### Production files

- `shell/macos/mouse-pairing.sh`
- `shell/macos/keyboard-pairing.sh`
- `shell/macos/_logi-pairing.sh` — shared build/cache/locking launcher
- `swift/bluetooth/{Support,Consent,main}.swift` — one shared helper
- `tests/bluetooth-pairing.{swift,zsh}` — deterministic tests, no device actions

See [README.md](README.md) for usage, permissions, other-Mac install instructions and exit codes. No software was installed. No unpairing/forgetting was attempted. No files were copied to house.

### Real mouse tests on the M4

```sh
shell/macos/mouse-pairing.sh
```

Exit **0**:

```text
[0.2s] [done] Logi M196 is already paired and connected here (system_profiler + bond + active HID verified). No changes.
```

With an explicit instruction to leave the pairing button alone:

```sh
shell/macos/mouse-pairing.sh --pair --timeout 5
```

Exit **4**:

```text
[0.3s] [scan] Hold the M196 underside pairing button ~3 s NOW, until the LED blinks. Waiting up to 5 s for Logi M196. Keep your trackpad handy.
[5.8s] ERROR: Discovery timed out: no unambiguous Logi M196 advertiser. Hold its pairing button ~3 s after starting the command; nothing was unpaired.
```

Fresh pairing, after explicitly requesting the physical button press and instructing the user not to click Connect:

```sh
shell/macos/mouse-pairing.sh --pair
```

Exit **0**, followed by another successful no-op:

```text
[57.8s] [scan] Found Logi M196; checking for another same-name advertiser for 1 s.
[59.3s] [pair/connect] Requesting Logi M196; pairing/verification limit 45 s.
[59.5s] [connect] BLE link established; this is NOT yet pairing success. Discovering services and verifying HID/bond.
[59.9s] [verify] profiler-connected=1, connected-bonds=0, selected-HID=false
[60.8s] [consent] AXPress Connect succeeded for Logi M196.
[61.4s] [verify] profiler-connected=1, connected-bonds=1, selected-HID=true
[61.4s] [verify] Bond + system_profiler + selected system HID agree. Releasing this tool's BLE connection and checking persistence.
[63.9s] [done] Logi M196 is paired and connected to THIS Mac; active HID persists after this tool releases its connection.
```

These timings include waiting for the user: the actual connect request to final persistent verification took **4.6 seconds** in this run. The polling samples do not measure the exact bond-completion instant. Old local mouse records did not block this fresh pairing. This is not a test of transferring back from house with a stale M4 bond.

### Keyboard result, separately

Only after the mouse passed, the K250 wrapper was added and the same helper was tested with:

```sh
shell/macos/keyboard-pairing.sh --timeout 90 --pair-timeout 60
```

Exit **4**:

```text
[0.3s] [scan] Hold the K250 top pairing button ~3 s NOW, until the LED blinks. Waiting up to 90 s for Logi K250. Keep your trackpad handy.
[90.8s] ERROR: Discovery timed out: no unambiguous Logi K250 advertiser. Hold its pairing button ~3 s after starting the command; nothing was unpaired.
```

House's subsequent `system_profiler` snapshot still showed `Logi K250` connected there. The M4's `--doctor` reported it not verified paired+connected. No keyboard advertisement was selected and no keyboard connection or UI action was attempted. Keyboard fresh pairing, consent handling, possible passcode behavior and connected no-op remain **unverified**. The mouse remained connected on the M4.

### Deterministic test output

```sh
tests/bluetooth-pairing.zsh
```

```text
PASS: 24 Bluetooth state/matching/consent checks (synthetic; not hardware tests).
PASS: launcher syntax, help, invalid arguments and concurrency lock.
```

### Still not established

- The hardware's full pairing-window duration (see initial observation below).
- Other-Mac pairing behavior: house was accessed for read-only state and compiler availability, not pairing. Sources are not deployed there.
- A stale bond that actually blocks re-pairing, or any unpair/connect/disconnect primitive in IOBluetooth/blueutil. `IOBluetoothDevicePair.start()` still has not been exercised.
- Production `--manual` fresh pairing, non-English/changed dialog layouts, or logged-out operation. Logged-out operation is intentionally rejected.

## Initial checkpoint (historical; superseded above)

**At this point, unattended pairing was not proven and no production pairing scripts had been created.**

Tested on the M4 MacBook Air, macOS **27.3.1 (26C91)**, with the built-in Swift compiler and public IOBluetooth/CoreBluetooth frameworks. `house` is the M1 MacBook Air running macOS **26.7.3 (25G342)**. Both had a logged-in console user and Bluetooth enabled. System Settings was not open on the M4.

No dependencies were installed. No unpairing, Bluetooth preference edits, daemon restarts, TCC database access, or UI automation was performed.

Local raw evidence and temporary probe source are saved in the git-ignored directory `.compiled/logi-bluetooth-feasibility/`. Some snapshots include unrelated paired-device identifiers; they are intentionally not committed here.

## Tests and exact output excerpts

The temporary executable was compiled with:

```sh
xcrun swiftc /tmp/logi-bt-spike.RWRk7v/probe.swift -o /tmp/logi-bt-spike.RWRk7v/probe
```

These `/tmp` paths describe this experiment, not installation paths. To rebuild the saved probe, compile `.compiled/logi-bluetooth-feasibility/probe.swift` into that same ignored directory instead.

### Controller, paired list, Bluetooth permission

```sh
/tmp/logi-bt-spike.RWRk7v/probe status 20
```

```text
[0.03s] CoreBluetooth authorization=0 (0=undetermined,1=restricted,2=denied,3=allowed)
[2.91s] controller power=1 name=m4air
[2.97s] CoreBluetooth state=5 authorization=3
```

IOBluetooth returned the existing paired-device list. Neither Logitech device was initially paired on the M4. `system_profiler SPBluetoothDataType -json`, run over `ssh house`, initially showed both `Logi M196` and `Logi K250` connected there.

Bluetooth authorization was allowed by the end of the status test. If denied in another terminal/session: System Settings → Privacy & Security → Bluetooth → enable the terminal application hosting the command (iTerm2 here). This is one-time permission setup, not a device-pairing workflow.

### IOBluetooth inquiry with its LE option, alongside CoreBluetooth discovery

After explicitly prompting the user to hold the M196's underside pairing button for about 3 seconds, with a 90-second test timeout:

```sh
/tmp/logi-bt-spike.RWRk7v/probe pair 90 le 'Logi M196'
```

```text
[0.13s] IOBluetooth inquiry kind=le start -> 0 (0x00000000)
[15.20s] CoreBluetooth discovered name=Logi M196 uuid=26E10DFE-27BF-3735-4EED-B085A2BDE916 RSSI=-34 services=(
    "Human Interface Device"
)
[90.11s] timeout after 90.0s; CoreBluetooth unique discoveries=71
[90.11s] IOBluetooth inquiry complete error=0 (0x00000000) aborted=true count=2
[90.11s] inquiry.stop -> 0 (0x00000000)
```

Exit **124**. IOBluetooth found other devices but not the mouse. Consequently, this command **never reached `IOBluetoothDevicePair.start()`**. Its name (`pair`) must not be interpreted as an actual pairing attempt. CoreBluetooth repeatedly saw the mouse; the M4 profiler still did not list it afterward. House showed the mouse disconnected and keyboard still connected.

The recorded UUID is diagnostic output only, not a configured identity. Matching was by the exact advertised name.

### CoreBluetooth connection and service discovery

Without another requested button press:

```sh
/tmp/logi-bt-spike.RWRk7v/probe cb-connect 25 le 'Logi M196'
```

```text
[0.20s] CoreBluetooth connect by exact name, no special options
[0.54s] CoreBluetooth didConnect; discovering services (this alone is NOT pairing success)
[1.20s] services error=nil UUIDs=["180A", "180F"]
[1.20s] characteristics service=Device Information error=nil UUIDs=["2A50"]
[1.25s] characteristics service=Battery error=nil UUIDs=["2A19"]
[1.31s] read characteristic=PnP ID error=nil bytes=7
[1.38s] read characteristic=Battery Level error=nil bytes=1
[25.16s] timeout after 25.0s; CoreBluetooth unique discoveries=1
```

Exit **124**, because this diagnostic probe intentionally kept observing until its deadline; it has no production verification/success exit logic for this mode.

**The user reported clicking Connect in the dialog that appeared and confirmed the mouse then worked on the M4.** Thus this was an interactive pairing, not proof that the native call completes pairing without UI consent. The exact time of the click was not instrumented.

A subsequent fresh process reported:

```text
[0.09s] paired-list name=Logi M196 address=d1-01-12-10-cb-d4 paired=true connected=true
```

`system_profiler SPBluetoothDataType -json` listed `Logi M196` under `device_connected`, with:

```text
"device_minorType" : "Mouse"
"device_services" : "0x400020 < HID BLE >"
```

It remained paired and connected after the probe exited. IORegistry also showed the physical `Logi M196` Bluetooth Low Energy HID device, with `DeviceOpenedByEventSystem = Yes`.

The address differed from house's initial record. Future code must not assume either address or persist a UUID as a cross-host identity.

## What was not established at the initial checkpoint

- Direct `IOBluetoothDevicePair` behavior: not reached in the inquiry experiment; neither success nor failure is established.
- Headless fresh pairing, headless re-pairing, or handling the system consent dialog automatically.
- Whether a stale local bond blocks a return trip. There was no M4 mouse bond initially.
- Actual pairing-window duration. Advertising was observed from 15.20 through 89.82 seconds of the first test (at least 74.62 seconds), and the later connection test still discovered it. These observations do not establish when the hardware's window expires.
- `blueutil` behavior: not installed or executed. Its `--pair`, `--unpair`, `--connect`, `--disconnect`, `--paired`, `--info`, and `--inquiry` were not tested.
- IOBluetooth connect/disconnect/unpair behavior: not executed. No reason to introduce unpairing on the happy path.
- A real no-action discovery timeout: the timeout above occurred despite the mouse advertising, because the pairing branch used IOBluetooth inquiry.
- Production connected no-op, fresh-pair success, or failure exit codes.
- Mouse transfer back to house; SSH visibility is verified, but no remote pairing tool has been deployed.
- Keyboard pairing: not attempted; its existing bond was left untouched.

## Decision at the initial checkpoint

Do not ship a script that labels `CBCentralManager.didConnect` as successful HID pairing. A production command must verify a bond and connection independently, including `system_profiler`, and return success only after that verification.

A remaining native experiment is `IOBluetoothDevicePair` itself. If that cannot handle this device without a consent click, the smallest dependency-free fallback is CoreBluetooth discovery/connection plus narrowly scoped UI automation of the **system pairing dialog**, rather than navigating the Bluetooth Settings pane. That fallback required user approval before implementation. The user subsequently approved it, and the direct Accessibility implementation described above succeeded. No AppleScript Automation permission was needed.
