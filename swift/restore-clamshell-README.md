# restore-clamshell

A small, manually invoked utility that returns an Apple-silicon MacBook to
genuine clamshell mode after an Apple Screen Sharing **High Performance**
session leaves the built-in panel active, even though the lid stayed closed and
the external monitor remained primary.

Tested on: **MacBook Air (M1), macOS 26.7.1 (build 25G241)**, external monitor
connected over HDMI, lid closed, charger connected.

```
./restore-clamshell.sh          # build (first run) and fix
./restore-clamshell --status    # show display topology and panel state
./restore-clamshell --enable    # escape hatch: bring the built-in panel back
```

---

## 1. What macOS was actually doing

The broken state was captured before any change was made:

```
$ ./restore-clamshell --status
CGMainDisplayID = 2   online displays = 2
  id=2   external active   online  MAIN  1920x1080@60Hz px=1920x1080  vendor=2137 model=66 serial=1
  id=1   BUILT-IN active   online        1440x900@60Hz px=2880x1800  vendor=1552 model=41029 serial=4251086178
active: 2, 1
built-in display: id 1
```

And the matching IOKit state for the two panels:

```
AppleCLCD2 (built-in, IONameMatched = disp0,t8103)
    BLMPowergateEnable       = Yes
    IOMFBBrightnessLevel     = 0
AppleCLCD2 (external, IONameMatched = dispext0,t8103)
    ProductName              = NS-24E730A12
    IOMFBBrightnessLevel     = 65536
```

This separates the concepts the task asked about:

| Concept | How macOS represents it | Observed here |
|---|---|---|
| Connection | `CGDisplayIsOnline` / `CGGetOnlineDisplayList` | built-in **online** |
| Active in arrangement | `CGDisplayIsActive` / `CGGetActiveDisplayList` | built-in **active** |
| Primary | `CGDisplayIsMain` / `CGMainDisplayID` | external (id 2) is main |
| Mirroring | `CGDisplayIsInMirrorSet` | off for both |
| Panel/backlight power | IOKit `IOMFBBrightnessLevel`, `IdleState`, `BLMPowergateEnable` | built-in level 0 |
| Clamshell / lid | `AppleClamshellState = Yes`, `AppleClamshellCausesSleep = No` | lid closed, no sleep |

So the problem is **topology, not brightness**: the built-in panel is a live,
independently arrangeable display (`1440x900@60`, 2880x1800 backing) while the
external stays main. Its backlight value happens to be stuck at `0`, which is a
separate artifact of the same Screen Sharing teardown.

Root cause (well documented by the harmaline project): High Performance Screen
Sharing creates a `CGVirtualDisplay`, moves windows onto it, and blanks the
physical panel by writing `IOMFBBrightnessLevel = 0`. On disconnect,
`screensharingd` normally tears the virtual display down and restores the
hardware. The restore is unreliable: the backlight is left at 0 and the display
topology comes back **including** the built-in panel. Since the arrangement
change is what makes the panel active again, brightness manipulation alone
cannot fix it.

---

## 2. Approaches investigated

### 2.1 Public APIs (CoreGraphics / IOKit)

Public CoreGraphics can *enumerate* and *configure* displays, but it cannot
deactivate one individual display while keeping another:

| Public API | Result |
|---|---|
| `CGGetOnlineDisplayList`, `CGGetActiveDisplayList`, `CGDisplayIsBuiltin`, `CGDisplayIsActive`, `CGDisplayIsMain`, `CGDisplayIsInMirrorSet` | Excellent for detection and diagnostics — used by this tool. |
| `CGDisplaySetDisplayMode` | There is no "off" mode. A tiny mode leaves the display active. |
| `CGConfigureDisplayMirrorOfDisplay` | Mirroring, not disabling; would disturb the external. |
| `CGDisplayCapture` / `CGDisplayCaptureWithOptions` | Exclusive drawing for games; requires elevated privilege for the main display, leaves the display in the arrangement, and captures rather than disables. |
| `CGSetDisplayTransferByFormula` / gamma tables | Makes the panel black but still active and driven. Explicitly not the goal. |
| `pmset displaysleepnow` | Sleeps **all** displays, including the external. Unacceptable. |

**Conclusion:** no public API genuinely removes a single display from the active
arrangement. `CGDisplaySetActive` does not exist as a public symbol.

