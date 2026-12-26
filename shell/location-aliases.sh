# todo: support (non-home folder) or make exception for /Applications
export function location_alias() {
  cd "$HOME/$1" && l && git status -sb
  vi .
}

function location_file_alias() {
  dir=$(dirname "$HOME/$1")
  cd "$dir" && l && git status -sb
  vi "$HOME/$1"
}

# zsh locations / files
alias zshconfig="cd ~/.zshconfig && gs"
alias zshc="zshconfig"
alias zsha="cd $ZDOTDIR && vi zsh-aliases && gs"
alias zshai="ai-aliases"
alias zshmac="mac-aliases"
alias zshh="cd $ZDOTDIR && vi .zsh_history && gs"

# misc.
alias vimc="location_file_alias .config/nvim/init.lua"
alias sshc="vi $HOME/.ssh/config"

# default home folders
alias applications="location_alias /Applications"
alias "~applications"="location_alias Applications"
alias desktop="location_alias Desktop"
alias documents="location_alias Documents"
alias downloads="location_alias Downloads"
alias library="location_alias Library"
alias movies="location_alias Movies"
alias music="location_alias Music"
alias pictures="location_alias Pictures"
alias public="location_alias Public"

# user created
alias proj="location_alias proj"
alias scripts="location_alias scripts"
# alias notebook="" # open last recently used notebook
alias notebooks="location_alias proj/py/notebook-playground"
alias solodev="location_alias proj/solodev"
alias steviaOS="location_alias scripts/steviaOS/install"
alias steviaos="steviaOS"

# machines
alias house="ssh house"
alias m4air="ssh m4air"
alias fedora="ssh fedora"
alias iphone="ssh iphone"
alias ipad="ssh ipad"
alias asus="ssh asus"
alias purp="ssh purp"
# vms
alias ish="ssh ish"
# oracle machines
alias api="ssh api"
alias micro1="ssh micro1"

