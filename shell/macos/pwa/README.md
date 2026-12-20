# pwa — Safari web app (Add to Dock) container inspector

Safari gives every "Add to Dock" web app a container at:

```
~/Library/Containers/com.apple.Safari.WebApp/Data/Library/Containers/com.apple.Safari.WebApp.<UUID>/
```

Each UUID maps to a generated `.app` bundle in `~/Applications/<Name>.app` (or `/Applications`)
whose `CFBundleIdentifier` is `com.apple.Safari.WebApp.<UUID>`. Its `Info.plist` also holds
`Manifest.start_url` and `Manifest.name`.

App bundles live anywhere under `~/Applications` (yours are sorted into category subfolders
like `$$$/`, `Consumer/`, `dev/`) or `/Applications`, so the lookup is recursive. If the `.app`
bundle was deleted (an orphan), `pwa` falls back to the domains Safari recorded inside the
container in `Library/WebKit/WebsiteData/ResourceLoadStatistics/observations.db` (`ObservedDomains`).

Space inside a container is mostly not site data:
- `Library/WebApp/AppExtensions/ContentBlockers` — compiled AdGuard rule lists, one copy per web app (dominant)
- `Library/Caches/WebKit` — HTTP cache
- `Library/WebKit/WebsiteData` — cookies/localStorage/IndexedDB/service workers (the logins, tiny)

## Usage

```bash
pwa                        # list all containers: size, name/website, bundle id (largest first)
pwa <uuid>                 # details for one container (uuid, folder name, or full path)
pwa <folder-name>
pwa <path>
```

Aliased in `shell/macos/mac-aliases.sh` as `pwa`.

## Cleaning

Space reclamation lives in `../reclaimDisk/` (run `reclaimDisk`).
