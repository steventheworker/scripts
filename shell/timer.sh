timer() {
    # Get start time in seconds with nanoseconds
    local start=$(date +%s.%N)

    # Graceful exit on Ctrl+C
    trap 'echo -e "\nStopped."; return' INT

    echo "Timer started. Press Ctrl+C to stop."
    while true; do
    local now=$(date +%s.%N)

    # Pass start and now to awk to calculate and format HH:MM:SS.mmm
    awk -v start="$start" -v now="$now" 'BEGIN {
        elapsed = now - start;
        hours = int(elapsed / 3600);
        minutes = int((elapsed % 3600) / 60);
        seconds = int(elapsed % 60);
        millis = int((elapsed - int(elapsed)) * 1000);

        printf "\rElapsed: %02d:%02d:%02d.%03d", hours, minutes, seconds, millis;
    }'

    sleep 0.25
    done
}

