#!/usr/bin/env zsh
# Hermetic regression tests: all launches, SSH, HTTP and process management are mocked.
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
export LAUNCH_LOG="$tmp/launch.log"
export MODELS_STATE="$tmp/server-models.json"
unset AI_SERVE_DIR
mkdir -p "$HOME/.ssh" "$AI_CONFIG_DIR/llama.cpp-server" "$PI_CODING_AGENT_DIR" "$tmp/bin"
touch "$AI_CONFIG_DIR/LOCALHOST_AI_MACHINE_NAME"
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
serving() { jq -n --arg id "$1" '{data:[{id:$id}]}' > "$MODELS_STATE"; }

cat > "$AI_CONFIG_DIR/models.conf" <<'EOF'
AI_MACHINES=(
  "custom_gpu|gpu-alias|gpu.example|tools/serve dir"
  "explicit_provider|other-alias|other.example"
  "local||127.0.0.1"
)
AI_MODELS=(
  "custom_gpu/vendor/Example|quant four.sh"
  "custom_gpu/vendor/Example-think|think.sh"
  "explicit_provider/Other|other.sh"
  "local/Local|local.sh"
)
EOF
cp "$AI_CONFIG_DIR/models.conf" "$tmp/registry"
cat > "$serve/quant four.sh" <<'EOF'
#!/bin/sh
# --model decoy.gguf -c 999999 --alias decoy --reasoning on --port 1
touch "$METADATA_EXECUTED"
llama-server \
  --model "$HOME/models/Shared Q4.gguf" \
  --alias vendor/Example \
  --ctx-size 4096 \
  --port 9009 \
  --reasoning off
EOF
cat > "$serve/think.sh" <<'EOF'
#!/bin/sh
touch "$METADATA_EXECUTED"
llama-server \
  --model="$HOME/models/Shared Q4.gguf" \
  --alias=vendor/Example-think \
  -c=8192 \
  --port=9009 \
  --chat-template-kwargs='{"enable_thinking":true}'
EOF
cat > "$serve/other.sh" <<'EOF'
#!/bin/sh
llama-server -m /models/Other.gguf --alias ' compat, Other ' -a extra-compat -c 2048 --reasoning-budget 0
EOF
cat > "$serve/local.sh" <<'EOF'
#!/bin/sh
llama-server -m '/models/Local #1.gguf' -a Local -c 3072 --port 9010 --chat-template-kwargs '{"enable_thinking": false}'
EOF
cat > "$tmp/bin/curl" <<'EOF'
#!/bin/sh
cat "$MODELS_STATE"
EOF
cat > "$tmp/bin/ssh" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "$SSH_LOG"
case "$*" in
  *'curl -fsS'*) cat "$MODELS_STATE" ;;
  *)
    printf 'remote:%s\n' "$TEST_REMOTE_MODEL" >> "$LAUNCH_LOG"
    jq -n --arg id "$TEST_REMOTE_MODEL" '{data:[{id:$id}]}' > "$MODELS_STATE"
    ;;
esac
EOF
cat > "$tmp/bin/llama-server" <<'EOF'
#!/bin/sh
set -eu
alias=''
while [ "$#" -gt 0 ]; do
  case "$1" in
    --alias|-a) alias="$2"; shift ;;
    --alias=*) alias="${1#*=}" ;;
  esac
  shift
done
printf 'local:%s\n' "$alias" >> "$LAUNCH_LOG"
jq -n --arg id "$alias" '{data:[{id:$id}]}' > "$MODELS_STATE"
EOF
cat > "$tmp/bin/scutil" <<'EOF'
#!/bin/sh
exit 1
EOF
cat > "$tmp/bin/hostname" <<'EOF'
#!/bin/sh
printf '%s\n' "${TEST_HOSTNAME:-test-client}"
EOF
cat > "$tmp/bin/pgrep" <<'EOF'
#!/bin/sh
exit 1
EOF
cat > "$tmp/bin/pkill" <<'EOF'
#!/bin/sh
exit 0
EOF
chmod +x "$tmp/bin/"* "$serve/"*.sh
print -r -- 'Host gpu-alias' > "$HOME/.ssh/config"
serving vendor/Example

