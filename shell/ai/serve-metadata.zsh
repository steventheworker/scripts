# Read literal llama-server flags, never source/eval/execute a launcher.
# Output: gguf basename | context | reasoning(0/1) | port | API aliases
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
  print -r -- "$gguf|$context|$reasoning|$port|$api_aliases"
}
