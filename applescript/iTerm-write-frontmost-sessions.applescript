on run argv
    set argCount to count of argv
	tell application "iTerm"
		set targetWindow to current window
		set targetTab to current tab of targetWindow
		
		set i to 0
		repeat with thisSession in sessions of targetTab
			set i to i + 1
            if i <= argCount then set cmd to item i of argv
			if not(cmd is equal to "") then tell thisSession to write text (cmd)
		end repeat
	end tell
end run

