# agent-sandbox (Pi in Docker)

Containerized Pi coding agent. The repo contains the deployment recipe; each
machine keeps its own profile, sessions, workspace, and model configuration.

```
shell/ai/docker/
├── compose.yaml          # persistent agent-sandbox service
├── Dockerfile            # node:24-bookworm-slim + pinned Pi + agent user (uid 1000)
├── entrypoint.sh         # seeds config, then runs the container command
├── .dockerignore
├── .env.example          # optional resource/offline overrides (copy to .env)
├── config/
│   ├── models.json.example
│   ├── settings.json.example
│   ├── models.json       # per-machine, gitignored, seeded on first `up`
│   └── settings.json     # per-machine, gitignored, seeded on first `up`
├── scripts/
│   ├── agent-sandbox     # main CLI
│   └── up down shell fresh logs clean   # symlinks to the CLI
├── systemd/
│   └── agent-sandbox.service   # user unit: start after login
└── workspace/            # per-machine host workspace, gitignored
```

## Usage

Run from anywhere (a zsh alias `agent-sandbox` is defined in
`shell/ai/ai-aliases.sh`), or call `scripts/agent-sandbox` directly.

| Command | Action |
| --- | --- |
| `agent-sandbox` | Open interactive Pi in the persistent container, continuing the last session (`pi -c`) |
| `agent-sandbox up` | Start the persistent container (builds the image if needed) |
| `agent-sandbox down` | Stop the persistent container (keeps profile and workspace) |
| `agent-sandbox shell` | Open bash inside the persistent container |
| `agent-sandbox fresh` | Run a disposable Pi container; its profile and workspace are deleted on exit |
| `agent-sandbox logs` | Follow container logs |
| `agent-sandbox ps` | Show container status |
| `agent-sandbox build` | Rebuild the image |
| `agent-sandbox clean` | Remove container + named profile volume (asks first) |
| `agent-sandbox install-service` | Install and enable the systemd user unit |

On Fedora this is deployed as a persistent container:

```sh
agent-sandbox up
agent-sandbox            # interactive Pi
```

`docker compose up -d` keeps the container alive with `sleep infinity`; Pi is
started on demand. With no arguments, `agent-sandbox` runs `pi -c` to continue
the most recent session. Passing arguments passes them through to `pi` instead
(e.g. `agent-sandbox pi --no-session`).

## Working with files in the workspace

The persistent container's `/workspace` is the host directory
`~/scripts/shell/ai/docker/workspace` on Fedora. Anything placed there is
visible in both places, and files created inside the container are owned by
the host user (both use uid/gid 1000).

From inside the container/Pi:

```sh
agent-sandbox shell
cd /workspace
git clone https://github.com/steventheworker/scripts.git
```

Or clone/copy on the Fedora host into that directory:

```sh
git clone https://github.com/steventheworker/scripts.git \
  ~/scripts/shell/ai/docker/workspace/scripts
```

The container has `git`, `curl`, `ripgrep`, `fd` (`fdfind`), and network
access. For private SSH-based repos, clone on the host (which has your SSH
keys) into `workspace/`; the container sees it immediately. `fresh` uses a
temporary workspace instead, so work there is discarded on exit. To keep the
sandbox boundary, the host `~/scripts` directory itself is not mounted.

## Per-machine configuration

`config/models.json` and `config/settings.json` are **not committed** and are
excluded from the mac↔Fedora sync so each machine keeps its own endpoints and
API keys. On the first `up` (or `fresh`), the script copies them from the host
`~/.pi/agent/` if the local copies do not exist. To change containers later,
edit the files in `config/` and restart the container:

```sh
agent-sandbox down && agent-sandbox up
```

`entrypoint.sh` refreshes `~/.pi/agent/models.json` in the volume on every
container start and only seeds `settings.json`/`AGENTS.md` when they are absent.
Provider API keys therefore enter the container; do not mount the host
`~/.pi/agent` directory.

`host.docker.internal` is mapped to the Docker host gateway, so a model server
running on the Fedora host can be reached from a container. LAN endpoints such
as `http://192.168.0.182:8001/v1` work directly through the bridge network.

## State, isolation, and limits

- `agent-sandbox` — persistent container; `local/agent-sandbox:latest` image.
- `agent-home` — Docker named volume mounted at `/home/agent` (Pi profile,
  settings, sessions). Container-local; never synced with the host.
- `./workspace` — dedicated host directory mounted at `/workspace` and mounted
  with `:Z` so SELinux on Fedora relabels it for the container. The workspace is
  writable; files written by Pi appear on the host.
- `./config` — mounted read-only at `/config` for config seeding.
- Root filesystem is read-only; `/tmp` is a 256 MB `noexec,nosuid` tmpfs.
- All capabilities dropped, `no-new-privileges`, `pids_limit: 256`, non-root
  uid/gid `1000:1000` (matches the Fedora login user; the Dockerfile renames the
  node image's built-in uid 1000 user to `agent`).
- `mem_limit: 3g` and `cpus: 2.0` are **ceilings, not reservations**. An idle
  container uses only a few MB. Override via `.env` (`AGENT_MEM_LIMIT`,
  `AGENT_CPUS`, `PI_OFFLINE`). `PI_OFFLINE=1` disables Pi's startup update and
  telemetry checks; model requests still work.
- `fresh` uses raw `docker run --rm` with tmpfs `/home/agent` and `/workspace`,
  so every run gets a new temporary profile and workspace; both are deleted
  when Pi exits. The persistent `agent-home` volume and host `workspace/` are
  unaffected.

This is an everyday Tier 1 sandbox: the workspace is writable and network
access is allowed. Do not run untrusted or unattended work here; use a VM (or a
stronger tier) for that.

## Start after login (Fedora)

Install the systemd user unit and CLI symlink once:

```sh
~/scripts/shell/ai/docker/scripts/agent-sandbox install-service
```

This symlinks `systemd/agent-sandbox.service` into
`~/.config/systemd/user/`, symlinks the CLI into `~/.local/bin/agent-sandbox`
(so `agent-sandbox` works in bash/zsh on that machine), enables the unit under
`default.target`, and starts it. On every user login systemd runs
`agent-sandbox up`, which reuses the existing image and starts the container.
Check status/logs with:

```sh
systemctl --user status agent-sandbox.service
journalctl --user -u agent-sandbox.service -e
```

The unit has no lingering enabled, so it starts at login rather than at boot.
`ExecStop` runs `agent-sandbox down`, which removes the container but preserves
the `agent-home` volume and workspace.

## Updating Pi

The image pins `ARG PI_VERSION=0.99.2` in the Dockerfile. To move versions,
change that argument and rebuild:

```sh
agent-sandbox build
agent-sandbox up
```
