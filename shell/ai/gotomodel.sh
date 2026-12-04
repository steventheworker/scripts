# List and select the model used by goto. Models are addressed the same way Pi
# addresses them: provider/model-id (for example, llamacpp_m4/Ling-3.0-tiny).
gotomodel() {
  emulate -L zsh
  setopt localoptions pipefail

  local models_file="$HOME/.pi/agent/models.json"
  local model_state_file="$HOME/scripts/config/gotomodel"
  local model_list selected_model current_model

  if [[ ! -r "$models_file" ]]; then
    print -u2 "gotomodel: models file not found: $models_file"
    return 1
  fi
  if ! model_list="$(command jq -r '
    .providers
    | to_entries[] as $provider
    | $provider.value.models[]
    | "\($provider.key)/\(.id)"
  ' "$models_file")"; then
    print -u2 "gotomodel: could not read models from $models_file"
    return 1
  fi

  print -r -- "$model_list"

  if (( $# == 0 )); then
    if [[ -f "$model_state_file" ]]; then
      IFS= read -r current_model < "$model_state_file" || true
      print "\ncurrent model: $current_model"
    fi
    print "\nno switch performed"
    return 0
  fi
  if (( $# != 1 )); then
    print -u2 'Usage: gotomodel [provider/model-id]'
    return 2
  fi

  selected_model="$1"
  if ! command jq -e --arg model "$selected_model" '
    [.providers
      | to_entries[] as $provider
      | $provider.value.models[]
      | "\($provider.key)/\(.id)"]
    | any(.[]; . == $model)
  ' "$models_file" >/dev/null; then
    print -u2 "gotomodel: unknown model: $selected_model"
    print -u2 'Choose one of the provider/model-id values listed above.'
    return 1
  fi

  if ! mkdir -p "${model_state_file:h}" ||
    ! print -r -- "$selected_model" >| "$model_state_file"; then
    print -u2 "gotomodel: could not write selected model: $model_state_file"
    return 1
  fi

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

