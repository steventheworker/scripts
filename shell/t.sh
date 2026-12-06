t() {
    if [ $# -eq 0 ]; then
        timer
    elif [ $# -eq 1 ] && awk -v n="$1" 'BEGIN { exit !(n ~ /^[0-9]+([.][0-9]*)?$/ && n > 0) }'; then
        python3 - "$1" <<'PY'
import sys
import time

remaining = float(sys.argv[1])
end = time.monotonic() + remaining
while True:
    remaining = max(0.0, end - time.monotonic())
    print(f"\rTime remaining: {remaining:.1f}s", end="", flush=True)
    if remaining <= 0:
        break
    time.sleep(min(0.1, remaining))
print("\rTimer finished.          ")
PY
        osascript -e 'display notification "Timer is up." with title "Timer"' 2>/dev/null || printf '\a'
    else
        tmux "$@"
    fi
}

