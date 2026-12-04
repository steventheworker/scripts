function sgptr() {
  pi --no-session
  return 0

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

