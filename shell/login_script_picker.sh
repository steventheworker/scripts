
osascript -e '
tell application "iTerm"
  activate
  set newWindow to (create window with default profile)
  tell current session of newWindow
    # write text "cd ~ && clear && zi"
  end tell
end tell
'
osascript ~/scripts/applescript/login-script-picker.applescript
