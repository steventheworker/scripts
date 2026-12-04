use AppleScript version "2.5"
use framework "Foundation"
use scripting additions

property ROOT_DIR : "~/scripts/shell/macos/login_scripts"
property rootDir : ""
property lf : ASCII character 10

main()

on main()
	if ROOT_DIR starts with "~" then
		set rootDir to POSIX path of (path to home folder) & (text 2 thru -1 of ROOT_DIR)
	else
		set rootDir to POSIX path of ROOT_DIR
	end if
	set allFiles to my listLoginScripts(rootDir)
	if allFiles is {} then
		display dialog "No .sh files found in " & rootDir & return & "Please add login scripts first." buttons {"OK"} default button "OK"
		return
	end if
	set selectedFiles to {}
	set unselectedFiles to allFiles
	set errMsg to ""
	
	repeat
		set dialogText to my renderDialog(errMsg, selectedFiles, unselectedFiles)
		try
			set dlg to display dialog dialogText default answer "" buttons {"Cancel", "OK"} default button "OK" cancel button "Cancel"
			set userInput to text returned of dlg
		on error number -128
			exit repeat
		end try
		
		if userInput is "" then exit repeat
		set errMsg to ""
		
		if userInput contains " " then
			set inputTokens to words of userInput
			if (count of inputTokens) is 2 then
				set parsedOK to true
				try
					set index1 to item 1 of inputTokens as integer
					set index2 to item 2 of inputTokens as integer
				on error
					set errMsg to "err: invalid input"
					set parsedOK to false
				end try
				if parsedOK then
					if index1 < 1 or index2 < 1 or index1 > (count of selectedFiles) or index2 > (count of selectedFiles) then
						set errMsg to "err: bad index"
					else
						set tmpItem to item index1 of selectedFiles
						set item index1 of selectedFiles to item index2 of selectedFiles
						set item index2 of selectedFiles to tmpItem
					end if
				end if
			else
				set errMsg to "err: invalid input"
			end if
		else if userInput is "*" then
			if (count of unselectedFiles) > 0 then
				set selectedFiles to unselectedFiles & selectedFiles
				set unselectedFiles to {}
			else
				set unselectedFiles to selectedFiles & unselectedFiles
				set selectedFiles to {}
			end if
		else if userInput begins with "-" then
			set parsedOK to true
			try
				if (length of userInput) is less than 2 then error
				set selectionIndex to (text 2 thru -1 of userInput) as integer
			on error
				set errMsg to "err: invalid input"
				set parsedOK to false
			end try
			if parsedOK then
				if selectionIndex < 1 or selectionIndex > (count of selectedFiles) then
					set errMsg to "err: bad index"
				else
					set pickedFile to item selectionIndex of selectedFiles
					set selectedFiles to my removeItemAtIndex(selectedFiles, selectionIndex)
					set unselectedFiles to {pickedFile} & unselectedFiles
				end if
			end if
		else
			set parsedOK to true
			try
				set selectionIndex to userInput as integer
			on error
				set errMsg to "err: invalid input"
				set parsedOK to false
			end try
			if parsedOK then
				set totalSelected to count of selectedFiles
				set totalCount to totalSelected + (count of unselectedFiles)
				if selectionIndex < totalSelected + 1 or selectionIndex > totalCount then
					set errMsg to "err: bad index"
				else
					set unselectedIndex to selectionIndex - totalSelected
					set pickedFile to item unselectedIndex of unselectedFiles
					set selectedFiles to {pickedFile} & selectedFiles
					set unselectedFiles to my removeItemAtIndex(unselectedFiles, unselectedIndex)
				end if
			end if
		end if
		
	end repeat
	
	if (count of selectedFiles) > 0 then
		my saveCompositeScript(selectedFiles, rootDir)
	end if
end main

on listLoginScripts(rootPath)
	set cmd to "find " & quoted form of rootPath & " -type f -name '*.sh' ! -name 'login_script_picker.composite.sh' | sort"
	set rawList to do shell script cmd
	if rawList is "" then return {}
	set fileList to paragraphs of rawList
	set cleanedList to {}
	repeat with p in fileList
		set filePath to contents of p
		if filePath is not "" then set end of cleanedList to my displayNameForPath(filePath, rootPath)
	end repeat
	return cleanedList
end listLoginScripts

