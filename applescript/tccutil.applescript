use framework "Foundation"
use framework "AppKit"
use scripting additions

-- Function to get the bundle identifier from the application path
on bidWithPath(appPath)
	set appURL to current application's |NSURL|'s fileURLWithPath:appPath
	set appBundle to current application's NSBundle's bundleWithURL:appURL
	if appBundle is equal to missing value then return appPath
	set bundleIdentifier to appBundle's bundleIdentifier() as text
	return bundleIdentifier
end bidWithPath

on trim(txt)
	set oldTIDs to AppleScript's text item delimiters
	set AppleScript's text item delimiters to ""
	set txt to words of txt as string
	set AppleScript's text item delimiters to oldTIDs
	return txt
end trim

-- Run the dialog in a separate osascript process so this script can move it
-- while it is open. The result is written to a temporary file after dismissal.
set resultPath to do shell script "mktemp -t tccutil-dialog"
set errorPath to resultPath & ".error"
set pidPath to resultPath & ".pid"
set dialogSource to "on run" & return & ¬
	"try" & return & ¬
	"tell application \"System Events\"" & return & ¬
	"activate" & return & ¬
	"set answerText to text returned of (display dialog \"bundle identifier / app path (drag .app here):\" default answer \"\")" & return & ¬
	"end tell" & return & ¬
	"on error number -128" & return & ¬
	"set answerText to \"\"" & return & ¬
	"end try" & return & ¬
	"return \"DONE:\" & answerText" & return & ¬
	"end run"
set launchCommand to "/usr/bin/osascript -e " & quoted form of dialogSource & " >" & quoted form of resultPath & " 2>" & quoted form of errorPath & " </dev/null & echo $! > " & quoted form of pidPath
do shell script launchCommand

delay 0.333
tell application "System Events"
	keystroke " " using {command down}
end tell

delay 1
set moveStatus to my moveDialogBelowSearchPanel()

-- Wait for the user to submit or cancel the dialog.
repeat
	try
		set resultText to do shell script "cat " & quoted form of resultPath
		if resultText starts with "DONE:" then
			if (count of resultText) > 5 then
				set txt to text 6 thru (count of resultText) of resultText
			else
				set txt to ""
			end if
			exit repeat
		end if
	on error
		-- The child process may not have written its result yet.
	end try
	try
		do shell script "kill -0 $(cat " & quoted form of pidPath & ") 2>/dev/null"
	on error
		set errorText to "The prompt process exited before displaying the dialog."
		try
			set errorText to errorText & return & (do shell script "cat " & quoted form of errorPath)
		end try
		do shell script "rm -f " & quoted form of resultPath & " " & quoted form of errorPath & " " & quoted form of pidPath
		display alert "Could not open app prompt" message errorText
		return
	end try
	delay 0.2
end repeat
do shell script "rm -f " & quoted form of resultPath & " " & quoted form of errorPath & " " & quoted form of pidPath
if moveStatus starts with "ERROR:" then
	display alert "Dialog positioning failed" message moveStatus
end if
if txt is equal to "" or (my trim(txt) is equal to "") then return
set bid to my bidWithPath(txt)
if bid is equal to "" or (my trim(bid) is equal to "") then return
do shell script "tccutil reset All " & quoted form of bid

on moveDialogBelowSearchPanel()
	try
		tell application "System Events"
			set dialogProcess to process "System Events"
			if (count of windows of dialogProcess) is 0 then return "ERROR: No accessible window on the prompt process."
			set dialogWindow to window 1 of dialogProcess
			set dialogSize to size of dialogWindow
			set dialogWidth to item 1 of dialogSize
			set panelFound to false

			repeat with processName in {"Alfred", "Alfred 5", "Spotlight", "SystemUIServer"}
				if exists process (contents of processName) then
					tell process (contents of processName)
						if (count of windows) > 0 then
							set panelPosition to position of window 1
						set panelSize to size of window 1
						if (item 1 of panelSize) > 100 and (item 2 of panelSize) > 50 then
							set panelFound to true
						set panelX to item 1 of panelPosition
						set panelY to item 2 of panelPosition
						set panelWidth to item 1 of panelSize
						set panelHeight to item 2 of panelSize
						exit repeat
						end if
					end if
				end tell
				end if
			end repeat

			if panelFound then
				-- Keep the dialog's current horizontal position when possible. If its
				-- horizontal span overlaps the panel, place it to the panel's right.
				set dialogPosition to position of dialogWindow
				set dialogX to item 1 of dialogPosition
				set dialogY to panelY + panelHeight + 24
				if dialogX < (panelX + panelWidth) and (dialogX + dialogWidth) > panelX then
					set dialogX to panelX + panelWidth + 24
					set dialogY to panelY
				end if
				set position of dialogWindow to {dialogX, dialogY}
				return "Moved relative to launcher panel."
			else
				-- If Spotlight/Alfred does not expose its panel to Accessibility,
				-- use the display's lower-right corner rather than leaving the
				-- prompt at its potentially overlapping default position.
				set dialogSize to size of dialogWindow
				set dialogHeight to item 2 of dialogSize
				set screenFrame to current application's NSScreen's mainScreen()'s frame()
				set dialogX to (current application's NSMaxX(screenFrame)) - dialogWidth - 30
				set dialogY to (current application's NSMaxY(screenFrame)) - dialogHeight - 30
				set position of dialogWindow to {dialogX, dialogY}
				return "Moved to dynamic lower-right fallback; launcher bounds were unavailable."
			end if
		end tell
	on error errMsg
		return "ERROR: " & errMsg
	end try
end moveDialogBelowSearchPanel