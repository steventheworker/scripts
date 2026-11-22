on run argv
	if (count of argv) is 0 then return
	
	set folderPath to item 1 of argv
	
	try
		set targetPath to do shell script "cd " & quoted form of folderPath & " >/dev/null 2>&1 && pwd"
	on error
		return
	end try
	
	tell application "iTerm"
		set targetWindow to current window
		set targetTab to current tab of targetWindow
		
		set i to 0
		set session_writes to {"l", "", "pi", ""}
		repeat with thisSession in sessions of targetTab
			set i to i + 1
			tell thisSession to write text ("cd " & quoted form of targetPath & " && clear")
			if not (item i of session_writes is equal to "") then tell thisSession to write text (item i of session_writes)
		end repeat
	end tell
end run

