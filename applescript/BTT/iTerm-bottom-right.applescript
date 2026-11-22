# bound to cmd+shift+p (bottom right corner) and 'Open with Vim' (automator app & workflow)

# get mouse position w/ objC (aka: use framework "AppKit")
set X to 0
set Y to 0
use framework "AppKit"
tell the current application
	set W to NSWidth(its NSScreen's mainScreen's frame)
	set H to NSHeight(its NSScreen's mainScreen's frame)
end tell

tell application "System Events"
	tell process "iTerm2"
		set win to first window whose value of attribute "AXMain" is equal to true
		set _ws to size of win
		set winWidth to 550
		set winHeight to 500
		set position of win to {W - winWidth, H - winHeight}
		set size of win to {winWidth, winHeight}
	end tell
end tell

