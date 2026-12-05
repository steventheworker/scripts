#!/usr/bin/env zsh
# Hermetic regression tests: no real SSH, model launches, or user Pi writes.
set -euo pipefail

root="${0:A:h:h}"
ai="$root/shell/ai/ai-model"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/ai-model-test.XXXXXX")"
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp/home"
export AI_CONFIG_DIR="$tmp/config"
export PI_CODING_AGENT_DIR="$tmp/pi"
export AI_LOCAL_MACHINE=test-client
export METADATA_EXECUTED="$tmp/launcher-executed"
export SSH_LOG="$tmp/ssh.log"
unset AI_SERVE_DIR
mkdir -p "$HOME/.ssh" "$AI_CONFIG_DIR/llama.cpp-server" "$PI_CODING_AGENT_DIR" "$tmp/bin"
serve="$AI_CONFIG_DIR/llama.cpp-server"
export PATH="$tmp/bin:$PATH"

fail() { print -u2 -r -- "FAIL: $*"; exit 1; }
equal() { [[ "$1" == "$2" ]] || fail "$3: expected [$2], got [$1]"; }
reject() {
  if "$@" > "$tmp/stdout" 2> "$tmp/stderr"; then
    fail "unexpected success: $*"
  fi
}
json_check() { jq -e "$1" "$PI_CODING_AGENT_DIR/models.json" >/dev/null || fail "$2"; }
unchanged() { cmp -s "$tmp/before.json" "$PI_CODING_AGENT_DIR/models.json" || fail 'failed sync modified models.json'; }

cat > "$AI_CONFIG_DIR/models.conf" <<'EOF'
AI_MACHINES=(
  "linux-gpu|gpu-alias|gpu.example|tools/serve dir"
  "serverair|other-alias|other.example"
  "local||127.0.0.1"
)
AI_MODELS=(
  "custom_gpu/vendor/Example|linux-gpu|quant four.sh"
  "custom_gpu/vendor/Example|linux-gpu|quant-eight.sh"
  "explicit_provider/Other|serverair|other.sh"
  "desktop/Local|local|local.sh"
)
EOF
cp "$AI_CONFIG_DIR/models.conf" "$tmp/registry"
cat > "$serve/quant four.sh" <<'EOF'
#!/bin/sh
# --model decoy.gguf -c 999999 --reasoning on --port 1
touch "$METADATA_EXECUTED"
nohup /not-installed/llama-server \
  --model "$HOME/models/Example Q4.gguf" \
  --ctx-size 4096 \
  --port 9009 \
  --reasoning off > /dev/null 2>&1 &
EOF
cat > "$serve/quant-eight.sh" <<'EOF'
#!/bin/sh
nohup /not-installed/llama-server \
  --model="$HOME/models/Example Q8.gguf" \
  -c=8192 \
  --port=9009 \
  --chat-template-kwargs='{"enable_thinking":true}' > /dev/null 2>&1 &
EOF
cat > "$serve/other.sh" <<'EOF'
#!/bin/sh
llama-server -m /models/Other.gguf -c 2048 --reasoning-budget 0
EOF
cat > "$serve/local.sh" <<'EOF'
#!/bin/sh
llama-server -m '/models/Local #1.gguf' -c 3072 --port 9010 --chat-template-kwargs '{"enable_thinking": false}'
EOF
cat > "$tmp/bin/curl" <<'EOF'
#!/bin/sh
printf '%s\n' '{"data":[{"id":"/models/Example Q4.gguf"}]}'
EOF
cat > "$tmp/bin/ssh" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "$SSH_LOG"
# Force ensure to issue the remote launcher command, but never execute it.
case "$*" in *'grep -qF'*) exit 1 ;; esac
EOF
cat > "$tmp/bin/pkill" <<'EOF'
#!/bin/sh
exit 99
EOF
chmod +x "$tmp/bin/"*
print -r -- 'Host gpu-alias' > "$HOME/.ssh/config"

# First-time sync, arbitrary machine/provider names, nested model IDs and ports.
"$ai" sync-models > /dev/null
json_check '.providers | keys == ["custom_gpu", "desktop", "explicit_provider"]' 'provider names must come from IDs, not hostnames'
json_check '.providers.custom_gpu | .baseUrl == "http://gpu.example:9009/v1" and .api == "openai-completions" and .apiKey == "llama.cpp"' 'new provider defaults'
json_check '.providers.custom_gpu.models == [{id:"vendor/Example", contextWindow:8192, reasoning:true, input:["text"]}]' 'duplicate IDs retain existing aggregation'
json_check '.providers.explicit_provider | .baseUrl == "http://other.example:8080/v1" and .models[0].reasoning == false' 'default port and zero reasoning budget'
json_check '.providers.desktop.models[0].reasoning == false' 'template disables reasoning'
equal "$("$ai" variants custom_gpu/vendor/Example)" $'quant four.sh\nquant-eight.sh' 'script names are variants'
equal "$("$ai" endpoint custom_gpu/vendor/Example)" 'http://gpu.example:9009' 'remote endpoint uses launcher port'
equal "$(AI_LOCAL_MACHINE=linux-gpu "$ai" endpoint custom_gpu/vendor/Example)" 'http://127.0.0.1:9009' 'explicit local machine override'
equal "$("$ai" endpoint desktop/Local)" 'http://127.0.0.1:9010' 'local machine with empty SSH field'
[[ ! -e "$METADATA_EXECUTED" ]] || fail 'sync executed a launcher'