# Two-field rows: providers are machine keys, not SSH aliases or hostnames.
"$ai" sync-models > /dev/null
json_check '.providers | keys == ["custom_gpu", "explicit_provider", "local"]' 'provider IDs must equal machine keys'
json_check '.providers.custom_gpu | .baseUrl == "http://gpu.example:9009/v1" and .api == "openai-completions" and .apiKey == "llama.cpp"' 'new provider defaults'
json_check '.providers.custom_gpu.models | sort_by(.id) == [
  {id:"vendor/Example", contextWindow:4096, reasoning:false, input:["text"]},
  {id:"vendor/Example-think", contextWindow:8192, reasoning:true, input:["text"]}
]' 'variants must not merge IDs or capabilities'
json_check '.providers.explicit_provider | .baseUrl == "http://other.example:8080/v1" and .models[0].reasoning == false' 'default port, alias lists, and zero reasoning budget'
json_check '.providers.local.models[0].reasoning == false' 'template disables reasoning'
equal "$("$ai" variants custom_gpu/vendor/Example)" 'quant four.sh' 'ID selects one script'
equal "$("$ai" variants custom_gpu/vendor/Example-think)" 'think.sh' 'second configuration has its own ID'
equal "$("$ai" models | grep -cxF custom_gpu/vendor/Example-think)" 1 'new ID is selectable exactly once'
equal "$("$ai" endpoint custom_gpu/vendor/Example)" 'http://gpu.example:9009' 'remote port comes from launcher'
equal "$(AI_LOCAL_MACHINE=custom_gpu "$ai" endpoint custom_gpu/vendor/Example)" 'http://127.0.0.1:9009' 'local override uses the provider/machine key'
equal "$(env -u AI_LOCAL_MACHINE TEST_HOSTNAME=CUSTOM_GPU "$ai" endpoint custom_gpu/vendor/Example)" 'http://127.0.0.1:9009' 'hostname detection matches the machine key case-insensitively'
equal "$(env -u AI_LOCAL_MACHINE TEST_HOSTNAME=gpu-alias "$ai" endpoint custom_gpu/vendor/Example)" 'http://gpu.example:9009' 'blank local-name file falls back to hostname, not SSH alias'
printf '%s\n' custom_gpu > "$AI_CONFIG_DIR/LOCALHOST_AI_MACHINE_NAME"
equal "$(env -u AI_LOCAL_MACHINE TEST_HOSTNAME=gpu-alias "$ai" endpoint custom_gpu/vendor/Example)" 'http://127.0.0.1:9009' 'local-name file overrides hostname detection'
equal "$(AI_LOCAL_MACHINE=explicit_provider "$ai" endpoint explicit_provider/Other)" 'http://127.0.0.1:8080' 'environment override takes precedence over local-name file'
equal "$("$ai" endpoint local/Local)" 'http://127.0.0.1:9010' 'local provider needs no hostname override'
[[ ! -e "$METADATA_EXECUTED" && ! -e "$LAUNCH_LOG" ]] || fail 'metadata inspection executed a launcher'

# Editing only a launcher refreshes only its own metadata.
cp "$serve/think.sh" "$tmp/think-launcher"
print -r -- 'llama-server -m New.gguf -a vendor/Example-think -c 16384 --port 9009 --reasoning-budget 0' > "$serve/think.sh"
"$ai" sync-models > /dev/null
json_check '.providers.custom_gpu.models | any(.id == "vendor/Example-think" and .contextWindow == 16384 and .reasoning == false)' 'launcher edits must refresh metadata'
json_check '.providers.custom_gpu.models | any(.id == "vendor/Example" and .contextWindow == 4096)' 'other configuration metadata must not change'
cp "$tmp/think-launcher" "$serve/think.sh"
"$ai" sync-models > /dev/null

# A launcher declares the Pi thinking levels its chat template accepts, so sync
# exposes xhigh and avoids sending levels the template rejects.
cp "$serve/think.sh" "$tmp/think-plain"
print -r -- '#!/bin/sh
# pi-thinking-levels: minimal=low medium=high xhigh=xhigh
llama-server -m New.gguf -a vendor/Example-think -c 8192 --port 9009' > "$serve/think.sh"
"$ai" sync-models > /dev/null
json_check '.providers.custom_gpu.models | any(.id == "vendor/Example-think"
  and .thinkingLevelMap == {minimal:"low", medium:"high", xhigh:"xhigh"})' 'launcher thinking levels reach Pi'
json_check '.providers.custom_gpu.models | any(.id == "vendor/Example" and (has("thinkingLevelMap") | not))' 'launchers without the directive gain no map'
cp "$PI_CODING_AGENT_DIR/models.json" "$tmp/levels-good.json"
for bad_levels in 'zhigh=low' 'high=' 'high=a=b' 'high=lo w'; do
  print -r -- "#!/bin/sh
