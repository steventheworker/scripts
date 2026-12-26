# AI shell helpers

These helpers use **zsh**, `jq`, and `curl` on macOS or Linux. `fzf` is optional
for the model picker; SSH is needed only for remote launches. The shipped
`config/` is a personal configuration, not a required naming/layout convention.

Source `shell/ai/ai-aliases.sh` from wherever you cloned this repository. It
resolves sibling scripts relative to itself, not `~/scripts`.

## What belongs where?

- **`config/models.conf`**: the inventory — which model IDs exist, their machines,
  and their launcher scripts.
- **`config/ai-settings`**: task choices — which model `goto`, the gatherer,
  implementer, delegate, and release notes use. This is per-host and gitignored.
- **`config/llama.cpp-server/`**: executable recipes — how each configuration runs.
- **Pi's `models.json`**: generated integration output, not a second inventory
  to maintain by hand. Pi's own `settings.json` still owns its default model;
  `sync-models` only maintains `modelThinkingLevels` for registered local models.

The split is inventory versus selections, not how frequently a file changes.
`ai-settings.example` is only a starter, not another runtime settings layer.
The separate `config/gotomodel` file is retired. `config/small-models.txt` belongs
to the separate small-model harness, not to model selection or serving.

## Add a GGUF / serving configuration

1. Create an executable launcher in `config/llama.cpp-server/`. Launchers are
   grouped by target in subfolders (for example `apple-silicon-16gb/`,
   `16gb-vram/`); a top-level launcher still works. For example,
   `apple-silicon-16gb/my-model-q4.sh`:

   ```sh
   #!/bin/sh
   nohup llama-server \
     --model "$HOME/models/MyModel-Q4_K_M.gguf" \
     --alias MyModel-q4 \
     --ctx-size 32768 \
     --host 127.0.0.1 \
     --port 8001 \
     --reasoning off \
     > "$HOME/llama-server.log" 2>&1 < /dev/null &
   ```

   Use your own binary/model paths and hardware flags. Set an appropriate
   listening host if remote clients should connect; protect that endpoint.
   Run `chmod +x config/llama.cpp-server/apple-silicon-16gb/my-model-q4.sh`.

2. Add **two fields** to `AI_MODELS` in `config/models.conf`:

   ```zsh
   "local/MyModel-q4|apple-silicon-16gb/my-model-q4.sh"
   ```

   The script path is relative to `config/llama.cpp-server/` and may name a
   target subfolder; `llama-model` lists it the same way (`target/script.sh`).
   Paths must stay inside the launcher directory (no absolute paths, no `..`).

   **The provider is the machine key.** Configure it once in `AI_MACHINES`, e.g.
   `"local||127.0.0.1"` for the example above. For a remote machine, a row like
   `"gpu-box|gpu-ssh-alias|192.168.1.50"` is referenced as
   `"gpu-box/MyModel-q4|my-model-q4.sh"`. SSH targets and hosts can differ from
   the key; the provider must match the first field exactly.

   The model ID after the first `/` must match the launcher's `--alias`;
   give each configuration a distinct ID per provider. Unknown providers and
   duplicate IDs report an error and abort sync without changing Pi's file.
   Cloud providers selected from Pi do not need `AI_MACHINES` entries; this
   requirement applies only to the local launcher inventory in `AI_MODELS`.

3. Run `ai-model sync-models` (or `sync-models` after sourcing the aliases).
   Open Pi's `/model` again to reload its configuration.

The launcher is the source for GGUF basename, context, reasoning flags, and
port. Its relative path labels the configuration in the shell picker; there is
no separate `variant` field or second variant menu. Each ID selects one launcher:

```sh
ai-model variants local/MyModel-q4  # show its launcher script path
ai-model ensure local/MyModel-q4    # start/reuse that configuration
```

The old optional script argument to `ensure` is still accepted, but must match
the selected model's script. It is no longer needed to distinguish variants.

### Reading launchers

Inspection reads shell tokens; it **never sources, evaluates, or executes a
launcher**. The current plain `nohup llama-server …` scripts need no extra
metadata block or special execution mode.