# Editing only a launcher refreshes metadata on the next sync.
cp "$serve/quant-eight.sh" "$tmp/eight-launcher"
print -r -- 'llama-server -m New.gguf -c 16384 --port 9009 --reasoning-budget 0' > "$serve/quant-eight.sh"
"$ai" sync-models > /dev/null
json_check '.providers.custom_gpu.models[0] | .contextWindow == 16384 and .reasoning == false' 'launcher edits must not need registry metadata edits'
cp "$tmp/eight-launcher" "$serve/quant-eight.sh"
"$ai" sync-models > /dev/null

# Existing provider auth/URLs/compat and model-specific extras survive sync.
jq '.providers.cloud = {baseUrl:"https://cloud.example/v1", models:[{id:"CloudModel"}]}
  | .providers.custom_gpu.apiKey = "keep-me"
  | .providers.custom_gpu.baseUrl = "https://proxy.example/v1"
  | .providers.custom_gpu.headers = {"X-Test":"keep"}
  | .providers.custom_gpu.models[0] += {name:"Custom name", maxTokens:1234, compat:{supportsStore:false}}' \
  "$PI_CODING_AGENT_DIR/models.json" > "$tmp/edited.json"
mv "$tmp/edited.json" "$PI_CODING_AGENT_DIR/models.json"
"$ai" sync-models > /dev/null
json_check '.providers.cloud.models[0].id == "CloudModel" and .providers.custom_gpu.apiKey == "keep-me" and .providers.custom_gpu.baseUrl == "https://proxy.example/v1" and .providers.custom_gpu.headers["X-Test"] == "keep"' 'sync must preserve unrelated/provider data'
json_check '.providers.custom_gpu.models[0] | .name == "Custom name" and .maxTokens == 1234 and .compat.supportsStore == false' 'sync must preserve model extras'
cp "$PI_CODING_AGENT_DIR/models.json" "$tmp/before.json"
"$ai" sync-models > /dev/null
unchanged

# Metadata failures are actionable and cannot leave a partial models.json.
cp "$serve/quant four.sh" "$tmp/launcher"
print -r -- 'llama-server -m Example.gguf -c "$CALCULATED_CONTEXT"' > "$serve/quant four.sh"
reject "$ai" sync-models
[[ "$(<"$tmp/stderr")" == *'literal positive --ctx-size/-c'* ]] || fail 'missing context diagnostic'
unchanged
print -r -- 'llama-server -m Example.gguf -c 4096 --port 9009 --chat-template-kwargs not-json' > "$serve/quant four.sh"
reject "$ai" sync-models
unchanged
print -r -- 'llama-server -m Example.gguf -c 4096 --port 9011' > "$serve/quant four.sh"
reject "$ai" sync-models
[[ "$(<"$tmp/stderr")" == *'multiple endpoints'* ]] || fail 'mixed endpoints must fail clearly'
unchanged
rm "$serve/quant four.sh"
reject "$ai" sync-models
unchanged
cp "$tmp/launcher" "$serve/quant four.sh"
print -r -- 'AI_MODELS=("p/M|local|old-variant|local.sh|M.gguf|100|1")' >> "$AI_CONFIG_DIR/models.conf"
reject "$ai" sync-models
[[ "$(<"$tmp/stderr")" == *'provider/model-id|machine|script'* ]] || fail 'legacy row diagnostic'
unchanged
cp "$tmp/registry" "$AI_CONFIG_DIR/models.conf"
print -r -- 'not JSON' > "$PI_CODING_AGENT_DIR/models.json"
reject "$ai" sync-models
[[ "$(<"$PI_CODING_AGENT_DIR/models.json")" == 'not JSON' ]] || fail 'invalid existing JSON must stay untouched'
print -r -- '{} {}' > "$PI_CODING_AGENT_DIR/models.json"
reject "$ai" sync-models
[[ "$(<"$PI_CODING_AGENT_DIR/models.json")" == '{} {}' ]] || fail 'multiple JSON roots must stay untouched'
cp "$tmp/before.json" "$PI_CODING_AGENT_DIR/models.json"

