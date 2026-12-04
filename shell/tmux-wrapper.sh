tmux() {
  if [[ $1 == "l" ]]; then
    command tmux ls
  else
    command tmux "$@"
  fi
}

