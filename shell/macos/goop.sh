goop() {
  if [[ -n "$1" && -e "$1" ]]; then
    open -a /Applications/Goop.app "$1"
  else
    echo "$1" >> /tmp/goop-cli-tmp
    open -a /Applications/Goop.app /tmp/goop-cli-tmp
  fi
}

