script
	
	on getRunningTerminals()
		set knownTerminals to {¬
			"Terminal", ¬
			"iTerm2", ¬
			"Warp", ¬
			"Alacritty", ¬
			"kitty", ¬
			"Hyper", ¬
			"Tabby", ¬
			"Ghostty", ¬
			"WezTerm", ¬
			"rio"}
		
		set runningTerminals to {}
		
		tell application "System Events"
			set runningAppNames to name of every application process whose background only is false
			repeat with procName in runningAppNames
				set currentName to contents of procName
				if currentName is in knownTerminals then
					set end of runningTerminals to currentName
				end if
			end repeat
		end tell
		
		return runningTerminals
	end getRunningTerminals
	
	on newTerminalAndRun(commandText)
		set foundTerminals to getRunningTerminals()
		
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
				keystroke commandText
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
				keystroke commandText
				key code 36 -- Return key
			end tell
		end if
	end newTerminalAndRun
	
end script