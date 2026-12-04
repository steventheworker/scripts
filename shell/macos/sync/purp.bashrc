# Shared aliases and AI helpers for purp's interactive Bash sessions.
# Keep this POSIX/Bash-compatible; this is not sourced by the zsh configuration.

# Basic aliases
alias nano='vi'
alias h='history'
alias l='ls -A1'
alias ll='ls -lah --color=auto'
alias grep='grep --color=auto'
alias egrep='egrep --color=auto'
alias fgrep='fgrep --color=auto'
alias cp='cp -i'
alias mv='mv -i'
alias rm='rm -i'
alias df='df -h'
alias free='free -m'
alias psmem='ps auxf | sort -nr -k 4 | head -5'
alias pscpu='ps auxf | sort -nr -k 3 | head -5'

f() { rg --hidden --smart-case "$@"; }

# Keep zoxide's own `z`, `zi`, and `cd` integration intact. This delegates
# selection to zoxide's `zi`; no cd override or fallback is installed.
recentDirOrWksp() {
    zi "$@"
}

# Git shortcuts
g() {
    if (( $# == 0 )); then git status; else git "$@"; fi
}
ga() { if (( $# )); then git add -- "$@"; else git add -A .; fi; }
alias gl='git log --color --graph --oneline --decorate'
alias glf='git log --format=fuller'
alias gi='git init'
alias gap='git add -p'
alias hunk='git add -p'
alias gc='git commit'
alias gd='git diff'
alias gs='git status -sb'
alias gf='git fetch'
alias gp='git push'
alias gP='git pull'
alias m='git checkout main'
alias s='git checkout stable'
alias dev='git checkout dev'

# AI helpers. Pi configuration is intentionally not synced or modified.
# `/model` remains a zsh alias; Bash cannot alias a slash-prefixed command, so
# expose the same picker as `model` in Bash.
alias model="$HOME/.zshconfig/ai/bin/ai-model"

# tmux convenience: `tmux l` lists sessions; `t` starts a timer, while
# `t <tmux args...>` forwards to tmux.
tmux() {
    if [[ ${1:-} == l ]]; then
        command tmux ls
    else
        command tmux "$@"
    fi
}

timer() {
    local start=$SECONDS elapsed hours minutes seconds interrupted=0 old_int_trap
    old_int_trap=$(trap -p INT)
    trap 'interrupted=1' INT
    printf 'Timer started. Press Ctrl+C to stop.\n'
    while (( ! interrupted )); do
        elapsed=$((SECONDS - start))
        hours=$((elapsed / 3600))
        minutes=$(((elapsed % 3600) / 60))
        seconds=$((elapsed % 60))
        printf '\rElapsed: %02d:%02d:%02d' "$hours" "$minutes" "$seconds"
        sleep 0.25 || :
    done
    printf '\nStopped.\n'
    trap - INT
    [[ -n "$old_int_trap" ]] && eval "$old_int_trap"
    return 130
}

t() {
    if (( $# == 0 )); then timer; else tmux "$@"; fi
}

# Rebind the former zsh shortcuts in Bash/Readline. Ctrl+Z is normally
# intercepted by the tty as SIGTSTP, so disable that key's suspend action.
if [[ $- == *i* ]]; then
    stty susp undef 2>/dev/null || :
    bind '"\C-z":"zi\n"' 2>/dev/null || :
    bind '"®":"recentDirOrWksp\n"' 2>/dev/null || :
fi

# Pi itself and Pi configuration are intentionally left untouched.
if command -v tmux >/dev/null 2>&1; then
    a() {
        local name=pi i=1
        while tmux has-session -t "$name" 2>/dev/null; do
            name="pi$i"
            ((i++))
        done
        tmux new-session -s "$name" pi
    }
fi

alias q='sgpt'
alias sgpt-model="$HOME/.config/shell_gpt/sgpt-model.sh"
alias sgptr-model='sgpt-model'
alias qmodel='sgpt-model'
alias qls='q --list-chats'
alias ql='qls'
alias qcat='q --show-chat'

qc() {
    local chat=$RANDOM
    if (( $# == 1 )); then
        q --chat "$chat" "$1"
    elif (( $# == 2 )); then
        q --chat "$1" "$2"
        chat=$1
    else
        printf 'Usage: qc <prompt> | qc <chat-name> <prompt>\n' >&2
        return 2
    fi
    printf '\nqc "%s" ""\n' "$chat"
}

# Start a fresh ShellGPT REPL each time without relying on iTerm/osascript.
sgptr() {
    local text="$*" timestamp
    timestamp=$(date +%s)
    [[ -n "$text" ]] && printf '\033]0;gpt:%s\007' "$text"
    command sgpt --repl "${timestamp}_${RANDOM}"
}

qrm() {
    if (( $# == 0 )); then
        printf 'Usage: qrm <chat-name-or-path>\n' >&2
        return 2
    fi
    local target
    target=$(q --list-chats 2>/dev/null | grep -F -- "$1" | head -n 1)
    if [[ -n "$target" && -e "$target" ]]; then
        rm -- "$target"
    elif [[ -e "$1" ]]; then
        rm -- "$1"
    else
        printf 'No matching chat found: %s\n' "$1" >&2
        return 1
    fi
}