# pi-thinking-levels: $bad_levels
llama-server -m New.gguf -a vendor/Example-think -c 8192 --port 9009" > "$serve/think.sh"
  reject "$ai" sync-models
  [[ "$(<"$tmp/stderr")" == *pi-thinking-levels* ]] || fail "thinking level diagnostic: $bad_levels"
  cmp -s "$tmp/levels-good.json" "$PI_CODING_AGENT_DIR/models.json" || fail 'invalid thinking levels modified models.json'
done
cp "$tmp/think-plain" "$serve/think.sh"
"$ai" sync-models > /dev/null

# Provider auth/URLs/compat, model extras and unrelated providers survive sync.
jq '.providers.cloud = {baseUrl:"https://cloud.example/v1", models:[{id:"CloudModel"}]}
  | .providers.custom_gpu.apiKey = "keep-me"
  | .providers.custom_gpu.baseUrl = "https://proxy.example/v1"
  | .providers.custom_gpu.headers = {"X-Test":"keep"}
  | .providers.custom_gpu.models[0] += {name:"Custom name", maxTokens:1234, compat:{supportsStore:false}}' \
  "$PI_CODING_AGENT_DIR/models.json" > "$tmp/edited.json"
mv "$tmp/edited.json" "$PI_CODING_AGENT_DIR/models.json"
"$ai" sync-models > /dev/null
json_check '.providers.cloud.models[0].id == "CloudModel" and .providers.custom_gpu.apiKey == "keep-me" and .providers.custom_gpu.baseUrl == "https://proxy.example/v1" and .providers.custom_gpu.headers["X-Test"] == "keep"' 'provider/unrelated data preservation'
json_check '.providers.custom_gpu.models[0] | .name == "Custom name" and .maxTokens == 1234 and .compat.supportsStore == false' 'model extras preservation'
cp "$PI_CODING_AGENT_DIR/models.json" "$tmp/before.json"
"$ai" sync-models > /dev/null
unchanged
equal "$("$ai" models | grep -cxF cloud/CloudModel)" 1 'cloud models need no AI_MACHINES entry'
"$ai" ensure cloud/CloudModel
[[ ! -e "$LAUNCH_LOG" ]] || fail 'cloud selection attempted a local launch'

# Invalid metadata, aliases, IDs and endpoints cannot partially update Pi.
cp "$serve/quant four.sh" "$tmp/launcher"
print -r -- 'llama-server -m Example.gguf -a vendor/Example -c "$CALCULATED_CONTEXT"' > "$serve/quant four.sh"
reject "$ai" sync-models
[[ "$(<"$tmp/stderr")" == *'literal positive --ctx-size/-c'* ]] || fail 'missing context diagnostic'
unchanged
print -r -- 'llama-server -m Example.gguf -a vendor/Example -c 4096 --port 9009 --chat-template-kwargs not-json' > "$serve/quant four.sh"
reject "$ai" sync-models
unchanged
for alias_flag in '' '--alias wrong-name' '--alias $DYNAMIC_ALIAS'; do
  print -r -- "llama-server -m Example.gguf -c 4096 --port 9009 $alias_flag" > "$serve/quant four.sh"
  reject "$ai" sync-models
  [[ "$(<"$tmp/stderr")" == *--alias* ]] || fail 'alias validation diagnostic'
  unchanged
done
print -r -- 'llama-server -m Example.gguf -a vendor/Example -c 4096 --port 9011' > "$serve/quant four.sh"
reject "$ai" sync-models
[[ "$(<"$tmp/stderr")" == *'multiple endpoints'* ]] || fail 'mixed endpoints must fail clearly'
unchanged
rm "$serve/quant four.sh"
reject "$ai" sync-models
unchanged
cp "$tmp/launcher" "$serve/quant four.sh"
print -r -- 'AI_MODELS+=("custom_gpu/vendor/Example|think.sh")' >> "$AI_CONFIG_DIR/models.conf"
reject "$ai" sync-models
[[ "$(<"$tmp/stderr")" == *'duplicate model ID'* ]] || fail 'duplicate IDs must not silently coalesce'
unchanged
cp "$tmp/registry" "$AI_CONFIG_DIR/models.conf"
print -r -- 'AI_MACHINES+=("custom_gpu|duplicate-alias|duplicate.example")' >> "$AI_CONFIG_DIR/models.conf"
reject "$ai" sync-models
[[ "$(<"$tmp/stderr")" == *'duplicate machine'* ]] || fail 'duplicate machine keys must fail clearly'
unchanged
cp "$tmp/registry" "$AI_CONFIG_DIR/models.conf"
for unknown_provider in typo gpu-alias gpu.example cloud; do
  print -r -- "AI_MODELS+=(\"$unknown_provider/vendor/Example|quant four.sh\")" >> "$AI_CONFIG_DIR/models.conf"
  reject "$ai" sync-models
  [[ "$(<"$tmp/stderr")" == *"unknown provider '$unknown_provider'"*AI_MACHINES* ]] || fail 'unknown provider must identify the missing AI_MACHINES key'
  unchanged
  reject env PI_CODING_AGENT_DIR="$tmp/no-pi" "$ai" sync-models
  [[ ! -e "$tmp/no-pi" ]] || fail 'invalid provider created Pi output on first sync'
  reject "$ai" ensure custom_gpu/vendor/Example
  [[ ! -e "$LAUNCH_LOG" ]] || fail 'invalid registry attempted a launch'
  cp "$tmp/registry" "$AI_CONFIG_DIR/models.conf"
