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

