 tell application "System Events"
     repeat until not (exists window 1 of process "universalAccessAuthWarn")
         tell process "universalAccessAuthWarn"
             tell window 1
                 click button 1
             end tell
         end tell
     end repeat
 end tell