done
for invalid_row in \
  'local/Local|local|local.sh' \
  'local/Local|local|old-variant|local.sh|Local.gguf|100|1' \
  '/Local|local.sh' 'local/|local.sh' 'local/Local|' 'local/Local|local.sh|'; do
  print -r -- "AI_MODELS=(\"$invalid_row\")" >> "$AI_CONFIG_DIR/models.conf"
  reject "$ai" sync-models
  [[ "$(<"$tmp/stderr")" == *'provider/model-id|script'* ]] || fail 'malformed or legacy row diagnostic'
  unchanged
  cp "$tmp/registry" "$AI_CONFIG_DIR/models.conf"
done
for invalid_json in 'not JSON' '{} {}'; do
  print -r -- "$invalid_json" > "$PI_CODING_AGENT_DIR/models.json"
  reject "$ai" sync-models
  [[ "$(<"$PI_CODING_AGENT_DIR/models.json")" == "$invalid_json" ]] || fail 'invalid existing JSON must stay untouched'
done
cp "$tmp/before.json" "$PI_CODING_AGENT_DIR/models.json"

# Same GGUF, different aliases: ensure must switch, not claim already serving.
reject "$ai" ensure custom_gpu/vendor/Example think.sh
[[ "$(AI_LOCAL_MACHINE=custom_gpu "$ai" ensure custom_gpu/vendor/Example)" == 'already serving '* ]] || fail 'exact alias must be reused'
[[ ! -e "$METADATA_EXECUTED" && ! -e "$LAUNCH_LOG" ]] || fail 'already-serving probe launched a model'
AI_LOCAL_MACHINE=custom_gpu "$ai" ensure custom_gpu/vendor/Example-think > /dev/null
equal "$(tail -1 "$LAUNCH_LOG")" 'local:vendor/Example-think' 'same-GGUF variant must start its own launcher'
equal "$(AI_LOCAL_MACHINE=custom_gpu "$ai" list | awk '/^llama.cpp server/ {print $NF}')" 'custom_gpu/vendor/Example-think' 'running display preserves full slash-containing API ID'
AI_LOCAL_MACHINE=custom_gpu "$ai" ensure custom_gpu/vendor/Example > /dev/null
equal "$(tail -1 "$LAUNCH_LOG")" 'local:vendor/Example' 'ID prefix must not match another alias'
cp "$LAUNCH_LOG" "$tmp/launched-before"
print -r -- '{"data":[{"id":"compat","aliases":["vendor/Example"]}]}' > "$MODELS_STATE"
[[ "$(AI_LOCAL_MACHINE=custom_gpu "$ai" ensure custom_gpu/vendor/Example)" == 'already serving '* ]] || fail 'API aliases array must be recognized'
cmp -s "$LAUNCH_LOG" "$tmp/launched-before" || fail 'secondary-alias probe restarted the server'
TEST_REMOTE_MODEL=vendor/Example-think "$ai" ensure custom_gpu/vendor/Example-think > /dev/null
equal "$(tail -1 "$LAUNCH_LOG")" 'remote:vendor/Example-think' 'remote same-GGUF switch checks alias'
[[ "$(<"$SSH_LOG")" == *'tools/serve\ dir/think.sh'* ]] || fail 'remote path quoting'
[[ "$("$ai" ensure custom_gpu/vendor/Example-think)" == *'already serving '* ]] || fail 'remote alias probe must reuse matching server'