Supported flags: `--model`/`-m`, `--alias`/`-a`, `--ctx-size`/`-c`, `--port`,
`--reasoning`, `--reasoning-budget`, and JSON `--chat-template-kwargs`. Quoting, comments,
line continuations, and `--flag=value` work. Model directories may use `$HOME`
or `~`; the GGUF basename and API aliases must be literal. Repeated or
comma-separated aliases are accepted; the registry ID must be among them.
Do not advertise another configuration's registered ID as an extra alias: that
would make the two configurations indistinguishable again.
Each script must contain one model argument and a positive literal context size.
Arbitrary shell calculations, argument arrays, multiple server commands, and
automatic context (`-c 0`) are
not interpreted: use literal flags for metadata to be inferable.

Port defaults to llama.cpp's 8080 when absent. Reasoning is considered enabled
unless explicitly disabled by `--reasoning off`, `--reasoning-budget 0`, or
`{"enable_thinking": false}`. This is **not** model-capability detection; use
`--reasoning off` for a non-reasoning model. A filename containing `think` does
not override the flags.

Pi sends its thinking level as the provider effort value. It offers
`off` through `high` by default and shows `xhigh` and `max` only when a level
maps to a string. A template that rejects a level fails the request, so a
launcher declares the mapping in a comment:

```sh
# pi-thinking-levels: minimal=low medium=high xhigh=xhigh
# pi-thinking-default: xhigh
```

Keys are Pi's levels (`off`, `minimal`, `low`, `medium`, `high`, `xhigh`,
`max`); values are effort names the model's template accepts, or `null` to hide
the level. Sync emits the result as `thinkingLevelMap` for that model and
supplies nothing for launchers without the directive. This is **not** capability
detection either: start the server once and read
`chat_template_caps.reasoning_effort_levels` from `/props` to see what the
template honors.

`pi-thinking-default` names the level Pi should start this model at, for
launchers whose template documents a recommendation (the Swift model wants
`xhigh`). The level must be one Pi can actually select: a mapped level needs a
string effort, `xhigh`/`max` need a mapping, and a launcher with reasoning off
only accepts `off`. Sync writes it to `modelThinkingLevels` in Pi's
`settings.json`, keyed by `provider/modelId`, so it applies when the model is
the startup default **and** whenever `/model` switches to it. Sync owns the
`modelThinkingLevels` keys of registered local models: launchers without the
directive lose any stale entry (reverting to `defaultThinkingLevel`), while
other keys and settings are untouched. `ai-model thinking <model>` prints the
level Pi will start that model at. `--reasoning-effort` in the launcher is only
the server-side default for clients that send no effort; Pi always sends its
thinking level.

Sync validates all rows/metadata before writing. Unknown providers, missing
launchers, invalid values, duplicate IDs, mismatched aliases, or multiple
endpoints under one provider cause a failure without replacing `models.json`
or `settings.json`.
Each machine key represents one serving endpoint; for multiple ports on the
same physical host, register separate keys pointing at that host.
A first sync can create the file and missing providers.
Existing provider URLs, credentials, headers, compatibility options, and model
extras are preserved; cloud providers are untouched. If you change an existing
provider's host/port, update its `baseUrl` in Pi too (it may intentionally point
through a proxy/tunnel rather than directly at the server).

### Distinct launcher IDs in Pi

Pi identifies a model by **provider + model ID**, not display name. Each
launcher now has a unique registered ID and a matching llama.cpp `--alias`.
Sync emits one model per row with that launcher's own context and reasoning
settings; it no longer merges their capabilities.

For compatibility, existing base IDs stay with the first/default launcher;
additional configurations get suffixes. For example:

- `m4/Ling-3.0-tiny` → `m4air-ling-tiny.sh` (140000 context, no reasoning).
- `m4/Ling-3.0-tiny-think` → `m4air-ling-tiny-think.sh` (65536, reasoning).
- `m1/Qwen4-35b-a3b` → IQ1; `m1/Qwen4-35b-a3b-iq3` → IQ3.

Base IDs are concrete configurations now,
not families that require another choice. `ensure` and the running-model display
match exact API IDs/aliases rather than the GGUF basename, so configurations
sharing the same GGUF can be distinguished. Changes to flags *under the same
alias* still require a manual restart; an alias is not a configuration hash.

