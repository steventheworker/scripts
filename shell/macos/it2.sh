it2() {
    osascript ~/scripts/applescript/iTerm-workspace.applescript "$@"
}

# zoxide pick → cd if it's not an it2 workspace, otherwise run it2 as usual.
# Same workspace check as iTerm-workspace.applescript (both call it2-workspace-script.sh).
recentDirOrWksp() {
    local dir
    dir="$(zoxide query -i)" || return 1
    [[ -z "$dir" ]] && return 1
    if [[ -n "$(/Users/super/scripts/applescript/it2-workspace-script.sh "$dir")" ]]; then
        it2 "$dir"
    else
        cd "$dir" || return 1
    fi
}
alias playground="it2 ~/proj/py/notebook-playground"
alias backend="it2 ~/proj/py/steventheworker"
alias frontend="it2 ~/proj/tsx/portfolio"
alias pico="it2 ~/proj/obj-c/PicoHook"

alias userjs="it2 \"/Users/super/Library/Mobile Documents/com~apple~CloudDocs/safari-userscripts\""

