on run argv
    set arrangementName to item 1 of argv

    tell application "iTerm2" to activate

    tell application "System Events"
        tell process "iTerm2"
            click menu item arrangementName of menu 1 of menu item "Restore Window Arrangement" of menu 1 of menu item "Arrangements" of menu 1 of menu bar item "Window" of menu bar 1
        end tell
    end tell
end run

