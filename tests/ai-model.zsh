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

# Launchers grouped by target subfolder keep their relative path as the variant.
mkdir -p "$serve/target/sub dir"
cat > "$serve/target/sub dir/nested.sh" <<'EOF'
#!/bin/sh
llama-server -m Nested.gguf -a Nested -c 2048 --port 9009
EOF
chmod +x "$serve/target/sub dir/nested.sh"
print -r -- 'AI_MODELS+=("custom_gpu/Nested|target/sub dir/nested.sh")' >> "$AI_CONFIG_DIR/models.conf"
cp "$AI_CONFIG_DIR/models.conf" "$tmp/registry"
"$ai" sync-models > /dev/null
equal "$("$ai" variants custom_gpu/Nested)" 'target/sub dir/nested.sh' 'nested launcher keeps its relative path'
json_check '.providers.custom_gpu.models | any(.id == "Nested" and .contextWindow == 2048 and .reasoning == true)' 'nested launcher metadata'
json_check '.providers.custom_gpu.models | any(.id == "vendor/Example" and .contextWindow == 4096)' 'top-level launcher still syncs'
AI_LOCAL_MACHINE=custom_gpu "$ai" ensure custom_gpu/Nested > /dev/null
equal "$(tail -1 "$LAUNCH_LOG")" 'local:Nested' 'nested launcher is launched by relative path'
serving Other
TEST_REMOTE_MODEL=Nested "$ai" ensure custom_gpu/Nested > /dev/null
[[ "$(<"$SSH_LOG")" == *'target/sub\ dir/nested.sh'* ]] || fail 'remote nested path quoting'
rm -f "$LAUNCH_LOG"
serving vendor/Example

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

# A documented recommendation selects the level Pi starts that model at. Sync
# owns modelThinkingLevels keys of registered local models and nothing else.
cat > "$PI_CODING_AGENT_DIR/settings.json" <<'EOF'
{
  "defaultThinkingLevel": "high",
  "theme": "dark",
  "modelThinkingLevels": {
    "cloud/CloudModel": "low",
    "custom_gpu/vendor/Example": "low"
  }
}
EOF
print -r -- '#!/bin/sh
# pi-thinking-levels: minimal=low medium=high xhigh=xhigh
# pi-thinking-default: xhigh
llama-server -m New.gguf -a vendor/Example-think -c 8192 --port 9009' > "$serve/think.sh"
"$ai" sync-models > /dev/null
json_check '.providers.custom_gpu.models | any(.id == "vendor/Example-think"
  and .thinkingLevelMap.xhigh == "xhigh")' 'thinking default keeps the map'
equal "$(jq -r '.modelThinkingLevels["custom_gpu/vendor/Example-think"]' "$PI_CODING_AGENT_DIR/settings.json")" xhigh 'launcher thinking default reaches Pi'
equal "$(jq -r '.modelThinkingLevels["cloud/CloudModel"]' "$PI_CODING_AGENT_DIR/settings.json")" low 'unrelated per-model thinking level survives'
equal "$(jq -r '.modelThinkingLevels["custom_gpu/vendor/Example"] // "removed"' "$PI_CODING_AGENT_DIR/settings.json")" removed 'undeclared local thinking level is pruned'
equal "$(jq -r '.defaultThinkingLevel' "$PI_CODING_AGENT_DIR/settings.json")" high 'other pi settings survive sync'
equal "$("$ai" thinking custom_gpu/vendor/Example-think)" xhigh 'thinking verb reads per-model level'
equal "$("$ai" thinking custom_gpu/vendor/Example)" high 'thinking verb falls back to global default'
cp "$PI_CODING_AGENT_DIR/settings.json" "$tmp/settings-levels.json"
cp "$PI_CODING_AGENT_DIR/models.json" "$tmp/models-levels.json"
# xhigh is only selectable when the launcher maps it.
print -r -- '#!/bin/sh
# pi-thinking-default: xhigh
llama-server -m New.gguf -a vendor/Example-think -c 8192 --port 9009' > "$serve/think.sh"
reject "$ai" sync-models
[[ "$(<"$tmp/stderr")" == *pi-thinking-default* ]] || fail 'unmapped xhigh default diagnostic'
cmp -s "$tmp/models-levels.json" "$PI_CODING_AGENT_DIR/models.json" || fail 'invalid thinking default modified models.json'
cmp -s "$tmp/settings-levels.json" "$PI_CODING_AGENT_DIR/settings.json" || fail 'invalid thinking default modified settings.json'
for bad_default in 'max' 'zhigh' 'high high'; do
  print -r -- "#!/bin/sh
