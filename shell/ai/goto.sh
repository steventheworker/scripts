# Locate a requested symbol/behavior, then open the result in nvim at its exact line.
goto() {
  emulate -L zsh
  setopt localoptions pipefail

  if (( $# == 0 )); then
    print -u2 'Usage: goto "description of the code location"'
    return 2
  fi

  local skill_file="$HOME/.pi/agent/skills/goto/SKILL.md"
  local extension_file="$HOME/scripts/.pi/extensions/goto.ts"
  local model_state_file="$HOME/scripts/config/gotomodel"
  local output_file="${TMPDIR:-/tmp}/goto.$$.${RANDOM}.out"
  local status_file="${output_file}.status"
  local settled_file="${output_file}.settled"
  local release_file="${output_file}.release"
  local tmux_session="goto" tmux_index=1
  local request="$*"
  local goto_json fallback_path fallback_line target line compact_target goto_model=""
  local pi_status wait_count=0

  # Keep the detached runner easy to attach to, like the `a` alias's pi,
  # pi1, pi2 naming scheme.
  while command tmux has-session -t "$tmux_session" 2>/dev/null; do
    tmux_session="goto${tmux_index}"
    (( tmux_index++ ))
  done

  if [[ ! -f "$skill_file" || ! -f "$extension_file" ]]; then
    print -u2 "goto: missing skill or extension: $skill_file / $extension_file"
    return 1
  fi

  # A selected model is stored globally in ai/gotomodel. Without that file,
  # leave --model off so Pi uses its configured default model.
  if [[ -f "$model_state_file" ]]; then
    IFS= read -r goto_model < "$model_state_file" || true
    if [[ -z "$goto_model" ]]; then
      print -u2 "goto: selected model file is empty: $model_state_file"
      return 1
    fi
  fi

  # Run Pi's actual interactive TUI in a detached, uniquely named tmux session.
  # The extension marks agent_settled while Pi is still alive. We capture the
  # rendered TUI at that point, then send Ctrl-D to make the one-shot run exit.
  local runner='
    emulate -L zsh
    export GOTO_SETTLED_FILE="$5"
    local goto_model="$7"
    local -a pi_model_args=() pi_thinking_args=()
    if [[ -n "$goto_model" ]]; then
      pi_model_args=(--model "$goto_model")
    fi
    # The Swift chat template only exposes medium/low/xhigh reasoning effort
    # (it remaps high -> xhigh and defaults to xhigh), so do not let it inherit
    # the default high thinking level; the model card recommends medium.
    if [[ "$goto_model" == */Swift ]]; then
      pi_thinking_args=(--thinking medium)
    fi
    command pi "${pi_model_args[@]}" "${pi_thinking_args[@]}" \
      --tui-mode regular \
      --extension "$1" \
      --skill "$2" \
      --append-system-prompt "Goto output contract: after searching, return exactly one line of valid JSON prefixed with GOTO_JSON:. No explanation, Markdown, code fence, or extra text." \
      -- \
      "@$2" \
      "Follow the goto skill. Locate this request in the current repository: $3. Your final response must be exactly one GOTO_JSON line."
    local pi_status=$?
    print -r -- "$pi_status" >| "$4"
    while [[ ! -e "$6" ]]; do
      sleep 0.05
    done
    rm -f "$6"
    exit "$pi_status"
  '

  rm -f "$output_file" "$status_file" "$settled_file" "$release_file"
  if ! command tmux new-session -d -s "$tmux_session" -c "$PWD" -- \
      zsh -c "$runner" goto-runner "$extension_file" "$skill_file" "$request" "$status_file" "$settled_file" "$release_file" "$goto_model"; then
    rm -f "$output_file" "$status_file" "$settled_file" "$release_file"
    print -u2 'goto: could not create the tmux session'
    return 1
  fi
  print -u2 "goto: Pi TUI running in tmux session $tmux_session (attach with: tmux attach -t $tmux_session)"

  # Wait for the agent turn to settle, not for Pi itself to exit. This leaves
  # the TUI available for inspection and lets us capture it before shutdown.
  while [[ ! -s "$settled_file" ]]; do
    if ! command tmux has-session -t "$tmux_session" 2>/dev/null; then
      print -u2 "goto: tmux session $tmux_session exited before agent_settled"
      rm -f "$output_file" "$status_file" "$settled_file" "$release_file"
      return 1
    fi
    sleep 0.1
  done
  # Give the TUI one render tick to paint the settled assistant response.
  sleep 0.1

  if ! command tmux capture-pane -p -J -t "$tmux_session:0" -S - >| "$output_file"; then
    command tmux kill-session -t "$tmux_session" 2>/dev/null || true
    rm -f "$output_file" "$status_file" "$settled_file" "$release_file"
    print -u2 'goto: could not read the tmux session output'
    return 1
  fi

  # Ctrl-D is handled by Pi's normal TUI exit path. The wrapper records the
  # resulting exit status and waits so the pane cannot disappear before capture.
  command tmux send-keys -t "$tmux_session:0" C-d
  while [[ ! -s "$status_file" ]]; do
    if ! command tmux has-session -t "$tmux_session" 2>/dev/null; then
      print -u2 "goto: tmux session $tmux_session exited without a status"
      rm -f "$output_file" "$status_file" "$settled_file" "$release_file"
      return 1
    fi
    sleep 0.1
  done
  pi_status=$(<"$status_file")
  : >| "$release_file"
  while (( wait_count < 50 )); do
    command tmux has-session -t "$tmux_session" 2>/dev/null || break
    sleep 0.05
    (( wait_count++ ))
  done
  command tmux kill-session -t "$tmux_session" 2>/dev/null || true
  rm -f "$status_file" "$settled_file" "$release_file"

  if (( pi_status != 0 )); then
    rm -f "$output_file"
    return "$pi_status"
  fi

  # Pi can decorate or prefix rendered output differently across runs. Extract the
  # JSON object instead of requiring GOTO_JSON to begin at column one.
  goto_json="$(command perl -0777 -ne '
    s/\e\[[0-?]*[ -\/]*[@-~]//g;
    s/\r//g;
    while (/GOTO_JSON:\s*(\{.*?\})/sg) {
      my $json = $1;
      # tmux capture-pane can insert a newline and indentation at the
      # the terminal visual wrap point, including inside a quoted path.
      $json =~ s/\n[ \t]*//g;
      # Narrow terminal wrapping can split the fixed JSON property names too.
      $json =~ s/"l\s*i\s*n\s*e"/"line"/g;
      $json =~ s/"p\s*a\s*t\s*h"/"path"/g;
      print "$json\n";
    }
  ' "$output_file" | command tail -n 1)"

  # Small local models sometimes provide a useful Markdown answer but omit the
  # contract. Recover the common File/Line form without trusting arbitrary prose.
  if [[ -z "$goto_json" ]]; then
    fallback_path="$(command perl -ne '
      s/\e\[[0-?]*[ -\/]*[@-~]//g; s/\r//g;
      if (/^\s*\*{0,2}(?:File|Path)[^\/\r\n]*`([^`]+)`/i) { print "$1\n"; next }
      if (/^\s*\*{0,2}(?:File|Path)[^\/\r\n]*(\/[^\r\n`*]+)/i) { print "$1\n" }
    ' "$output_file" | command tail -n 1)"
    fallback_line="$(command perl -ne '
      s/\e\[[0-?]*[ -\/]*[@-~]//g; s/\r//g;
      if (/\*{0,2}Line\s+(\d+):?\*{0,2}\s*:?/i) { print "$1\n"; next }
      if (/\*{0,2}Line:??\*{0,2}\s*:?[[:space:]]*(\d+)/i) { print "$1\n" }
    ' "$output_file" | command tail -n 1)"
    if [[ -n "$fallback_path" && -n "$fallback_line" ]]; then
      goto_json="$(jq -cn --arg path "$fallback_path" --arg line "$fallback_line" \
        '{path: $path, line: ($line | tonumber)}')"
      print -u2 'goto: agent omitted GOTO_JSON; recovered its File/Line result'
    fi
  fi

  rm -f "$output_file"

  if [[ -z "$goto_json" ]]; then
    print -u2 'goto: the agent did not return a verified jump target'
    return 1
  fi
  if ! jq -e '(.path | type == "string") and (.line | type == "number" and floor == .)' \
      >/dev/null 2>&1 <<< "$goto_json"; then
    print -u2 "goto: invalid jump target: $goto_json"
    return 1
  fi

  target="$(jq -r '.path' <<< "$goto_json")"
  line="$(jq -r '.line' <<< "$goto_json")"
  [[ "$target" == /* ]] || target="$PWD/$target"
  target="${target:A}"

  # Pi's TUI word-wrap can replace a real space in a path with terminal
  # padding spaces when tmux joins wrapped lines (for example, "Dock Expose").
  # Only compact whitespace after the exact path fails, so legitimate paths
  # containing multiple spaces still win unchanged.
  if [[ ! -f "$target" ]]; then
    compact_target="$(command perl -pe 's/[ \t]+/ /g' <<< "$target")"
    compact_target="${compact_target:A}"
    if [[ -f "$compact_target" ]]; then
      target="$compact_target"
    fi
  fi

  if [[ ! -f "$target" || ! "$line" == <-> || "$line" -lt 1 ]]; then
    print -u2 "goto: target is invalid: $target:$line"
    return 1
  fi

  command nvim "+$line" -- "$target"
}


