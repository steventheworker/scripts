#!/bin/bash
# Shared helpers for reclaimRAM and undo-reclaimRAM.
# Compatible with the system Bash shipped with macOS (Bash 3.2).

GPU_WIRED_LIMIT_MB="${GPU_WIRED_LIMIT_MB:-12288}"
STATE_DIR="${HOME}/Library/Application Support/reclaimRAM"
STATE_FILE="$STATE_DIR/state"
APP_LOG="$STATE_DIR/apps-to-reopen.txt"
PROCESS_LOG="$STATE_DIR/processes-signaled.tsv"
SPOTLIGHT_LOG="$STATE_DIR/spotlight-enabled-volumes.txt"

say() { printf '%s\n' "$*"; }

warn() { printf 'WARNING: %s\n' "$*" >&2; }

is_yes() {
    case "$1" in
        y|Y|yes|YES|Yes) return 0 ;;
        *) return 1 ;;
    esac
}

ask_yes_no() {
    # Usage: ask_yes_no "Question" yes|no
    local prompt="$1" default="$2" answer
    if [ "$default" = yes ]; then
        read -r -p "$prompt [Y/n] " answer
        answer="${answer:-Y}"
    else
        read -r -p "$prompt [y/N] " answer
        answer="${answer:-N}"
    fi
    is_yes "$answer"
}

start_state() {
    local mode="$1" gpu_previous
    mkdir -p "$STATE_DIR" || return 1
    chmod 700 "$STATE_DIR" 2>/dev/null || true

    if [ -f "$STATE_FILE" ]; then
        warn "An unreversed reclaimRAM run already exists: $STATE_FILE"
        say "Run ./undo-reclaimRAM before starting another run."
        return 1
    fi

    gpu_previous="$(/usr/sbin/sysctl -n iogpu.wired_limit_mb 2>/dev/null || true)"
    [ -n "$gpu_previous" ] || gpu_previous=unknown

    : > "$APP_LOG"
    : > "$PROCESS_LOG"
    : > "$SPOTLIGHT_LOG"
    chmod 600 "$APP_LOG" "$PROCESS_LOG" "$SPOTLIGHT_LOG" 2>/dev/null || true

    {
        printf 'VERSION=1\n'
        printf 'MODE=%s\n' "$mode"
        printf 'STARTED_AT=%s\n' "$(date '+%Y-%m-%d %H:%M:%S %Z')"
        printf 'GPU_PREVIOUS=%s\n' "$gpu_previous"
        printf 'GPU_CHANGED=0\n'
        printf 'SPOTLIGHT_CHANGED=0\n'
    } > "$STATE_FILE"
    chmod 600 "$STATE_FILE"
}

state_value() {
    local key="$1"
    [ -f "$STATE_FILE" ] || return 0
    /usr/bin/awk -F= -v key="$key" '$1 == key { value = substr($0, index($0, "=") + 1) } END { if (value != "") print value }' "$STATE_FILE"
}

set_state_value() {
    printf '%s=%s\n' "$1" "$2" >> "$STATE_FILE"
}

set_gpu_limit() {
    local current
    current="$(/usr/sbin/sysctl -n iogpu.wired_limit_mb 2>/dev/null || true)"
    if [ -z "$current" ]; then
        warn "Could not read iogpu.wired_limit_mb; leaving it unchanged so undo can remain exact."
        return 0
    fi
    if [ "$current" = "$GPU_WIRED_LIMIT_MB" ]; then
        say "GPU wired limit is already ${GPU_WIRED_LIMIT_MB} MB."
        return 0
    fi

    say "Setting iogpu.wired_limit_mb=${GPU_WIRED_LIMIT_MB}..."
    if sudo /usr/sbin/sysctl "iogpu.wired_limit_mb=${GPU_WIRED_LIMIT_MB}"; then
        set_state_value GPU_CHANGED 1
    else
        warn "Could not change iogpu.wired_limit_mb. Continuing with the current value."
    fi
}

app_is_running() {
    local app="$1" result
    result="$(/usr/bin/osascript -e "tell application \"System Events\" to return exists (application process \"$app\")" 2>/dev/null)" || return 2
    [ "$result" = true ]
}