# pi-thinking-levels: minimal=low medium=high xhigh=xhigh
# pi-thinking-default: $bad_default
llama-server -m New.gguf -a vendor/Example-think -c 8192 --port 9009" > "$serve/think.sh"
  reject "$ai" sync-models
  [[ "$(<"$tmp/stderr")" == *pi-thinking-default* ]] || fail "thinking default diagnostic: $bad_default"
  cmp -s "$tmp/models-levels.json" "$PI_CODING_AGENT_DIR/models.json" || fail 'invalid thinking default modified models.json'
  cmp -s "$tmp/settings-levels.json" "$PI_CODING_AGENT_DIR/settings.json" || fail 'invalid thinking default modified settings.json'
done
for bad_launcher in '#!/bin/sh
# pi-thinking-levels: high=null xhigh=xhigh
# pi-thinking-default: high
llama-server -m New.gguf -a vendor/Example-think -c 8192 --port 9009' '#!/bin/sh
# pi-thinking-default: high
llama-server -m New.gguf -a vendor/Example-think -c 8192 --port 9009 --reasoning off' '#!/bin/sh
# pi-thinking-default: high
# pi-thinking-default: low
llama-server -m New.gguf -a vendor/Example-think -c 8192 --port 9009'; do
  print -r -- "$bad_launcher" > "$serve/think.sh"
  reject "$ai" sync-models
  [[ "$(<"$tmp/stderr")" == *pi-thinking-default* ]] || fail 'hidden/unavailable/repeated thinking default diagnostic'
  cmp -s "$tmp/models-levels.json" "$PI_CODING_AGENT_DIR/models.json" || fail 'rejected thinking default modified models.json'
  cmp -s "$tmp/settings-levels.json" "$PI_CODING_AGENT_DIR/settings.json" || fail 'rejected thinking default modified settings.json'
done
# Dropping the directive drops the stale override; unrelated levels stay.
cp "$tmp/think-plain" "$serve/think.sh"
"$ai" sync-models > /dev/null
equal "$(jq -r '.modelThinkingLevels["custom_gpu/vendor/Example-think"] // "removed"' "$PI_CODING_AGENT_DIR/settings.json")" removed 'removing thinking default prunes the key'
equal "$(jq -r '.modelThinkingLevels["cloud/CloudModel"]' "$PI_CODING_AGENT_DIR/settings.json")" low 'pruning keeps unrelated thinking levels'
# An unreadable settings.json aborts before either file is replaced.
cp "$PI_CODING_AGENT_DIR/models.json" "$tmp/before.json"
print -r -- '{not json' > "$PI_CODING_AGENT_DIR/settings.json"
reject "$ai" sync-models
unchanged
cp "$tmp/settings-levels.json" "$PI_CODING_AGENT_DIR/settings.json"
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
for escaping_row in 'local/Escape|../escape.sh' 'local/Escape|target/../../escape.sh' 'local/Absolute|/tmp/escape.sh'; do
  print -r -- "AI_MODELS=(\"$escaping_row\")" >> "$AI_CONFIG_DIR/models.conf"
  reject "$ai" sync-models
  [[ "$(<"$tmp/stderr")" == *'launcher path'* ]] || fail 'launcher path must stay inside the launcher directory'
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
equal "$(AI_LOCAL_MACHINE=custom_gpu "$ai" list | wc -l | tr -d ' ')" 9 'running display stays one line per setting'
serving unknown-model
equal "$(AI_LOCAL_MACHINE=custom_gpu "$ai" list | awk '/^llama.cpp server/ {print $NF}')" 'unknown-model' 'unregistered running model is displayed'
equal "$(AI_LOCAL_MACHINE=custom_gpu "$ai" list | wc -l | tr -d ' ')" 9 'list must not echo per-row scratch variables'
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

# q row reflects DEFAULT_LLM_QUERY_CLI; qmodel routes to the matching picker.
mkdir -p "$HOME/.config/shell_gpt" "$HOME/Library/Application Support/io.datasette.llm"
cat > "$HOME/.config/shell_gpt/sgpt-model.sh" <<'EOF'
#!/bin/sh
printf 'sgpt:%s\n' "$*"
EOF
chmod +x "$HOME/.config/shell_gpt/sgpt-model.sh"
print -r -- 'DEFAULT_MODEL=openai/sgpt-model' > "$HOME/.config/shell_gpt/.sgptrc"
[[ "$("$ai" list)" == *'q (DEFAULT_LLM_QUERY_CLI="llm")'* ]] || fail 'q row shows the active query CLI'
equal "$(DEFAULT_LLM_QUERY_CLI=sgpt "$ai" list | awk '/^q \(/ {print $NF}')" 'openai/sgpt-model' 'q row reads the sgpt default model'
equal "$(DEFAULT_LLM_QUERY_CLI=sgpt "$root/shell/ai/qmodel" my-profile)" 'sgpt:my-profile' 'qmodel routes to sgpt-model'
reject env DEFAULT_LLM_QUERY_CLI=bogus "$root/shell/ai/qmodel"
cat > "$tmp/bin/llm" <<'EOF'
#!/bin/sh
case "$1 $2" in
  "openai endpoint") printf '[{"model_id":"gpt-x","aliases":["gx"]}]\n' ;;
  "models list") case "$4" in gpt-x) printf '[{"model_id":"gpt-x"}]\n' ;; *) printf '[]\n' ;; esac ;;
  "models default") printf '%s\n' "$3" > "$HOME/Library/Application Support/io.datasette.llm/default_model.txt" ;;