### 2.2 Existing utilities

* **harmaline** (`kageroumado/harmaline`) — solves the *opposite* half of this
  bug: it detects Screen Sharing ending and restores `IOMFBBrightnessLevel`
  plus `corebrightnessd` after the panel is left **black**. It does not remove
  the built-in display from the arrangement, so it does not fix an
  illuminated/active panel. Its `REFERENCE.md` is the best public write-up of the
  High Performance Screen Sharing teardown.
* **displayplacer** (`jakehilborn/displayplacer`) — sets a display's
  `enabled` flag via the private `CGSConfigureDisplayEnabled` inside a
  `CGBeginDisplayConfiguration`/`CGCompleteDisplayConfiguration` transaction.
  Its own comment notes the display leaves macOS, not just goes black.
* **InternalDisplayOff** (`RonaldPark89/InternalDisplayOff`) — same private API,
  plus caching of the built-in display id (needed because a disabled display
  disappears from `CGGetOnlineDisplayList`, which we confirmed).
* **SimpleDisplay** — same private API, explicitly documented as such.
* **Clamless** (`TCXM/clamless`) — the closest prior art. It combines
  `SLSConfigureDisplayEnabled` (arrangement removal) with
  `IOMobileFramebufferRequestPowerChange` (physical panel power). This two-layer
  approach is what `restore-clamshell` adopts.

All of these converge on the same private CoreGraphics/SkyLight call, which
confirms there is no supported public replacement.

### 2.3 Private APIs chosen

Both are resolved with `dlsym` at runtime, so there is no link-time dependency
and no entitlement/signing requirement:

1. **WindowServer layout** — `SkyLight.framework`
   ```c
   CGError SLSConfigureDisplayEnabled(CGDisplayConfigRef cfg,
                                      CGDirectDisplayID display,
                                      bool enabled);
   ```
   called between `CGBeginDisplayConfiguration(&cfg)` and
   `CGCompleteDisplayConfiguration(cfg, kCGConfigureForSession)`.
   `kCGConfigureForSession` deliberately keeps the change session-scoped, so
   no persistent system configuration is written.

2. **Panel power** — `IOMobileFramebuffer.framework`
   ```c
   kern_return_t IOMobileFramebufferOpen(io_service_t service, task_port_t task,
                                         unsigned int type, IOMobileFramebufferRef *fb);
   kern_return_t IOMobileFramebufferRequestPowerChange(IOMobileFramebufferRef fb, uint32_t value);
   ```
   `value = 0` powers the panel off, `1` powers it on. The built-in panel is the
   `IOMobileFramebuffer` service whose `IONameMatched` starts with `disp0`
   (`dispext0` is the external output).

Optionally clearing mirroring (as Clamless does) was **not** added, because the
observed state had `Mirror: Off` and touching mirroring risks disturbing the
external display. Documented below as a limitation.

---

## 3. How the utility works

Order of operations for the default `restore-clamshell`:

1. Enumerate online displays and find displays where `CGDisplayIsBuiltin != 0`.
2. If none are active → report "already in clamshell" and still send a
   panel power-off request (cheap, idempotent). Exit 0.
3. Safety check: refuse to disable the built-in panel if it is the only active
   display (avoids ending up with no displays).
4. Cache the built-in id to
   `~/Library/Application Support/restore-clamshell/builtin-display-id`
   (it disappears from the online list once disabled, so it cannot be
   rediscovered from CG).
5. Remove it from the arrangement with `SLSConfigureDisplayEnabled(..., false)`
   under a session transaction.
6. Ask the physical panel to power down with
   `IOMobileFramebufferRequestPowerChange(fb, 0)`.
7. Verify: the built-in must be gone from the online list, and the external must
   still be active and main. The external's mode, scaling, bounds and primary
   assignment are never touched.

`--enable` reverses it: panel power on first, then re-enable in the arrangement.

The id cache is the only on-disk state. It is user-scope, not system
configuration, and can be deleted at any time.

---

## 4. Build and run

Requirements: Xcode Command Line Tools (for `swiftc`). No sudo, no GUI, no
admin privileges, no background processes.

```bash
# on the M1 Air
cd ~/restore-clamshell

./restore-clamshell.sh            # compiles on first run, then fixes
./restore-clamshell.sh --status   # diagnostics
./restore-clamshell.sh --enable   # bring the panel back
```

