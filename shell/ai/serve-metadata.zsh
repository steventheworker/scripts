# Read literal llama-server flags, never source/eval/execute a launcher.
# Output: gguf basename | context | reasoning(0/1) | port | API aliases | Pi thinking levels | Pi thinking default
# This is intentionally not a shell interpreter: calculated arguments must be
# replaced with literal values in the launcher before they can be synced.
serve_metadata() {
  emulate -L zsh
  setopt localoptions pipefail
  local file="$1" text token option value gguf="" context="" port=8080
  local reasoning=1 mode=auto budget=-1 kwargs='{}' api_aliases="" i models=0
  local -a tokens
  [[ -r "$file" ]] || { err "missing launcher: $file"; return 1; }
  text="$(<"$file")"
  # Z:C: discards shell comments and handles quotes and line continuations;
  # Q removes quoting without expanding variables or command substitutions.
  tokens=("${(@Q)${(Z:C:)text}}")
  for ((i=1; i<=${#tokens}; i++)); do
    token="${tokens[i]}"
    option="${token%%=*}"
    case "$option" in
      -m|--model|-a|--alias|-c|--ctx-size|--port|--reasoning|--reasoning-budget|--chat-template-kwargs) ;;
      *) continue ;;
    esac
    if [[ "$token" == *=* ]]; then
      value="${token#*=}"
    else
      ((i++))
      value="${tokens[i]:-}"
    fi
    [[ -n "$value" ]] || { err "$file: missing value for $option"; return 1; }
    case "$option" in
      -m|--model) gguf="${value:t}"; ((models++)) ;;
      -a|--alias) api_aliases="${api_aliases:+$api_aliases,}$value" ;;
      -c|--ctx-size) context="$value" ;;
      --port) port="$value" ;;
      --reasoning) mode="$value" ;;
      --reasoning-budget) budget="$value" ;;
      --chat-template-kwargs) kwargs="$value" ;;
    esac
  done
  if (( models != 1 )) || [[ "$gguf" != *.gguf || "$gguf" == *[\$\`\|]* ]]; then
    err "$file: expected one literal --model/-m GGUF filename"
    return 1
  fi
  if [[ "$api_aliases" == *[\$\`\|]* || "$api_aliases" == *$'\n'* ]]; then
    err "$file: use literal --alias/-a values (no shell calculations)"
    return 1
  fi
  if [[ "$context" != <-> ]] || (( context < 1 )); then
    err "$file: use a literal positive --ctx-size/-c (auto context cannot be inferred)"
    return 1
  fi
  if [[ "$port" != <-> ]] || (( port < 1 || port > 65535 )); then
    err "$file: invalid literal --port: $port"
    return 1
  fi
  if [[ "$mode" != (on|off|auto) || "$budget" != (-1|<->) ]]; then
    err "$file: cannot infer reasoning from --reasoning/--reasoning-budget"
    return 1
  fi
  local thinking
  thinking="$(jq -esr '
    (if length == 1 then .[0] else error("expected one JSON object") end)
    | if type != "object" then error("expected object")
    elif has("enable_thinking") then
      if .enable_thinking == false then "off"
      elif .enable_thinking == true then "on"
      else error("enable_thinking must be boolean") end
    else "auto" end
  ' <<< "$kwargs")" || { err "$file: invalid literal --chat-template-kwargs"; return 1; }
  # Without an explicit disable flag, retain the server/model's default
  # reasoning behavior. This is not GGUF capability detection.
  [[ "$mode" == off || "$budget" == 0 || "$thinking" == off ]] && reasoning=0
  # Pi picks a level from off..high and sends it as the provider effort value;
  # xhigh and max only appear when mapped. A template that rejects a level
  # fails the request, so the launcher declares the levels Pi may send:
  #   # pi-thinking-levels: minimal=low medium=high xhigh=xhigh
  # It may also name the startup level sync selects for this model:
  #   # pi-thinking-default: xhigh
  local line trimmed pairs="" default_level="" thinking_map='{}'
  for line in "${(@f)text}"; do
    trimmed="${line#"${line%%[![:space:]]*}"}"
    [[ "$trimmed" == '#'* ]] || continue
    trimmed="${trimmed#\#}"
    trimmed="${trimmed#"${trimmed%%[![:space:]]*}"}"
    case "$trimmed" in
      pi-thinking-levels:*)
        [[ -z "$pairs" ]] || { err "$file: repeated pi-thinking-levels directive"; return 1; }
        pairs="${trimmed#*:}"
        ;;
      pi-thinking-default:*)
        [[ -z "$default_level" ]] || { err "$file: repeated pi-thinking-default directive"; return 1; }
        default_level="${trimmed#*:}"
        default_level="${default_level#"${default_level%%[![:space:]]*}"}"
        default_level="${default_level%"${default_level##*[![:space:]]}"}"
        ;;
    esac
  done
  if [[ -n "${pairs//[[:space:]]/}" ]]; then
    local -A seen_level
    local pair level effort
    for pair in ${=pairs}; do
      [[ "$pair" == *=* && "${pair#*=}" != *=* ]] || {
        err "$file: pi-thinking-levels needs level=value, got: $pair"; return 1
      }
      level="${pair%%=*}"; effort="${pair#*=}"
      [[ "$level" == (off|minimal|low|medium|high|xhigh|max) ]] || {
        err "$file: unknown Pi thinking level in pi-thinking-levels: $level"; return 1
      }
      [[ -z "${seen_level[$level]:-}" ]] || { err "$file: duplicate Pi thinking level: $level"; return 1; }
      seen_level[$level]=1
      [[ "$effort" != "" && "$effort" != *[\$\`\|[:space:]]* ]] || {
        err "$file: invalid effort value for $level in pi-thinking-levels: $effort"; return 1
      }
    done
    thinking_map="$(jq -cn --arg pairs "$pairs" '
      $pairs | split(" ") | map(select(length > 0) | split("=")
        | {key: .[0], value: (if .[1] == "null" then null else .[1] end)})
      | from_entries
    ')" || { err "$file: invalid pi-thinking-levels directive"; return 1; }
  fi
  if [[ -n "$default_level" ]]; then
    [[ "$default_level" == (off|minimal|low|medium|high|xhigh|max) ]] || {
      err "$file: unknown Pi thinking level in pi-thinking-default: $default_level"; return 1
    }
    if (( reasoning == 0 )) && [[ "$default_level" != off ]]; then
      err "$file: pi-thinking-default: $default_level needs reasoning enabled"; return 1
    fi
    # A level is selectable only when Pi offers it: mapped levels need a string
    # effort, and xhigh/max exist only through a mapping.
    local available
    available="$(jq -rn --argjson m "$thinking_map" --arg lvl "$default_level" '
      if ($m | has($lvl)) then ($m[$lvl] != null)
      elif ($lvl == "xhigh" or $lvl == "max") then false
      else true end
    ')" || { err "$file: invalid pi-thinking-levels directive"; return 1; }
    [[ "$available" == true ]] || {
      err "$file: pi-thinking-default: $default_level is not available to Pi for this model"; return 1
    }
  fi
  print -r -- "$gguf|$context|$reasoning|$port|$api_aliases|$thinking_map|$default_level"
}
