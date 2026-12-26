git() {
    if [ $# -eq 0 ]; then
      command git
      sleep 0.333
      location_alias git
    else
      command git "$@"
    fi
}
g() {
    if [ $# -eq 0 ]; then
        git status
    else
        git "$@"
    fi
}

alias git nuke="git reset HEAD --hard && git clean -fdx"
alias gl="git log --color --graph --pretty=format:'%Cred%h%Creset -%C(yellow)%d%Creset %s %Cgreen(%cr) %C(bold blue)<%an>%Creset' --abbrev-commit" # includes tags
alias glf="git log --format=fuller"
alias gi="git init"
alias gap="git add -p"
alias hunk="git add -p" # • y: Stage this hunk • n: Do not stage this hunk • q: Quit; do not stage this hunk nor any of the remaining ones • a: Stage this hunk and all the remaining ones • d: Do not stage this hunk nor any of the remaining ones • s: Split the hunk into smaller ones • e: Manually edit the current hunk • ?: Display help
# git add: bare 'ga' → `git add -A .`, otherwise passes args through as `git add <args>`
ga() { if (( $# )); then git add -- "$@"; else git add -A .; fi }
alias gc='GIT_EDITOR="nvim +startinsert" git commit' # autostart git commit in edit/insert mode 
alias gC='git checkout'
alias gd="git diff"
alias gs="git status -sb"
alias gb='git checkout $(git branch | fzf)'
alias gf="git fetch"
alias gp="git push"
alias gP="git pull"
alias m="git checkout main"
alias s="git checkout stable"
alias dev="git checkout dev"