quit_app() {
    # Quit through Apple Events; do not force-kill GUI apps that may have unsaved work.
    local app="$1" status i
    app_is_running "$app"
    status=$?
    if [ "$status" -eq 1 ]; then
        return 0
    elif [ "$status" -eq 2 ]; then
        warn "Could not inspect '$app'. Terminal may need permission to control System Events."
        return 1
    fi

    say "Quitting $app..."
    if ! /usr/bin/osascript -e "tell application \"$app\" to quit" >/dev/null 2>&1; then
        warn "Could not send a quit request to '$app'; leaving it alone."
        return 1
    fi

    i=0
    while [ "$i" -lt 12 ]; do
        sleep 0.5
        app_is_running "$app"
        status=$?
        if [ "$status" -eq 1 ]; then
            printf '%s\n' "$app" >> "$APP_LOG"
            say "Closed $app (recorded for undo)."
            return 0
        fi
        i=$((i + 1))
    done

    warn "$app did not exit after the quit request; it was not recorded for relaunch."
    return 1
}

quit_apps() {
    local app
    for app in "$@"; do
        quit_app "$app"
    done
}

stop_named_processes() {
    # Exact process-name matching only. Avoid broad pkill -f patterns that can
    # accidentally match this script, a terminal command, or unrelated apps.
    local process_name escaped_name pid sent
    for process_name in "$@"; do
        # pgrep accepts a regular expression even with -x; escape punctuation so
        # names containing periods are treated literally.
        escaped_name="$(printf '%s' "$process_name" | /usr/bin/sed 's/[][(){}.^$*+?|\\]/\\&/g')"
        for pid in $(/usr/bin/pgrep -x "$escaped_name" 2>/dev/null); do
            [ -n "$pid" ] || continue
            sent=0
            if /bin/kill -TERM "$pid" 2>/dev/null; then
                sent=1
            elif sudo /bin/kill -TERM "$pid" 2>/dev/null; then
                sent=1
            fi
            if [ "$sent" -eq 1 ]; then
                printf '%s\t%s\n' "$pid" "$process_name" >> "$PROCESS_LOG"
                say "Sent SIGTERM to $process_name (PID $pid)."
            else
                warn "Could not signal $process_name (PID $pid)."
            fi
        done
    done
}

snapshot_enabled_spotlight_volumes() {
    # mdutil -a -s prints each mount point on its own line, followed by status.
    /usr/bin/mdutil -a -s 2>/dev/null | /usr/bin/awk '
        /^\// && /:$/ {
            volume = $0
            sub(/:[[:space:]]*$/, "", volume)
            next
        }
        /^\// && /:[[:space:]]*Indexing enabled/ {
            volume = $0
            sub(/:[[:space:]]*Indexing enabled.*/, "", volume)
            print volume
            next
        }
        /Indexing enabled/ && volume != "" {
            print volume
            volume = ""
        }
    ' > "$SPOTLIGHT_LOG"
}

disable_spotlight() {
    snapshot_enabled_spotlight_volumes
    if [ ! -s "$SPOTLIGHT_LOG" ]; then
        say "No volumes currently report Spotlight indexing enabled; leaving Spotlight unchanged."
        return 0
    fi

    say "Disabling Spotlight indexing on all mounted volumes..."
    if sudo /usr/bin/mdutil -a -i off; then
        set_state_value SPOTLIGHT_CHANGED 1
        stop_named_processes mdworker mdworker_shared mds mds_stores corespotlightd managedcorespotlightd mdbulkimport
    else
        warn "mdutil could not disable indexing. No Spotlight restoration will be scheduled."
        : > "$SPOTLIGHT_LOG"
    fi
}

run_purge() {
    if [ -x /usr/bin/purge ]; then
        say "Running purge (legacy cache purge; its benefit may be limited)..."
        sudo /usr/bin/purge || warn "purge failed or is unavailable on this macOS version."
    else
        say "The purge command is not available on this macOS installation; skipping."
    fi
}

restore_spotlight() {
    local volume failed=0
    [ -s "$SPOTLIGHT_LOG" ] || return 0
    say "Restoring Spotlight indexing only on volumes that were enabled before this run..."
    while IFS= read -r volume; do
        [ -n "$volume" ] || continue
        if sudo /usr/bin/mdutil -i on "$volume"; then
            say "Re-enabled indexing on $volume."
        else
            warn "Could not re-enable indexing on $volume."
            failed=1
        fi
    done < "$SPOTLIGHT_LOG"
    return "$failed"
}

