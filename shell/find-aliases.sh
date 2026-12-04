f() { rg --hidden --smart-case "$@" } 
ff() { rg -l --hidden --smart-case "$@" } 

# (reddit) fileswithext <ext> [max_depth]
findwithext() {
	if [ -z "${2}" ]; then
		find . -type f -name "*.${1}"
	else
		find . -maxdepth "${2}" -type f -name "*.${1}"
	fi
}

# findwithname <substring> [max_depth]
findwithname() {
	if [ -z "${2}" ]; then
		find . -iname "*${1}*"
	else
		find . -maxdepth "${2}" -iname "*${1}*"
	fi
}

# Colorize grep output (good for log files)
alias grep='grep --color=auto'
alias egrep='egrep --color=auto'
alias fgrep='fgrep --color=auto'

