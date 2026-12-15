set core to run script POSIX file ((POSIX path of (path to home folder)) & "scripts/applescript/core/core.applescript")

set commandToRun to "undo-reclaimRAM"

set foundTerminals to core's getRunningTerminals()

if (count of foundTerminals) is 0 then
	tell application "Terminal"
		activate
		-- Wait briefly for a window/tab to be ready before typing
		repeat until (count of windows) > 0
			delay 0.1
		end repeat
	end tell

	delay 0.2
	tell application "System Events"
		keystroke commandToRun
		key code 36 -- Return key
	end tell
else
	set targetTerminal to item 1 of foundTerminals

	tell application targetTerminal
		activate
	end tell

	delay 0.3
	tell application "System Events"
		tell process targetTerminal
			keystroke "n" using {command down}
		end tell
		delay 0.3
		keystroke commandToRun
		key code 36 -- Return key
	end tell
end if