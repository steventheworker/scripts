scaffold() {
  DEFAULTUNAME="steventheworker"
  DEFAULTUEMAIL="steventheworker@gmail.com"
  read -r "?git username ($DEFAULTUNAME)? " UNAME
  if [ -z "$UNAME" ]; then
    UNAME="$DEFAULTUNAME"
    UEMAIL="$DEFAULTUEMAIL"
  elif [ "$UNAME" = "steve" ]; then
    UEMAIL="none@none.com"
  fi

  if [ -z "$UEMAIL" ]; then
    echo "couldn't find git user to scaffold as"
    return 0
  fi
  gi
  g config user.name "$UNAME"
  g config user.email "$UEMAIL"
  osascript "$HOME/scripts/applescript/gitignore.applescript" .
  local IGNORE_TABLE=$(awk '/# Table of contents:/ { in_toc=1; next } in_toc && /^# 1\. / { if (++count == 2) exit } in_toc && /^# [0-9]+\./ { printf "%s ", $0 }' .gitignore; echo)
  ga && gc --message "$IGNORE_TABLE"

  mkdir -p docs/ scripts/ .pi/ .pi/skills .pi/extensions
  touch README.md AGENTS.md

  ga && gc --message "scaffold"
}

