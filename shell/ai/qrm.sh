qrm() {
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

