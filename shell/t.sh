t() {
    if [ $# -eq 0 ]; then
        timer
    else
        tmux "$@"
    fi
}

