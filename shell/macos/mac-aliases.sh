[[ -f "$HOME/scripts/shell/macos/it2.sh" ]] && source "$HOME/scripts/shell/macos/it2.sh"
[[ -f "$HOME/scripts/shell/macos/brew-steep.sh" ]] && source "$HOME/scripts/shell/macos/brew-steep.sh"
[[ -f "$HOME/scripts/shell/macos/goop.sh" ]] && source "$HOME/scripts/shell/macos/goop.sh"
[[ -f "$HOME/scripts/shell/macos/clam.sh" ]] && source "$HOME/scripts/shell/macos/clam.sh"
alias house-install="~/scripts/shell/macos/sync/house-install"
alias house-clone='ssh fedora "~/scripts/shell/macos/sync/house-clone"'
alias house-sync="~/scripts/shell/macos/sync/house-sync"
alias fedora-sync="~/scripts/shell/macos/sync/fedora-sync"
alias purp-sync="~/scripts/shell/macos/sync/purp-sync"
alias git-sync="~/scripts/shell/macos/sync/git-sync"
alias gitsync="git-sync"

# apps
alias code="codium"
alias xcode="open -a Xcode"
alias storm="open -a $HOME/Applications/JetBrains\ Toolbox/WebStorm.app/Contents/MacOS/webstorm"
alias charm="open -a $HOME/Applications/JetBrains\ Toolbox/PyCharm.app/Contents/MacOS/pycharm"
alias idea="open -a $HOME/Applications/JetBrains\ Toolbox/Intellij\ IDEA.app/Contents/MacOS/idea"
alias osastorm="open -a /System/Applications/Utilities/Script\ Editor.app/Contents/MacOS/Script\ Editor"
alias osa="osascript"
alias vlc="open -a '$HOME/Library/Developer/Xcode/DerivedData/vlcwrapper-dhdnggkvgrudmlfiinnergwixcxw/Build/Products/Debug/vlcwrapper.app'"

# utilities
alias restore-clamshell="~/scripts/swift/restore-clamshell"
