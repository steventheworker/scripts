# reclaimRAM tools for macOS

This folder contains a small, reversible cleanup workflow for preparing a Mac to run llama.cpp.

## Files

- `reclaimRAM` — interactive entry point; choose headless or desktop mode.
- `undo-reclaimRAM` — restores the GPU limit and Spotlight state, and reopens apps that were actually quit.
- `reclaimRAM-common.sh` — shared helpers; keep it beside the two scripts.
- `reclaimRAM.conf.example` — optional configuration template.
- `.pi/skills/reclaim-wizard/SKILL.md` —natural language alternative to running reclaimRAM or reclaimDisk

## Install

Keep all files in one directory, for example `~/bin/reclaimRAM/`. Then:

```bash
cd ~/bin/reclaimRAM
chmod +x reclaimRAM undo-reclaimRAM
cp reclaimRAM.conf.example reclaimRAM.conf
./reclaimRAM
```

Run both scripts as your normal user, **not** with `sudo`. They invoke `sudo` only for operations that need it. The scripts require an interactive Terminal session.

## Defaults

Headless mode applies these defaults without asking about each group. Desktop mode asks for each group and uses the same defaults:

| Group | Default |
|---|---:|
| Your applications | Yes |
| Utilities/background apps | Yes |
| Finder | Yes |
| Docker Desktop | Yes |
| Browsers | No |
| IDEs (Xcode, VSCode, JetBrains IDEs, Script Editor, Automator, Shortcuts, etc.) | No |
| Disable Spotlight indexing | No |
| iCloud processes | Yes |
| Apple Intelligence / Siri | Yes |
| CoreDuet / Knowledge Agents | Yes |
| Bluetooth / AirPlay / sharing | No |
| `purge` | Yes |

Quitting Docker Desktop can stop its running containers. Browsers, IDEs, and web servers are left alone by default. IDEs quit via the same graceful Apple Events flow as browsers, so unsaved work triggers the normal save prompts; JetBrains IDEs installed under `~/Applications/JetBrains Toolbox` (PyCharm, WebStorm) match by name if Launch Services knows them. JetBrains Toolbox itself stays in the utilities group. The script does not attempt to kill web servers or Docker containers individually.

## What gets recorded and reversed

State is stored in:

```text
~/Library/Application Support/reclaimRAM/
```

The directory is user-only (`0700`), and its state files are user-only (`0600`). The script records:

- the prior `iogpu.wired_limit_mb` value, and whether this run changed it;
- volumes that reported Spotlight indexing enabled before this run, but only when you explicitly choose to disable indexing;
- GUI apps that were running and successfully quit, so undo can reopen them;
- process names and PIDs to which the script successfully sent `SIGTERM`.

Undo re-enables Spotlight only on volumes that were enabled before the run. It does not erase or rebuild the Spotlight index. It restores the previous GPU wired-limit value rather than assuming that value was `0`.

The script uses graceful Apple Events to quit GUI apps. If an app does not exit after the quit request, it is left running rather than force-killed, and it is not added to the reopen list. Terminal may ask for Automation permission to control apps/System Events.

System daemons and helpers signaled with `SIGTERM` are listed in the undo report but are not relaunched by PID. Many are launchd-managed and macOS restarts them when needed; a PID is not a safe or persistent way to identify a service. The report remains at `last-undo-report.txt` after undo.

## Headless mode and llama.cpp

Headless mode performs the selected cleanup and requests a normal macOS logout through System Events. It does **not** install a LaunchDaemon and does **not** invent a path to your llama.cpp serve script.

A server intended to continue running after logout must be managed outside the GUI login domain, normally by a system LaunchDaemon. A GUI LaunchAgent is tied to the user's GUI session and is not the right place for a service that must survive logout.

If you already have a tested system LaunchDaemon, you can set its exact label in `reclaimRAM.conf`:

```bash
HEADLESS_LAUNCHD_LABEL="your.launchdaemon.label"
```

Headless mode will then run `sudo launchctl kickstart -k system/your.launchdaemon.label` before requesting logout. The script will not create or modify the plist. Leave this blank unless the LaunchDaemon is already installed and independently tested.

The script deliberately does not use `sudo launchctl bootout gui/$UID`. It also does not use `launchctl reboot logout`, which bypasses the normal logout interaction and carries a documented risk of losing unsaved data. Instead, it requests an ordinary logout; macOS can handle app save prompts.

## Safety and limitations

- `iogpu.wired_limit_mb=12288` is applied in both modes. The value is a runtime kernel setting; the script captures the previous value so undo can restore it.
- Spotlight indexing is left unchanged by default. If enabled in the prompts, `mdutil -a -i off` is used and the previously enabled volumes are recorded for precise restoration.
- The script intentionally omits `mdutil -a -E`; erasing the index is not required to pause indexing and would create unnecessary rebuild work.
- It uses exact process-name matching with `pgrep -x`, not broad `pkill -f` patterns. Some long process names may not be matched on every macOS release; failures are reported rather than broadening the match.
- `purge` is retained as an optional legacy operation, but it may have little or no useful effect on modern macOS memory management.
- The script does not disable launchd jobs, modify SIP, change persistent service settings, stop arbitrary web servers, or alter Docker containers one by one.
- If the cleanup is interrupted, the state file remains. Run `./undo-reclaimRAM` before starting another run.

## Validation

These scripts were syntax-checked with Bash. They have not been executed against your Mac's actual processes, installed apps, LaunchDaemon, or macOS permissions. Review the app/process lists before running them the first time.