Or build explicitly:

```bash
xcrun swiftc -O restore-clamshell.swift -o restore-clamshell
./restore-clamshell
```

Files:

| File | Purpose |
|---|---|
| `restore-clamshell.swift` | complete source |
| `restore-clamshell.sh` | thin wrapper; builds if needed, then execs |
| `README.md` | this document |

Exit codes: `0` success or nothing to do, `1` error/refusal.

It works from an SSH session in the `Background` launchd domain — no
`launchctl asuser` or GUI session gymnastics required.

---

## 5. Verification performed on this machine

Starting from the broken state (built-in active, external main), rebuilt by
`--enable` to reproduce the bug exactly:

```
$ ./restore-clamshell
Disabling built-in display id 1 in the WindowServer arrangement …
[ok] built-in display removed from the display arrangement
[ok] built-in panel power-off requested
[ok] external display id 2 still active and primary
exit=0
```

Immediately afterwards:

```
$ ./restore-clamshell --status
CGMainDisplayID = 2   online displays = 1
  id=2   external active   online  MAIN  1920x1080@60Hz px=1920x1080  vendor=2137 model=66 serial=1
  id=1  (built-in, cached; currently disabled)
active: 2
built-in display: not present in the active arrangement
built-in panel: present  idleState=5  brightnessLevel=0 (raw)  powergate=yes
```

`system_profiler SPDisplaysDataType` now lists only `NS-24E730A12`, not
`Color LCD`. The external remains `1920x1080@60`, main, with
`IOMFBBrightnessLevel = 65536` — unchanged.

Verification checklist:

1. **Internal display gone from the arrangement** — yes. It is offline in
   CoreGraphics and no longer appears in System Settings → Displays; the
   arrangement is a single display.
2. **Panel physically dark** — the panel power-off request returned
   `KERN_SUCCESS` and WindowServer no longer scans the panel out. This is
   programmatic evidence only; final confirmation is visual, through the
   closed-lid gap.
3. **External active and primary** — yes, `CGMainDisplayID` stays `2`,
   resolution/scaling untouched.
4. **Idempotent** — a second run prints
   `Built-in display (id 1) is already disabled — nothing to do.` and exits 0.
   Re-enabling with `--enable` and fixing again also works.

---

## 6. Known limitations

* **Private, undocumented APIs.** `SLSConfigureDisplayEnabled` and
  `IOMobileFramebufferRequestPowerChange` can change or disappear in any macOS
  release. Verified working on macOS 26.7.1 (25G241). They are resolved with
  `dlsym`, so a future removal produces a clear error rather than a crash.
* **Not App Store distributable.** Private API use is not allowed there. It is
  ad-hoc/local only.
* **Session-scoped, not permanent.** The arrangement change may be undone by
  sleep/wake, logout, display hot-plug, or a new Screen Sharing session. This is
  intentional ("no changes to persistent system configuration") but means you may
  need to rerun it. The manual workflow is: disconnect Screen Sharing → run the
  tool.
* **A new Screen Sharing connection will likely reintroduce the bug.** Rerun
  after disconnecting.
* **`--enable` needs the cached id.** If the cache is missing (fresh clone, or
  display disabled by another tool), run once while the built-in panel is
  active, or delete the cache and rely on macOS re-enabling it at the next lid
  event.
* **Opening the lid later** may make macOS re-enable the built-in panel on its
  own; that is normal hardware behaviour. Use `--enable` if it does not.
* **If the panel power request fails** the arrangement is still fixed, but the
  panel may remain powered/black rather than truly off. The tool warns in that
  case.
* **Mirroring is not cleared.** If some other state leaves the displays
  mirrored, this tool does not unmirror them (doing so risks the external).
* **Brightness is not modified.** If the panel later reappears with a stuck
  zero backlight (the harmaline bug), that is a separate issue; harmaline or a
  brightness-key press addresses it.
* **No background behaviour by design.** No daemon, no polling, no Screen
  Sharing detection, no launch agent. Manual invocation only.
* Single built-in panel assumed (true for this M1 Air); the loop disables any
  active built-in displays but keeps the "never remove the last display" guard.

---

## 7. Uninstall

```bash
rm -rf ~/restore-clamshell
rm -rf "$HOME/Library/Application Support/restore-clamshell"
```

No system files, launch agents, or preferences are created.
