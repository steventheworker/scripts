"steviaOS" —my exact configuration on house mac

anything that didn't fit into an alias for my shell config, or belong in a specific project's scripts/version control

scripts i've accumulated

shell/
- `ai/` scripts for llama.cpp, pi, shell-gpt (/model alias to set default model for specific tasks); [setup and adding models](shell/ai/README.md)
- `macos/sync scripts` (mac to mac, fedora, antix, github obsidian)
- `macos/pwa/` — inspect Safari "Add to Dock" web app containers (`pwa`)
- `macos/reclaimDisk/` — reclaim web app container disk space (`reclaimDisk`, dry-run by default)
- `macos/login_scripts/` used by `applescript/login-script-picker.applescript` (applescript gui for deciding what to do at login (composite shell script)) —set login script in [PicoHook](https://github.com/steventheworker/) settings

applescript/
- `focus settings/` (with alfred *.applescript are included in results (i.e. used to alias  or open Settings at different locations))
- `expose shell commands/` alfred-searchable gui wrappers for random shell commands (brew )
- `alred/` alfred workflows (e.g. factorial perm log)
- `automator workflows/`
  - **Open with Vim** (so you can right click -> services -> open with vim or add an action to Finder or Finder preview)
  - invert.app (invert pdf)
  - `BTT/` scripts I have/had used
- `core/` —goal is to be a framework/library for applescript (not started)

misc: 
py/
obj-c/
swift/

### Install "steviaOS"
```
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/steviaOS/install/HEAD/install.sh)"
```