esac
EOF
chmod +x "$tmp/bin/llm"
"$root/shell/ai/qmodel" gpt-x > /dev/null
equal "$(<"$HOME/Library/Application Support/io.datasette.llm/default_model.txt")" 'gpt-x' 'qmodel switches the llm default model'
equal "$("$ai" list | awk '/^q \(/ {print $NF}')" 'gpt-x' 'q row reads the llm default model'
reject "$root/shell/ai/qmodel" unknown-model

# llama-model discovers launchers nested under target subfolders.
mkdir -p "$tmp/shell" "$tmp/lm-serve/target/nested" "$tmp/lm-serve/other"
cp -R "$root/shell/ai" "$tmp/shell/ai"
print -r -- '#!/bin/zsh' > "$tmp/shell/ai/kill-llama.sh"
printf '#!/bin/sh\ntouch "$LM_RAN"\n' > "$tmp/lm-serve/target/nested/lm.sh"
printf '#!/bin/sh\ntouch "$LM_RAN"\n' > "$tmp/lm-serve/other/second.sh"
printf 'decoy\n' > "$tmp/lm-serve/notes.txt"
LM_RAN="$tmp/lm-ran" AI_CONFIG_DIR="$AI_CONFIG_DIR" AI_SERVE_DIR="$tmp/lm-serve" \
  zsh -c 'printf "\n" | TERM=dumb zsh "$1"' test "$tmp/shell/ai/llama-model" > "$tmp/llama-model.out" 2>&1 || fail 'llama-model failed on nested launchers'
[[ -e "$tmp/lm-ran" ]] || fail 'llama-model did not run the selected nested launcher'
[[ "$(<"$tmp/llama-model.out")" == *'other/second.sh'* && "$(<"$tmp/llama-model.out")" == *'target/nested/lm.sh'* ]] || fail 'llama-model menu must list nested launchers by relative path'
[[ "$(<"$tmp/llama-model.out")" != *notes.txt* ]] || fail 'llama-model listed a non-.sh file'
mkdir -p "$tmp/lm-empty"
reject env AI_CONFIG_DIR="$AI_CONFIG_DIR" AI_SERVE_DIR="$tmp/lm-empty" HOME="$HOME" TERM=dumb zsh "$tmp/shell/ai/llama-model"
[[ "$(<"$tmp/stdout")" == *'No scripts matching'* ]] || fail 'empty launcher directory diagnostic'

# Every shipped row now generates a separate Pi model with a matching alias.
AI_CONFIG_DIR="$root/config" "$ai" sync-models > /dev/null
json_check '[.providers.m1.models[], .providers.m4.models[]] | length == 18' 'all 18 launchers must remain independently selectable'
json_check '.providers.m4.models | any(.id == "ling3-tiny-q6" and .contextWindow == 65536 and .reasoning == true)' 'shipped launcher metadata comes from its script'
json_check '.providers.m1.models | any(.id == "inkling2-mini-iq3" and .contextWindow == 32768)' 'nested target launcher context comes from launcher'
json_check '.providers.m1.models | any(.id == "qwen4-35b-a3b-unbound-iq3" and .contextWindow == 32768)' 'unbound launcher context comes from launcher'
equal "$(AI_CONFIG_DIR="$root/config" "$ai" variants m1/qwen4-35b-a3b-unbound-iq3)" 'apple-silicon-16gb/qwen4-35b-a3b-unbound-iq3.sh' 'IQ3 has its own ID/launcher'

while IFS='|' read -r key model; do
  [[ "$model" == (m1|m4)/* ]] || continue
  [[ -n "$(AI_CONFIG_DIR="$root/config" "$ai" variants "$model")" ]] || fail "example selection is not registered: $model"
done < "$root/config/ai-settings.example"

print 'PASS: two-field registry, provider/machine validation, alias-aware serving, settings, and portable helpers'
