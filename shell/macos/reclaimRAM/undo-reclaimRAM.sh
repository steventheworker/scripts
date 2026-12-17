#!/bin/bash
# Restore changes recorded by reclaimRAM.

set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
. "$SCRIPT_DIR/reclaimRAM-common.sh"

if [ "$(/usr/bin/id -u)" -eq 0 ]; then
    echo "Do not run undo-reclaimRAM with sudo. Run it as your normal user." >&2
    exit 1
fi

# The point of reclaiming RAM is to run a llama server. If one is already
# running, un-reclaiming defeats that purpose unless we stop it first.
if pgrep -f "llama-server" >/dev/null 2>&1; then
    say "llama server is running."
    if ask_yes_no "kill-llama?" no; then
        pkill -f "llama-server"
        sleep 1.5
        if pgrep -f "llama-server" >/dev/null 2>&1; then
            pkill -9 -f "llama-server"
        fi
        say "Previous llama-server stopped."
    else
        echo "Keeping the reclaim active so llama can run. Run ./undo-reclaimRAM again after stopping llama-server."
        exit 0
    fi
fi

if [ ! -f "$STATE_FILE" ]; then
    echo "No active reclaimRAM state was found at: $STATE_FILE"
    exit 0
fi

MODE="$(state_value MODE)"
STARTED_AT="$(state_value STARTED_AT)"
GPU_CHANGED="$(state_value GPU_CHANGED)"
GPU_PREVIOUS="$(state_value GPU_PREVIOUS)"
SPOTLIGHT_CHANGED="$(state_value SPOTLIGHT_CHANGED)"

printf 'Undo reclaimRAM (%s; started %s)\n\n' "${MODE:-unknown mode}" "${STARTED_AT:-unknown time}"
echo "This will restore the recorded GPU and Spotlight settings and reopen apps that this run successfully quit."
if ! ask_yes_no "Proceed with undo?" no; then
    echo "Cancelled."
    exit 0
fi

if ! sudo -v; then
    echo "Could not authenticate with sudo; no changes made." >&2
    exit 1
fi

undo_failed=0

if [ "$SPOTLIGHT_CHANGED" = 1 ]; then
    if ! restore_spotlight; then
        undo_failed=1
    fi
else
    say "Spotlight indexing was not changed by this run."
fi

if [ "$GPU_CHANGED" = 1 ] && [ -n "${GPU_PREVIOUS:-}" ] && [ "$GPU_PREVIOUS" != unknown ]; then
    say "Restoring iogpu.wired_limit_mb to its previous value (${GPU_PREVIOUS} MB)..."
    case "$GPU_PREVIOUS" in
        *[!0-9]*) warn "Recorded GPU value is not numeric; cannot safely restore it."; undo_failed=1 ;;
        *)
            if ! sudo /usr/sbin/sysctl "iogpu.wired_limit_mb=${GPU_PREVIOUS}"; then
                warn "Could not restore the previous GPU wired limit."
                undo_failed=1
            fi
            ;;
    esac
else
    say "GPU wired limit was not changed by this run."
fi

if [ -s "$APP_LOG" ]; then
    say "\nReopening applications that were running and successfully quit by reclaimRAM..."
    while IFS= read -r app; do
        [ -n "$app" ] || continue
        app_is_running "$app"
        status=$?
        if [ "$status" -eq 0 ]; then
            say "$app is already running; leaving it alone."
        elif [ "$status" -eq 2 ]; then
            warn "Could not check whether '$app' is running; attempting to open it."
            if ! /usr/bin/open -a "$app"; then
                warn "Could not reopen '$app'."
                undo_failed=1
            fi
        else
            if ! /usr/bin/open -a "$app"; then
                warn "Could not reopen '$app'."
                undo_failed=1
            fi
        fi
    done < "$APP_LOG"
else
    say "No GUI applications were successfully quit by this run."
fi

if [ -s "$PROCESS_LOG" ]; then
    printf '\nSystem/background processes signaled during reclaimRAM:\n'
    printf '  PID\tProcess\n'
    while IFS="$(printf '\t')" read -r pid process_name; do
        [ -n "$pid" ] || continue
        printf '  %s\t%s\n' "$pid" "$process_name"
    done < "$PROCESS_LOG"
    say "These processes are not relaunched by PID: many are launchd-managed and macOS normally restarts them as needed."
    say "If a particular service remains unavailable, log out/in or restart the Mac rather than blindly kickstarting every recorded process."
else
    say "No background/system processes were successfully signaled."
fi

# Preserve a summary. Keep active state if any restoration step failed so the
# user can correct the problem and retry undo without losing the record.
REPORT="$STATE_DIR/last-undo-report.txt"
{
    printf 'Undo completed: %s\n' "$(date '+%Y-%m-%d %H:%M:%S %Z')"
    printf 'Original run: %s (%s)\n' "${MODE:-unknown mode}" "${STARTED_AT:-unknown time}"
    printf '\nApplications reopened/attempted:\n'
    if [ -s "$APP_LOG" ]; then cat "$APP_LOG"; else echo '(none)'; fi
    printf '\nProcesses signaled (not manually restarted):\n'
    if [ -s "$PROCESS_LOG" ]; then cat "$PROCESS_LOG"; else echo '(none)'; fi
} > "$REPORT"
chmod 600 "$REPORT" 2>/dev/null || true

if [ "$undo_failed" -eq 0 ]; then
    rm -f "$STATE_FILE" "$APP_LOG" "$PROCESS_LOG" "$SPOTLIGHT_LOG"
    echo "\nUndo completed. A summary remains at: $REPORT"
else
    warn "One or more restoration steps failed. The state files were retained so you can retry ./undo-reclaimRAM."
    echo "Details: $REPORT"
    exit 1
fi

