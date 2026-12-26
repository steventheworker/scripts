# reclaimDisk

- `.pi/skills/reclaim-wizard/SKILL.md` —natural language alternative to running reclaimRAM or reclaimDisk

Reclaim disk space used by Safari "Add to Dock" web app containers.
Aliased as `reclaimDisk` in `shell/ai/ai-aliases.sh` (same pattern as `reclaimRAM`).

Inspect containers first with `pwa` (`shell/macos/pwa/`).

Dry run by default; nothing is deleted without `--apply`. Refuses to run while Safari or a web
app is running (unless `--force`).

```bash
reclaimDisk --blockers        # per-webapp compiled ad-blocker rule lists (~9.5G, regenerated)
reclaimDisk --cache           # WebKit NetworkCache + AlternativeServices (~2.3G)
reclaimDisk --orphans         # whole container for web apps whose .app bundle is gone (~172M)
reclaimDisk --all             # blockers + cache + orphans (~11.8G, keeps logins)
reclaimDisk --logins          # WebsiteData of existing apps (~151M, logs them out)
reclaimDisk --all --apply     # actually delete
```

Safety: only paths matching `com.apple.Safari.WebApp.<UUID>` directly under
`~/Library/Containers/com.apple.Safari.WebApp/Data/Library/Containers` are touched; symlinks are
refused; orphans are confirmed by the absence of a matching `.app` bundle under `~/Applications`
or `/Applications`.