# Goto is a normal ai-settings row; stale legacy files must have no influence.
cat > "$AI_CONFIG_DIR/ai-settings" <<'EOF'
# preserve this comment
goto|custom_gpu/vendor/Example
wf.gatherer|cloud/CloudModel
literal|$(touch should-not-run)
EOF
print -r -- 'cloud/StaleGoto' > "$AI_CONFIG_DIR/gotomodel"
equal "$("$ai" get wf.gatherer)" 'cloud/CloudModel' 'settings source'
equal "$("$ai" get literal)" '$(touch should-not-run)' 'settings must not be evaluated'
equal "$("$ai" get goto)" 'custom_gpu/vendor/Example' 'ai-settings is authoritative for goto'
"$ai" set goto local/Local
equal "$("$ai" get goto)" 'local/Local' 'goto writes unified state'
grep -qxF 'goto|local/Local' "$AI_CONFIG_DIR/ai-settings" || fail 'goto selection is not in ai-settings'
[[ "$(<"$AI_CONFIG_DIR/gotomodel")" == 'cloud/StaleGoto' ]] || fail 'legacy file must not be written'
rm "$AI_CONFIG_DIR/gotomodel"
"$ai" set goto custom_gpu/vendor/Example-think
[[ ! -e "$AI_CONFIG_DIR/gotomodel" ]] || fail 'set goto recreated retired file'
"$ai" set wf.gatherer local/Local
"$ai" set wf.gatherer custom_gpu/vendor/Example
equal "$(grep -c '^wf.gatherer|' "$AI_CONFIG_DIR/ai-settings")" 1 'state updates replace existing key'
equal "$("$ai" endpoint wf.gatherer)" 'http://gpu.example:9009' 'endpoint accepts setting keys'
grep -q '^# preserve this comment$' "$AI_CONFIG_DIR/ai-settings" || fail 'state update lost comments'
reject "$ai" get not-configured
mkdir "$tmp/old-state-only"
print -r -- 'cloud/StaleGoto' > "$tmp/old-state-only/gotomodel"
reject env AI_CONFIG_DIR="$tmp/old-state-only" "$ai" get goto
mv "$AI_CONFIG_DIR/models.conf" "$tmp/registry-disabled"
equal "$("$ai" get goto)" 'custom_gpu/vendor/Example-think' 'get goto must not depend on registry'
"$ai" set delegate cloud/CloudModel
mv "$tmp/registry-disabled" "$AI_CONFIG_DIR/models.conf"

# Sourced wrappers resolve any checkout (including spaces) and share state.
mkdir -p "$tmp/another checkout/shell"
cp -R "$root/shell/ai" "$tmp/another checkout/shell/ai"
zsh -fc 'source "$1/shell/ai/ai-aliases.sh"; [[ "$_AI_SHELL_DIR" == "${1:A}/shell/ai" ]] || exit 1; gotomodel explicit_provider/Other >/dev/null; eval "ai-model get goto" >/dev/null' test "$tmp/another checkout"
equal "$("$ai" get goto)" 'explicit_provider/Other' 'gotomodel shares ai-settings'
[[ ! -e "$AI_CONFIG_DIR/gotomodel" ]] || fail 'gotomodel recreated retired file'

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

# Every shipped row now generates a separate Pi model with a matching alias.
AI_CONFIG_DIR="$root/config" "$ai" sync-models > /dev/null
json_check '[.providers.m1.models[], .providers.m4.models[]] | length == 18' 'all 18 launchers must remain independently selectable'
json_check '.providers.m4.models | any(.id == "Ling-3.0-tiny" and .contextWindow == 140000 and .reasoning == false)' 'base Ling uses only its own metadata'
json_check '.providers.m4.models | any(.id == "Ling-3.0-tiny-think" and .contextWindow == 65536 and .reasoning == true)' 'thinking Ling uses only its own metadata'
json_check '.providers.m1.models | any(.id == "Qwen3.6-14B" and .contextWindow == 32768)' 'shipped 14B context comes from launcher'
json_check '.providers.m1.models | any(.id == "Qwen3.6-27B-think" and .reasoning == false)' 'existing think launcher flags are preserved'
equal "$(AI_CONFIG_DIR="$root/config" "$ai" variants m1/Qwen4-35b-a3b-iq3)" 'qwen4-35b-a3b-iq3.sh' 'IQ3 has its own ID/launcher'

while IFS='|' read -r key model; do
  [[ "$model" == (m1|m4)/* ]] || continue
  [[ -n "$(AI_CONFIG_DIR="$root/config" "$ai" variants "$model")" ]] || fail "example selection is not registered: $model"
done < "$root/config/ai-settings.example"

print 'PASS: two-field registry, provider/machine validation, alias-aware serving, settings, and portable helpers'
