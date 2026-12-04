use AppleScript version "2.5"
use framework "Foundation"
use scripting additions

property ROOT_DIR : "~/git/.gitignore"
property rootDir : ""
property lf:  ASCII character 10


on run argv
	main(argv)
end run

on main(argv)
	if ROOT_DIR starts with "~" then
		set rootDir to POSIX path of (path to home folder) & (text 2 thru -1 of ROOT_DIR)
	else
		set rootDir to POSIX path of ROOT_DIR
	end if

	set saveDirectory to missing value
	set terminalMode to false

	if (count of argv) > 0 then
		set terminalMode to true
		set saveDirectory to my resolveSaveDirectory(item 1 of argv)
	end if

	set allFiles to my listGitignoreFiles(rootDir)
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
		set resultMessage to my saveSelectedTemplates(selectedFiles, rootDir, saveDirectory, terminalMode)
		if terminalMode and resultMessage is not missing value then
			return resultMessage
		end if
	end if
end main

on resolveSaveDirectory(inputPath)
	set expandedPath to inputPath as text

	if expandedPath is "." then
		set expandedPath to do shell script "pwd -P"
	else if expandedPath begins with "~/" then
		set expandedPath to POSIX path of (path to home folder) & (text 3 thru -1 of expandedPath)
	else if expandedPath is "~" then
		set expandedPath to POSIX path of (path to home folder)
	else if expandedPath does not start with "/" then
		error "err: relative paths other than '.' are not supported"
	end if

	try
		set resolvedPath to do shell script "test -d " & quoted form of expandedPath & " && test -w " & quoted form of expandedPath & " && cd " & quoted form of expandedPath & " && pwd -P"
	on error
		error "err: invalid or unwritable directory: " & inputPath
	end try

	return resolvedPath
end resolveSaveDirectory


on listGitignoreFiles(rootPath)
	set cmd to "find " & quoted form of rootPath & " -type f -name '*.gitignore' | sort"
	set rawList to do shell script cmd
	if rawList is "" then return {}
	set fileList to paragraphs of rawList
	set cleanedList to {}
	repeat with p in fileList
		set filePath to contents of p
		if filePath is not "" then set end of cleanedList to my displayNameForPath(filePath, rootPath)
	end repeat
	return cleanedList
end listGitignoreFiles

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
		log "0 selected" # set end of outLines to "  (none)"
	else
		repeat with i from 1 to count of selectedFiles
			set end of outLines to ((i as string) & ". [x] " & (item i of selectedFiles))
		end repeat
	end if

	set selectedCount to count of selectedFiles
	if (count of unselectedFiles) is 0 then
		log "0 unselected" # set end of outLines to "  (none)"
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
	set end of outLines to "Empty input exits."

	return my joinLines(outLines)
end renderDialog


on saveSelectedTemplates(selectedFiles, rootPath, saveDirectory, terminalMode)
	if terminalMode is false then
		try
			set saveFolder to choose folder with prompt "Choose a folder to save the concatenated .gitignore file:"
		on error number -128
			return
		end try
		set saveDirectory to POSIX path of saveFolder
	end if

	if saveDirectory does not end with "/" then
		set saveDirectory to saveDirectory & "/"
	end if

	set savePath to saveDirectory & ".gitignore"
	set outText to my buildGitignoreOutput(selectedFiles, rootPath)
	set nsText to current application's NSString's stringWithString:outText
	set writeResult to nsText's writeToFile:savePath atomically:true encoding:(current application's NSUTF8StringEncoding) |error|:(missing value)

	if writeResult as boolean is false then
		error "err: failed to write " & savePath
	end if

	if terminalMode then
		return "Saved .gitignore to: " & savePath
	else
		display dialog "Saved .gitignore to: " & savePath buttons {"OK"} default button "OK"
	end if
end saveSelectedTemplates


on buildGitignoreOutput(selectedFiles, rootPath)
	# set lf to ASCII character 10
	set tocLines to {"####################" & lf & "# Table of contents:" & lf & "#==================="}
	set i to 0
	repeat with relPath in selectedFiles
		set i to i + 1
		set fileName to contents of relPath
		set end of tocLines to ("# " & i & ". " & fileName)
	end repeat
	set outText to my joinTexts(tocLines, lf) & lf & lf

	set i to 0
	repeat with relPath in selectedFiles
		set i to i + 1
		set fileName to contents of relPath
		set filePath to rootPath & "/" & fileName
		set outText to outText & lf & "# " & i & ". " & fileName & lf
		set fileText to do shell script "cat " & quoted form of filePath
		set outText to outText & my normalizeLineEndings(fileText, lf)
		set outText to outText & lf & lf
	end repeat

	return outText
end buildGitignoreOutput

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

on joinTexts(theList, delim)
	set prevDelims to AppleScript's text item delimiters
	set AppleScript's text item delimiters to delim
	set resultText to theList as text
	set AppleScript's text item delimiters to prevDelims
	return resultText
end joinTexts
