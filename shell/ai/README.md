# AI shell helpers

These helpers use **zsh**, `jq`, and `curl` on macOS or Linux. `fzf` is optional
for the model picker; SSH is needed only for remote launches. The shipped
`config/` is a personal configuration, not a required naming/layout convention.

Source `shell/ai/ai-aliases.sh` from wherever you cloned this repository. It
resolves sibling scripts relative to itself, not `~/scripts`.

## Add a GGUF / serving configuration

1. Create an executable launcher in `config/llama.cpp-server/`. For example,
   `my-model-q4.sh`:

   ```sh
   #!/bin/sh
   nohup llama-server \
     --model "$HOME/models/MyModel-Q4_K_M.gguf" \
     --ctx-size 32768 \
     --host 127.0.0.1 \
     --port 8001 \
     --reasoning off \
     > "$HOME/llama-server.log" 2>&1 < /dev/null &
   ```

   Use your own binary/model paths and hardware flags. Set an appropriate
   listening host if remote clients should connect; protect that endpoint.
   Run `chmod +x config/llama.cpp-server/my-model-q4.sh`.

2. Add **only three fields** to `AI_MODELS` in `config/models.conf`:

   ```zsh
   "local_llama/MyModel|local|my-model-q4.sh"
   ```

   Configure the machine once in `AI_MACHINES`, e.g. `"local||127.0.0.1"` for
   local-only use, or `"workstation|gpu-ssh-alias|192.168.1.50"` for a remote host.
   Machine names and provider names are independent; neither needs an `air`
   suffix or a `llamacpp_` prefix.

3. Run `ai-model sync-models` (or `sync-models` after sourcing the aliases).
   Open Pi's `/model` again to reload its configuration.

The launcher is the source for GGUF basename, context, reasoning flags, and
port. Its **filename is the variant name**; there is no separate `variant` field:

```sh
ai-model variants local_llama/MyModel
ai-model ensure local_llama/MyModel my-model-q4.sh
```

Old calls like `ensure … iq2` or `ensure … think` now take the script filename.
With only one launcher for an ID, that argument is optional as before.

### Reading launchers

Inspection reads shell tokens; it **never sources, evaluates, or executes a
launcher**. The current plain `nohup llama-server …` scripts need no extra
metadata block or special execution mode.

Supported flags: `--model`/`-m`, `--ctx-size`/`-c`, `--port`, `--reasoning`,
`--reasoning-budget`, and JSON `--chat-template-kwargs`. Quoting, comments,
line continuations, and `--flag=value` work. Model directories may use `$HOME`
or `~`; the GGUF basename must be literal. Each script must contain one model
argument and a positive literal context size. Arbitrary shell calculations,
argument arrays, multiple server commands, and automatic context (`-c 0`) are
not interpreted: use literal flags for metadata to be inferable.

Port defaults to llama.cpp's 8080 when absent. Reasoning is considered enabled
unless explicitly disabled by `--reasoning off`, `--reasoning-budget 0`, or
`{"enable_thinking": false}`. This is **not** model-capability detection; use
`--reasoning off` for a non-reasoning model. A filename containing `think` does
not override the flags.

Sync validates all rows/metadata before writing. Missing launchers, invalid
values, or multiple endpoints under one provider cause a failure without
replacing `models.json`. A first sync can create that file and missing providers.
Existing provider URLs, credentials, headers, compatibility options, and model
extras are preserved; cloud providers are untouched. If you change an existing
provider's host/port, update its `baseUrl` in Pi too (it may intentionally point
through a proxy/tunnel rather than directly at the server).

### Duplicate IDs in Pi (unchanged)

Pi identifies a model by **provider + model ID**, not display name. Sync still
coalesces multiple launchers for that pair, using the largest context and
`reasoning: true` if any launcher enables it. This can overstate the currently
running variant's capabilities; it is the existing behavior, not new variant
routing. Likewise, `ensure` still recognizes an already-running server by its
GGUF, not by all of its launch flags.

A future option is unique per-script model IDs such as `MyModel-q4` and
`MyModel-q8`, paired with matching llama.cpp `--alias` values. Merely changing
the display name will not distinguish them. Selecting an ID in Pi does not
start that script: keep explicit launcher selection, or use llama.cpp router
presets if selecting a model should actually load/switch its configuration.
No duplicate-ID workaround is implemented here.

## Task defaults and selections

Copy `config/ai-settings.example` to `config/ai-settings` and choose your models.
The real file remains gitignored. It is plain `key|provider/model-id` data, not
shell code, and there are **no model defaults compiled into the helpers**.

```sh
ai-model get wf.gatherer
ai-model set wf.gatherer local_llama/MyModel
ai-model set delegate deepseek/deepseek-v4-flash
```

Missing keys are unset (`get` returns nonzero). `goto` first reads the selection
in `config/gotomodel`, then the `goto` entry in `ai-settings`; without either,
the `goto` function lets Pi use its own default. `gotomodel`, `goto`, and
`ai-model` use the same setting. Pi's own default remains in its `settings.json`.

## Paths and machine detection

- `AI_CONFIG_DIR`: defaults to this checkout's `config/`.
- `AI_SERVE_DIR`: defaults to `$AI_CONFIG_DIR/llama.cpp-server`.
- `PI_CODING_AGENT_DIR`: Pi's agent directory (default `~/.pi/agent`).
- `AI_LOCAL_MACHINE`: optional registry-name override for local detection.
  Otherwise macOS ComputerName or the system hostname is used. Registry names
  `local` and `localhost` always mean this machine.
- An optional fourth machine field sets the remote launcher directory, absolute
  or relative to the remote home, e.g.
  `"workstation|gpu-ssh-alias|192.168.1.50|repos/scripts/config/llama.cpp-server"`.
  Without it, the local checkout's home-relative path is mirrored remotely.
  SSH aliases must be explicitly listed in `~/.ssh/config` for auto-launch.

`llama-model` shares the config/launcher-directory overrides. `pi ls` finds
`fzf` on PATH, not at a Homebrew-specific location. `update-llama` accepts
`LLAMA_CPP_DIR`, `LLAMA_BUILD_JOBS`, and extra CMake arguments (for example
`-DGGML_CUDA=ON`); it no longer forces Metal on every platform.

## Tests

```sh
zsh tests/ai-model.zsh
```

Tests use temporary config/Pi directories and mocked SSH/curl. They never
start a real model server or modify user Pi files.
