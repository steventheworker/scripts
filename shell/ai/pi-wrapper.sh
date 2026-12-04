function pi() {
  if [[ "$1" != "ls" && "$1" != "l" ]]; then
    command pi "$@"
    return $?
  fi
  shift

  if ! command -v /opt/homebrew/bin/fzf >/dev/null 2>&1; then
    echo "Install fzf first: brew install fzf" >&2
    return 1
  fi

  local root="$HOME/.pi/agent/sessions"
  local mode="folders" folder selected key cwd
  local selection trash_dest
  local -a result

  # Generate tab-separated display/path entries.
  # Folder mode: actual project paths.
  # Session mode: Pi session name, or first user message.
  __pi_ls_entries() {
    /usr/bin/python3 - "$root" "$1" "${2:-}" <<'PY'
import json, os, sys, glob
root, mode, folder = sys.argv[1:4]

def read_entries(path):
    header = {}
    name = None
    first_user = None
    timestamp = ""
    try:
        with open(path, encoding="utf-8") as f:
            for line in f:
                try:
                    e = json.loads(line)
                except Exception:
                    continue
                if e.get("type") == "session":
                    header = e
                    timestamp = e.get("timestamp", "")
                elif e.get("type") == "session_info" and e.get("name"):
                    name = e["name"]
                elif e.get("type") == "message":
                    msg = e.get("message", {})
                    if isinstance(msg, dict) and msg.get("role") == "user" and first_user is None:
                        content = msg.get("content", "")
                        if isinstance(content, str):
                            first_user = content
                        elif isinstance(content, list):
                            first_user = " ".join(
                                x.get("text", "") for x in content
                                if isinstance(x, dict) and x.get("type") == "text"
                            )
    except (OSError, UnicodeError):
        pass
    return header, name, first_user, timestamp

if mode == "folders":
    for d in sorted(glob.glob(os.path.join(root, "*"))):
        if not os.path.isdir(d):
            continue
        files = glob.glob(os.path.join(d, "*.jsonl"))
        if not files:
            continue
        header, _, _, _ = read_entries(max(files, key=os.path.getmtime))
        cwd = header.get("cwd") or d
        print(f"{cwd}\t{d}")
else:
    for p in sorted(glob.glob(os.path.join(folder, "*.jsonl")),
                     key=os.path.getmtime, reverse=True):
        header, name, first, timestamp = read_entries(p)
        label = name or first or os.path.basename(p)
        label = " ".join(str(label).split())
        if len(label) > 100:
            label = label[:97] + "..."
        date = timestamp.replace("T", " ")[:16] if timestamp else ""
        print(f"{label}  [{date}]\t{p}")
PY
  }

  while true; do
    if [[ "$mode" == "folders" ]]; then
      selection=$(
        __pi_ls_entries folders |
          /opt/homebrew/bin/fzf --cycle --delimiter=$'\t' --with-nth=1 \
              --prompt='Pi projects > ' \
              --header='Enter: browse sessions | Esc: quit'
      )
      [[ -z "$selection" ]] && return 0
      folder="${selection#*$'\t'}"
      mode="sessions"
    else
      selection=$(
        __pi_ls_entries sessions "$folder" |
          /opt/homebrew/bin/fzf --cycle --delimiter=$'\t' --with-nth=1 \
              --expect=ctrl-d \
              --prompt='Pi sessions > ' \
              --header='Enter: resume | Ctrl-D: delete | Esc: projects'
      )

      if [[ -z "$selection" ]]; then
        mode="folders"
        continue
      fi

      result=("${(@f)selection}")
      key="${result[1]}"
      selected="${result[2]}"
      # fzf's --with-nth only affects display: the accepted line still
      # contains the "label<TAB>path" pair, so drop the label field.
      selected="${selected#*$'\t'}"

      [[ -z "$selected" || ! -f "$selected" ]] && continue

      if [[ "$key" == "ctrl-d" ]]; then
        printf '\nMove session to Trash?\n%s\n' "$selected"
        if read -q 'REPLY?Confirm [y/N] '; then
          if command -v trash >/dev/null 2>&1; then
            trash "$selected"
          else
            trash_dest="$HOME/.Trash/${selected:t}"
            [[ -e "$trash_dest" ]] &&
              trash_dest="$HOME/.Trash/${selected:t:r}-$(date +%s).jsonl"
            mv "$selected" "$trash_dest"
          fi
          echo "\n"
        else
          echo "\nCancelled."
        fi
        continue
      fi

      # Resume from the session's original working directory.
      cwd=$(/usr/bin/python3 - "$selected" <<'PY'
import json, sys
try:
    with open(sys.argv[1], encoding="utf-8") as f:
        print(json.loads(f.readline()).get("cwd", ""))
except Exception:
    pass
PY
)
      if [[ -n "$cwd" && -d "$cwd" ]]; then
        cd "$cwd" || return 1
      fi
      command pi --session "$selected"
      return $?
    fi
  done
}

