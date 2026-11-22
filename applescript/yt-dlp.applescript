 on trim(txt)
     set oldTIDs to AppleScript's text item delimiters
     set AppleScript's text item delimiters to ""
     set txt to words of txt as string
     set AppleScript's text item delimiters to oldTIDs
     return txt
 end trim

 on youtubevid(youtubeURL)
     set videoID to ""

     -- Check for "youtube.com/watch?v="
     if youtubeURL contains "youtube.com/watch?v=" then
         set text item delimiters to "v="
         set urlParts to text items of youtubeURL
         set videoID to item 2 of urlParts
         set text item delimiters to "&"
         set videoID to text item 1 of videoID

     -- Check for "youtu.be/"
     else if youtubeURL contains "youtu.be/" then
         set text item delimiters to "/"
         set urlParts to text items of youtubeURL
         set videoID to last item of urlParts

     -- Assume it's a direct video ID
     else
         set videoID to youtubeURL
     end if

     set text item delimiters to ""
     return videoID
 end youtubevid

 tell application "System Events"
     tell (first application process whose frontmost is true)
         set frontApp to it
     end tell
 end tell

 set txt to text returned of (display dialog "url:" default answer "")
 if txt is equal to "" or (my trim(txt) is equal to "") then return

 set txt to my youtubevid(txt)

 tell application "iTerm"
     set newWindow to (create window with default profile)
     tell current session of newWindow
         write text "cd ~/Downloads && yt-dlp " & txt
     end tell
 end tell

 tell application (name of frontApp) to activate