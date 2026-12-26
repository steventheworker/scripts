a() {
    case "${1:-}" in
        t)
            local basename="pi"
            local name="$basename"
            local i=1

            # Loop until an unused session name is found
            while tmux has-session -t "$name" 2>/dev/null; do
                name="${basename}${i}"
                ((i++))
            done

            tmux new-session -s "$name" pi
            ;;
        m)
            ai-model
            ;;
        r)
            pi --no-session
            ;;
        s)
            echo "fedora agent-sandbox —since mac docker is not ram-efficient"
            ssh -t fedora 'agent-sandbox; exec bash -i'
#            agent-sandbox # todo: make config/ decide if we use local/external agent-sandbox (default should be local)
            ;;
        sf)
            echo "fedora agent-sandbox (repl) —since mac docker is not ram-efficient"
            ssh -t fedora 'agent-sandbox fresh; exec bash -i'
#            agent-sandbox fresh # todo: make config/ decide if we use local/external agent-sandbox (default should be local)
            ;;
        sr)
            a sf
            ;;
        sc)
            echo "fedora agent-sandbox (repl) —since mac docker is not ram-efficient"
            ssh -t fedora 'agent-sandbox clean; exec bash -i'
#            agent-sandbox clean # todo: make config/ decide if we use local/external agent-sandbox (default should be local)
            ;;
        c)
            a sc
            ;;
        clean)
            a sc
            ;;
        n)
            pi
            ;;
        "")
            pi -c
            ;;
        *)
            pi "$@"
            ;;
    esac
}