# Selection/ensure is keyed by script, not old hand-maintained variant labels.
reject "$ai" ensure custom_gpu/vendor/Example
[[ "$(<"$tmp/stderr")" == *'quant four.sh,quant-eight.sh'* ]] || fail 'ambiguous model must list scripts'
reject "$ai" ensure custom_gpu/vendor/Example old-variant
[[ "$(AI_LOCAL_MACHINE=linux-gpu "$ai" ensure custom_gpu/vendor/Example 'quant four.sh')" == 'already serving '* ]] || fail 'ensure must use parsed GGUF/port'
"$ai" ensure custom_gpu/vendor/Example 'quant four.sh' > /dev/null
[[ "$(<"$SSH_LOG")" == *'tools/serve\ dir/quant\ four.sh'* ]] || fail 'remote directory/script quoting'
[[ ! -e "$METADATA_EXECUTED" ]] || fail 'a launcher was executed during tests'

# Settings are data, not source code. No registry is needed to get/set them.
cat > "$AI_CONFIG_DIR/ai-settings" <<'EOF'
# preserve this comment
goto|custom_gpu/vendor/Example
wf.gatherer|cloud/CloudModel
literal|$(touch should-not-run)
EOF
equal "$("$ai" get wf.gatherer)" 'cloud/CloudModel' 'settings source'
equal "$("$ai" get literal)" '$(touch should-not-run)' 'settings must not be evaluated'
equal "$("$ai" get goto)" 'custom_gpu/vendor/Example' 'goto fallback'
"$ai" set goto desktop/Local
equal "$("$ai" get goto)" 'desktop/Local' 'goto selection wins over fallback'
"$ai" set wf.gatherer desktop/Local
"$ai" set wf.gatherer custom_gpu/vendor/Example
equal "$(grep -c '^wf.gatherer|' "$AI_CONFIG_DIR/ai-settings")" 1 'state updates replace existing key'
equal "$("$ai" endpoint wf.gatherer)" 'http://gpu.example:9009' 'endpoint accepts setting keys'
grep -q '^# preserve this comment$' "$AI_CONFIG_DIR/ai-settings" || fail 'state update lost comments'
reject "$ai" get not-configured
mv "$AI_CONFIG_DIR/models.conf" "$tmp/registry-disabled"
equal "$("$ai" get wf.gatherer)" 'custom_gpu/vendor/Example' 'get must not depend on registry'
"$ai" set delegate cloud/CloudModel
mv "$tmp/registry-disabled" "$AI_CONFIG_DIR/models.conf"

# Sourced wrappers resolve any checkout (including spaces), and share state.
mkdir -p "$tmp/another checkout/shell"
cp -R "$root/shell/ai" "$tmp/another checkout/shell/ai"
zsh -fc 'source "$1/shell/ai/ai-aliases.sh"; [[ "$_AI_SHELL_DIR" == "${1:A}/shell/ai" ]] || exit 1; gotomodel explicit_provider/Other >/dev/null; eval "ai-model get goto" >/dev/null' test "$tmp/another checkout"
equal "$("$ai" get goto)" 'explicit_provider/Other' 'gotomodel shares ai-model state'

# Build helper forwards platform options and stops after a failed pull.
export BUILD_LOG="$tmp/build.log"
export LLAMA_CPP_DIR="$tmp/llama source"
export LLAMA_BUILD_JOBS=7
mkdir -p "$LLAMA_CPP_DIR"
cat > "$tmp/bin/git" <<'EOF'
#!/bin/sh
printf 'git: %s\n' "$*" >> "$BUILD_LOG"
exit "${GIT_FAIL:-0}"
EOF
cat > "$tmp/bin/cmake" <<'EOF'
#!/bin/sh
printf 'cmake: %s\n' "$*" >> "$BUILD_LOG"
EOF
chmod +x "$tmp/bin/git" "$tmp/bin/cmake"
"$root/shell/ai/update-llama.sh" -DGGML_CUDA=ON
[[ "$(<"$BUILD_LOG")" == *'-DGGML_CUDA=ON'* && "$(<"$BUILD_LOG")" == *'--parallel 7'* && "$(<"$BUILD_LOG")" != *GGML_METAL* ]] || fail 'build options are not portable'
: > "$BUILD_LOG"
reject env GIT_FAIL=1 "$root/shell/ai/update-llama.sh"
[[ "$(<"$BUILD_LOG")" != *cmake* ]] || fail 'build continued after failed pull'

# All shipped launchers can be read on a machine without llama.cpp installed.
AI_CONFIG_DIR="$root/config" "$ai" sync-models > /dev/null
json_check '.providers.llamacpp_m1.models | any(.id == "Qwen3.6-14B" and .contextWindow == 32768)' 'shipped 14B context comes from launcher'
json_check '.providers.llamacpp_m1.models | any(.id == "Qwen3.6-27B" and .reasoning == false)' 'shipped think launcher explicitly disables thinking'
equal "$(AI_CONFIG_DIR="$root/config" "$ai" variants llamacpp_m1/Qwen4-35b-a3b)" $'qwen4-35b-a3b-iq1.sh\nqwen4-35b-a3b-iq3.sh' 'Qwen4 IQ3 maps to its own launcher'

print 'PASS: ai-model registry, metadata, sync, settings, endpoints, ensure, wrappers, and build helper'