on displayNameForPath(filePath, rootPath)
	set rootPrefix to rootPath
	if rootPrefix does not end with "/" then set rootPrefix to rootPrefix & "/"
	if filePath begins with rootPrefix then
		set relPath to text ((length of rootPrefix) + 1) thru -1 of filePath
		return relPath
	else
		return filePath
	end if
end displayNameForPath

on renderDialog(errMsg, selectedFiles, unselectedFiles)
	set outLines to {}
	
	if errMsg is not "" then set end of outLines to errMsg
	
	set end of outLines to ("ROOT_DIR: " & ROOT_DIR & lf)
	
	if (count of selectedFiles) is 0 then
		set end of outLines to "  (none)"
	else
		repeat with i from 1 to count of selectedFiles
			set end of outLines to ((i as string) & ". [x] " & (item i of selectedFiles))
		end repeat
	end if
	
	set selectedCount to count of selectedFiles
	if (count of unselectedFiles) is 0 then
		set end of outLines to "  (none)"
	else
		repeat with i from 1 to count of unselectedFiles
			set displayIndex to selectedCount + i
			set end of outLines to ((displayIndex as string) & ". [ ] " & (item i of unselectedFiles))
		end repeat
	end if
	
	set end of outLines to ""
	set end of outLines to "Enter a continuous unselected index to select it."
	set end of outLines to "Enter '-i' to untoggle selected index i."
	set end of outLines to "Enter 'i j' to swap two selected indices."
	set end of outLines to "Enter '*' to toggle select all / deselect all."
	set end of outLines to "Empty input exits."
	
	return my joinLines(outLines)
end renderDialog

on saveCompositeScript(selectedFiles, rootPath)
	set savePath to rootPath & "/login_script_picker.composite.sh"
	set outText to my buildCompositeOutput(selectedFiles, rootPath)
	set nsText to current application's NSString's stringWithString:outText
	nsText's writeToFile:savePath atomically:true encoding:(current application's NSUTF8StringEncoding) |error|:(missing value)
	do shell script quoted form of savePath
	display dialog "Saved & executed composite login script:" & return & savePath giving up after 1
end saveCompositeScript

on buildCompositeOutput(selectedFiles, rootPath)
	set lf to ASCII character 10
	
	-- Header
	set outText to "#!/bin/zsh" & lf & "#" & lf & "# login_script_picker.composite.sh" & lf & "# Generated by login-script-picker.applescript" & lf & "#" & lf & lf
	
	-- Table of contents
	set outText to outText & "####################" & lf & "# Table of contents:" & lf & "#===================" & lf
	set i to 0
	repeat with relPath in selectedFiles
		set i to i + 1
		set fileName to contents of relPath
		set outText to outText & "# " & i & ". " & fileName & lf
	end repeat
	set outText to outText & lf
	
	-- Script body
	set outText to outText & "main() {" & lf
	
	set i to 0
	repeat with relPath in selectedFiles
		set i to i + 1
		set fileName to contents of relPath
		set filePath to rootPath & "/" & fileName
		set fileText to do shell script "cat " & quoted form of filePath
		set normalizedText to my normalizeLineEndings(fileText, lf)
		set outText to outText & lf & "  # " & i & ". " & fileName & lf
		-- Indent each line of the included script
		set scriptLines to paragraphs of normalizedText
		repeat with lineText in scriptLines
			set lineContent to contents of lineText
			-- Skip shebang lines from included scripts
			if lineContent does not start with "#!" then
				set outText to outText & "  " & lineContent & lf
			end if
		end repeat
	end repeat
	
	set outText to outText & lf & "  echo \"login_scripts composite: done\"" & lf & "}" & lf & lf & "main \"$@\"" & lf
	
	return outText
end buildCompositeOutput

on removeItemAtIndex(theList, idx)
	set newList to {}
	repeat with i from 1 to count of theList
		if i is not idx then set end of newList to item i of theList
	end repeat
	return newList
end removeItemAtIndex

on joinLines(linesList)
	set prevDelims to AppleScript's text item delimiters
	set AppleScript's text item delimiters to return
	set resultText to linesList as text
	set AppleScript's text item delimiters to prevDelims
	return resultText
end joinLines

on normalizeLineEndings(theText, lf)
	set prevDelims to AppleScript's text item delimiters
	set AppleScript's text item delimiters to return
	set parts to text items of theText
	set AppleScript's text item delimiters to lf
	set normalizedText to parts as text
	set AppleScript's text item delimiters to prevDelims
	return normalizedText
end normalizeLineEndings
