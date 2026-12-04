a() {
    local basename="pi"
    local name="$basename"
    local i=1

    # Loop until an unused session name is found
    while tmux has-session -t "$name" 2>/dev/null; do
        name="${basename}${i}"
        ((i++))
    done

    tmux new-session -s "$name" pi
}

