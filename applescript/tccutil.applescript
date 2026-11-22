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

set txt to text returned of (display dialog "bundle identifier / app path (drag .app here):" default answer "") # app path
if txt is equal to "" or (my trim(txt) is equal to "") then return
set bid to my bidWithPath(txt)
if bid is equal to "" or (my trim(bid) is equal to "") then return
do shell script "tccutil reset All " & bid