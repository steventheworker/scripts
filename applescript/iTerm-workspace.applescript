on run argv
	set folderPath to ""
	if (count of argv) > 0 then set folderPath to item 1 of argv
	if folderPath is equal to "" then
		set folderPath to text returned of (display dialog folderPath default answer "~/" with title "folderPath")
		set folderPath to do shell script "eval echo " & quoted form of folderPath
	end if
	try
		set targetPath to do shell script "cd " & quoted form of folderPath & " >/dev/null 2>&1 && pwd"
	on error
		return "invalid folderPath: `" & folderPath & "`"
	end try
	
	run script (POSIX file "/Users/super/scripts/applescript/iTerm-window-arrangement.applescript") with parameters {"Home"}
	run script (POSIX file "/Users/super/scripts/applescript/iTerm-write-frontmost-sessions.applescript") with parameters {Â
		"cd " & quoted form of targetPath & Â
		" && clear"}
	run script (POSIX file "/Users/super/scripts/applescript/iTerm-write-frontmost-sessions.applescript") with parameters {Â
		"vi .", "", "ls -A", "pi", Â
		"top -l 1 -s 0 | grep PhysMem && echo \"\\n\" && sysctl vm.swapusage && echo \"\\n---\" && ps -axo pid,rss,%mem,comm | sort -rn -k2 | head -9"}
	
	# look in .it2 .pi .vscode .idea for workspace.sh, execute if exists
	# (same check as zsh recentDirOrWksp Ñ both call it2-workspace-script.sh)
	set workspaceScript to do shell script "/Users/super/scripts/applescript/it2-workspace-script.sh " & quoted form of targetPath
	if workspaceScript is equal to "" then return
	do shell script ("chmod +x \"" & workspaceScript & "\" && cd " & quoted form of targetPath & " && \"" & workspaceScript & "\"")
end run

