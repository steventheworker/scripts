# List and select the model used by goto. Models are addressed the same way Pi
# addresses them: provider/model-id.
typeset -g _AI_SHELL_DIR="${${(%):-%x}:A:h}"
gotomodel() {
  emulate -L zsh
  setopt localoptions pipefail

  local ai_model="$_AI_SHELL_DIR/ai-model"
  local model_list selected_model current_model

  model_list="$("$ai_model" models)" || return 1

  print -r -- "$model_list"

  if (( $# == 0 )); then
    current_model="$("$ai_model" get goto)" || current_model="<unset>"
    print "\ncurrent model: $current_model"
    print "\nno switch performed"
    return 0
  fi
  if (( $# != 1 )); then
    print -u2 'Usage: gotomodel [provider/model-id]'
    return 2
  fi

  selected_model="$1"
  if ! print -r -- "$model_list" | grep -qxF -- "$selected_model"; then
    print -u2 "gotomodel: unknown model: $selected_model"
    print -u2 'Choose one of the provider/model-id values listed above.'
    return 1
  fi

  "$ai_model" set goto "$selected_model" || return 1

  print "\nswitched to $selected_model"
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

function qc() {
  local random_number=$RANDOM
  local chat="${random_number}"
  if [ "$#" -eq 1 ]; then
    q --chat "${chat}" "$1"
  elif [ "$#" -eq 2 ]; then
    q --chat "$1" "$2"
    chat="$1"
  else
    echo "Error: Function requires 1 or 2 arguments, got $#"
    return 1
  fi
  echo "\nqc \"${chat}\" \"\""
}

