# things we will run (on login) regardless of login script composite
# then run: login-script-picker.applescript

./undo-reclaimRAM
# make new iterm2 window w/ default profile
#osascript -e '
#tell application "iTerm"
#  activate
#  set newWindow to (create window with default profile)
#  tell current session of newWindow
#    # write text "cd ~ && clear && zi" # show zoxide
#  end tell
#end tell
#'

osascript ~/scripts/applescript/login-script-picker.applescript
