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
	
end script