To try it:

```sh
ai-model sync-models
ai-model ensure m4/Ling-3.0-tiny-think
# In Pi, open /model and select m4/Ling-3.0-tiny-think.
```

Update launcher copies on remote serving machines first. A running server
started before aliases were added will need a restart (`ensure` will do that).
**Pi's `/model` alone does not launch or switch scripts.** These are single-model
servers sharing an endpoint; explicitly `ensure` the desired ID before using
it. The shell `/model` menu does call `ensure` after selection. Router presets
would be a separate change if automatic switching from Pi is wanted.

## Task defaults and selections

Copy `config/ai-settings.example` to `config/ai-settings` and choose your models.
The real file remains gitignored. It is plain `key|provider/model-id` data, not
shell code, and there are **no model defaults compiled into the helpers**.

```sh
ai-model get wf.gatherer
ai-model set wf.gatherer local/MyModel-q4
ai-model set delegate deepseek/deepseek-v4-flash
```

Missing keys are unset (`get` returns nonzero). `gotomodel`, `goto`, and
`ai-model get/set goto` all use the `goto` row in `ai-settings`, just like any
other task. If it is unset, the `goto` function lets Pi use its own default.

`config/gotomodel` is no longer read or written. On another checkout that still
has that file, choose its replacement with `ai-model set goto <provider/model-id>`
and remove the old file. An existing `goto` row in `ai-settings` is authoritative;
a stale legacy file cannot override it.

### Upgrading the registry

Old three-field rows (`provider/model-id|machine|script`) are rejected, not
silently reinterpreted. Make the provider match an `AI_MACHINES` key and remove
the redundant middle field.

The shipped provider keys are now `m1` and `m4`. If upgrading from
`llamacpp_m1/...` / `llamacpp_m4/...`, update task selections to `m1/...` / `m4/...`
without changing the model part. Sync creates the new provider entries but
intentionally does **not** delete unrelated/old providers or rewrite Pi's
selections. Remove retired provider entries from Pi's `models.json` yourself
when no longer needed, and reselect its default under the new provider if needed.

## Paths and machine detection

- `AI_CONFIG_DIR`: defaults to this checkout's `config/`.
- `AI_SERVE_DIR`: defaults to `$AI_CONFIG_DIR/llama.cpp-server`.
- `PI_CODING_AGENT_DIR`: Pi's agent directory (default `~/.pi/agent`).
- `config/LOCALHOST_AI_MACHINE_NAME`: optional, per-checkout local-machine name.
  Create this gitignored file once after cloning; it starts empty. If your
  ComputerName/hostname does not match an `AI_MACHINES` key, put that key on
  the first line—for the shipped registry, `m4` on m4air or `m1` on m1air.
  Leave it empty to use hostname detection. For example:

  ```sh
  printf '%s\n' m4 > config/LOCALHOST_AI_MACHINE_NAME
  ```

  The optional `AI_LOCAL_MACHINE` environment variable overrides the file.
  SSH aliases are not used to guess which machine is local. Registry names
  `local` and `localhost` always mean this machine. The chosen name affects
  whether local model endpoints use loopback and whether `ensure` launches on
  this machine or connects by SSH.
- An optional fourth machine field sets the remote launcher directory, absolute
  or relative to the remote home, e.g.
  `"gpu-box|gpu-ssh-alias|192.168.1.50|repos/scripts/config/llama.cpp-server"`.
  Without it, the local checkout's home-relative path is mirrored remotely.
  SSH aliases must be explicitly listed in `~/.ssh/config` for auto-launch.

`llama-model` shares the config/launcher-directory overrides and collects every
nested `**/*.sh` launcher, sorted by relative path. `pi ls` finds
`fzf` on PATH, not at a Homebrew-specific location. `update-llama` accepts
`LLAMA_CPP_DIR`, `LLAMA_BUILD_JOBS`, and extra CMake arguments (for example
`-DGGML_CUDA=ON`); it no longer forces Metal on every platform.

## Tests

```sh
zsh tests/ai-model.zsh
```

Tests use temporary config/Pi directories and mocked SSH/curl. They never
start a real model server or modify user Pi files.
