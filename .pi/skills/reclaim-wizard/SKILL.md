# skill creation prompt:

/writing-great-skills make a skill
/reclaim-wizard to faciliate reclaimDisk and reclaimRAM, but in natural language rather than by script.

also consider running `pwa` and looking for remnants of deleted web apps, and asking to confirm delete for pwa's >100mb

a note i had made of places where data accumulates, but wasn't able to deterministically add into the reclaimDisk script:

# reclaim storage macos
/Users/super/Library/Caches/Yarn/v6
yarn cache clean
system data / dev caches

User library (~/Library/):
~/Library/Application Support/
~/Library/Caches/
~/Library/Preferences/
~/Library/Saved Application State/
~/Library/Containers/
~/Library/Group Containers/
System library (/Library/):
/Library/Application Support/
/Library/Caches/
/Library/Preferences/
For launch items:
/Library/LaunchAgents
/Library/LaunchDaemons
/Library/StartupItems
~/Library/LaunchAgents

docker prune
clear build cache
docker builder prune

other types:   [container, image, volume, system]
docker prune <type>

use -a flag forall, by default prune deletes unused

---

# audit notes from a real reclaim run (Dec 2026)

Method that worked well:
- Do ONE section at a time, lightest first. `du -sk dir/* | sort -rn` for top entries, then drill into the biggest one or two levels.
- Never bulk-delete; report a table per item with verdict (delete / keep / optional), let the user decide each group.
- Orphan detection: for launch plists and prefs, resolve the binary/app path and test `[ -e path ]`; check `brew list`, `/Applications`, Toolbox versions before calling something stale.
- Keep browser data (Firefox profile storage = site IndexedDB) even when huge; clear via app settings, not rm.
- Keep Apple group containers / Notes account store — user data, self-managed.
- After deleting a container/prefs plist, also check matching ~/Library/Caches and ByHost entries for the same bundle id (e.g. Cursor: com.todesktop.*).

What got reclaimed this run (~13 GB):
- ~/Library/Application Support/Cursor (2.9 GB) — app already uninstalled; prefs + Caches/com.todesktop.* cleaned too
- JetBrains stale settings dirs: WebStorm2026.2, -backup, PyCharm2026.2, PhpStorm2026.2 (~4.5 GB) — only current-version dirs kept
- brew cleanup (-s): ~289 MB; Unity Editor cache 75 MB; swc-native cache (orphaned, no project uses @swc/native)
- ~/Library/Containers/com.app.menubarx (27 MB) — app not installed

Dead launch agents found (left in place by user choice): plist pointing at AppTranslocation temp path, JetBrains Rider BridgeService with missing binary.

# paths the wizard should watch (incl. large-but-kept items)

Third-party / dev caches (reclaim candidates):
- ~/Library/Caches/pnpm (~1.3 GB) — `pnpm store prune` or rm
- ~/Library/Caches/Firefox + Mozilla (~2 GB) — HTTP cache, regenerates; user chose to keep
- ~/Library/Caches/JetBrains/* (per-version index caches, ~0.5 GB)
- ~/Library/Caches/colima (~341 MB), Homebrew (~200 MB), pip, node-gyp, swiftpm, ketch
- ~/Library/Application Support/<Tool>/ stale version dirs — compare against installed versions (JetBrains pattern: name = Product+Version)
- ~/Library/Application Support/Cursor-ish leftovers: Caches/com.todesktop.*, ~/.cursor CLI dir

Large but intentionally kept (watch for growth, don't auto-delete):
- ~/Library/Application Support/Blackmagic Design (~1.1 GB in /Library/) — Resolve support files, keep while installed
- ~/Library/Group Containers/group.com.apple.notes (~3.7 GB) — iCloud Notes store
- ~/Library/Containers/com.steventheworker.framebundle-macos (~744 MB) — user's own tool, kept
- ~/Library/Containers/com.apple.Safari.WebApp, com.apple.geod, MobileSMS (~1 GB Apple data)
- ~/Library/Application Support/Firefox/Profiles (~5.2 GB; storage/default = offline site data)
- ~/Library/Application Support/JetBrains current dirs (2026.3), Daemon
- ~/Library/Application Support/BetterTouchTool, VSCodium, Code (~1 GB dev/editor state)

Cheap wins worth a glance every time:
- ~/Library/Saved Application State/ (not audited this run)
- orphaned launch plists in ~/Library/LaunchAgents and stale prefs plists (bundle id no longer installed)
- ByHost ShipIt plists for uninstalled apps
