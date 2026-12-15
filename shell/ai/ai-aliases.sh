# Resolve this checkout rather than assuming it lives at ~/scripts.
typeset -g _AI_SHELL_DIR="${${(%):-%x}:A:h}"

alias reclaimRAM="${(q)_AI_SHELL_DIR:h}/macos/reclaimRAM/reclaimRAM.sh"
alias undo-reclaimRAM="${(q)_AI_SHELL_DIR:h}/macos/reclaimRAM/undo-reclaimRAM.sh"

alias kill-llama="zsh ${(q)_AI_SHELL_DIR}/kill-llama.sh"
alias update-llama="${(q)_AI_SHELL_DIR}/update-llama.sh"

alias llama-model="${(q)_AI_SHELL_DIR}/llama-model"
alias ai-model="${(q)_AI_SHELL_DIR}/ai-model"
alias "/model"="${(q)_AI_SHELL_DIR}/ai-model"
alias models="vi ~/scripts/config/llama.cpp-server"

for _ai_source in a.sh pi-wrapper.sh goto.sh gotomodel.sh q.sh; do
  [[ -f "$_AI_SHELL_DIR/$_ai_source" ]] && source "$_AI_SHELL_DIR/$_ai_source"
done
unset _ai_source


# pi
function pir() {
  pi --no-session
}
alias sync-models="ai-model sync-models"


# sgpt
alias sgpt-model="~/.config/shell_gpt/sgpt-model.sh"
alias sgptm="sgpt-model"
function sgptc() {
  local random_number=$RANDOM
  local chat="${random_number}"
  if [ "$#" -eq 1 ]; then
    sgpt --chat "${chat}" "$1"
  elif [ "$#" -eq 2 ]; then
    sgpt --chat "$1" "$2"
    chat="$1"
  else
    echo "Error: Function requires 1 or 2 arguments, got $#"
    return 1
  fi
  echo "\nqc \"${chat}\" \"\""
}
function sgptr() {
  if [ "$#" -ne 0 ]; then
    text="$*"
    osascript -e "tell application \"iTerm\" to tell current session of current tab of current window to write text \"$text\""
  fi
  echo -ne "\033]0;gpt:$text\007" # change iterm2 title

  # prevent active --repl history override (from using the same name (i.e. running sgpt --repl temp every time, when one of the old --repl temp's may still be open) # https://github.com/TheR1D/shell_gpt/issues/689
  local timestamp=$(date +%s)
  local random_number=$RANDOM
  sgpt --repl "${timestamp}_${random_number}"
}
function sgptl {
  sgpt --list-chats
  echo \"\ndelete chat: qrm <chat>\ndelete all chats: qls | xargs rm\"
}
function sgptrm() {
  if [ -z "$1" ]; then
    echo "Usage: myfunc <filename_or_path>"
    return 1
  fi

  # Find match via qls, or fall back directly to $1 if given a direct full path
  local target
  target=$(qls | grep -F "$1" | head -n 1)

  if [ -n "$target" ]; then
    rm "$target"
  elif [ -e "$1" ]; then
    rm "$1"
  else
    echo "No matching file found for: $1"
  fi
}


# llm
function llm-model() {
  # Pick the default model for `llm`. With an argument, switches directly;
  # with no arguments, renders a menu.
  local LLM_DIR="$HOME/Library/Application Support/io.datasette.llm"
  local models current target

  models=$(llm openai endpoint list --json 2>/dev/null \
    | jq -r '.[] | .model_id + " (" + ((.aliases // []) | join(", ")) + ")"')
  [[ -n "$models" ]] || { echo "❌ no local models registered — try: llm openai endpoint add URL --model NAME --alias ALIAS" >&2; return 1; }

  current=$(cat "$LLM_DIR/default_model.txt" 2>/dev/null)
  echo ""
  echo "current: ${current:-<none>}"
  echo ""

  if [[ -z "$1" ]]; then
    if command -v fzf >/dev/null 2>&1 && [[ -r /dev/tty ]]; then
      choice=$(printf '%s\n' "$models" \
        | fzf --height=40% --reverse --prompt='llm model > ' \
              --header='Select default llm model')
    else
      printf '%s\n' "$models"
      printf 'model: '
      read -r choice
    fi
    [[ -n "$choice" ]] || { echo "no switch performed"; return 0; }
    target="${choice%% *}"
  else
    target="${1%% *}"
  fi

  if ! llm models list -q "$target" --json | jq -e 'length > 0' >/dev/null 2>&1; then
    echo "unknown model: $target" >&2
    return 1
  fi
  llm models default "$target" >/dev/null || { echo "❌ switch failed" >&2; return 1; }
  echo "✅ switched to $(cat "$LLM_DIR/default_model.txt")"
}
alias llmm="llm-model"
alias llmc="llm chat -c"
function llmr() {
  llm chat
}
function llml {
  llm logs list
  echo "\ndelete chat: qrm <cid>\ndelete all chats: sqlite3 \"$(llm logs path)\" \"DELETE FROM responses; DELETE FROM conversations;\""
}
function llmrm {
    sqlite3 "$(llm logs path)" "DELETE FROM responses WHERE conversation_id='$1'"
}
