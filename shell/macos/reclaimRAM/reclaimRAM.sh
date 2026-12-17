#!/bin/bash
# Interactive reclaimRAM entry point for macOS.
# Do not run this script with sudo; it uses sudo only for privileged operations.

set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
. "$SCRIPT_DIR/reclaimRAM-common.sh"

CONFIG_FILE="$SCRIPT_DIR/reclaimRAM.conf"
if [ -f "$CONFIG_FILE" ]; then
    # User-owned, local configuration file.
    . "$CONFIG_FILE"
fi
GPU_WIRED_LIMIT_MB="${GPU_WIRED_LIMIT_MB:-12288}"
HEADLESS_LAUNCHD_LABEL="${HEADLESS_LAUNCHD_LABEL:-}"
case "$GPU_WIRED_LIMIT_MB" in
    ''|*[!0-9]*) echo "GPU_WIRED_LIMIT_MB must be a non-negative integer." >&2; exit 1 ;;
esac

if [ "$(/usr/bin/id -u)" -eq 0 ]; then
    echo "Do not run reclaimRAM with sudo. Run it as your normal user." >&2
    exit 1
fi

if [ ! -t 0 ]; then
    echo "Run reclaimRAM from an interactive Terminal session." >&2
    exit 1
fi

printf '\nPrepare this Mac for llama.cpp\n\n'
printf '1) Headless mode (clean up, then log out)\n'
printf '2) Desktop mode (stay logged in; choose cleanup groups)\n'
printf '3) Cancel\n\n'
read -r -p 'Select mode [1-3]: ' MODE_CHOICE

case "$MODE_CHOICE" in
    1) MODE=headless ;;
    2) MODE=desktop ;;
    *) echo "Cancelled; no changes made."; exit 0 ;;
esac

# Defaults requested by the user. In headless mode, these are applied without
# asking each question. Desktop mode asks per group and uses these as defaults.
if [ "$MODE" = headless ]; then
    DO_MY_APPS=yes
    DO_UTILITIES=yes
    DO_FINDER=yes
    DO_DOCKER=yes
    DO_BROWSERS=no
    DO_IDES=no
    DO_SPOTLIGHT=no
    DO_ICLOUD=yes
    DO_INTELLIGENCE=yes
    DO_COREDUET=yes
    DO_SHARING=no
    DO_PURGE=yes
else
    ask_yes_no "Quit your applications (DockAltTab, Dock Exposé, Dock Profiles, Recents, AutoScroll, etc.)?" yes && DO_MY_APPS=yes || DO_MY_APPS=no
    ask_yes_no "Quit utility/background apps (Alfred, Karabiner, LuLu, Tailscale, Mos, Stats, etc.)?" yes && DO_UTILITIES=yes || DO_UTILITIES=no
    ask_yes_no "Quit Finder?" yes && DO_FINDER=yes || DO_FINDER=no
    ask_yes_no "Quit Docker Desktop (this will stop its running containers)?" yes && DO_DOCKER=yes || DO_DOCKER=no
    ask_yes_no "Quit running browsers (Safari, Chrome, Firefox, Arc, Edge, etc.)?" no && DO_BROWSERS=yes || DO_BROWSERS=no
    ask_yes_no "Quit running IDEs (Xcode, VSCode, VSCodium, JetBrains IDEs, Cursor, etc.)?" no && DO_IDES=yes || DO_IDES=no
    ask_yes_no "Disable Spotlight indexing on all mounted volumes?" no && DO_SPOTLIGHT=yes || DO_SPOTLIGHT=no
    ask_yes_no "Stop selected iCloud synchronization processes?" yes && DO_ICLOUD=yes || DO_ICLOUD=no
    ask_yes_no "Stop selected Apple Intelligence / Siri processes?" yes && DO_INTELLIGENCE=yes || DO_INTELLIGENCE=no
    ask_yes_no "Stop selected CoreDuet / Knowledge Agent processes?" yes && DO_COREDUET=yes || DO_COREDUET=no
    ask_yes_no "Stop Bluetooth, AirPlay, HomeKit, and sharing processes?" no && DO_SHARING=yes || DO_SHARING=no
    ask_yes_no "Run sudo purge (legacy cache purge; benefit may be limited)?" yes && DO_PURGE=yes || DO_PURGE=no
fi

printf '\nSelected cleanup:\n'
printf '  My applications:             %s\n' "$DO_MY_APPS"
printf '  Utilities/background apps:   %s\n' "$DO_UTILITIES"
printf '  Finder:                      %s\n' "$DO_FINDER"
printf '  Docker Desktop:              %s\n' "$DO_DOCKER"
printf '  Browsers:                    %s\n' "$DO_BROWSERS"
printf '  IDEs:                        %s\n' "$DO_IDES"
printf '  Disable Spotlight indexing:  %s\n' "$DO_SPOTLIGHT"
printf '  iCloud processes:            %s\n' "$DO_ICLOUD"
printf '  Apple Intelligence / Siri:   %s\n' "$DO_INTELLIGENCE"
printf '  CoreDuet / Knowledge Agents: %s\n' "$DO_COREDUET"
printf '  Sharing services:            %s\n' "$DO_SHARING"
printf '  purge:                       %s\n' "$DO_PURGE"
printf '\n'

if [ "$MODE" = headless ]; then
    echo "Headless mode will log out of this GUI session after cleanup."
    echo "Save your work first. The normal macOS logout flow will be requested."
else
    echo "Desktop mode will leave your session logged in."
fi
if ! ask_yes_no "Proceed?" no; then
    echo "Cancelled; no changes made."
    exit 0
fi

# Obtain sudo credentials before modifying anything.
if ! sudo -v; then
    echo "Could not authenticate with sudo; no changes made." >&2
    exit 1
fi

if ! start_state "$MODE"; then
    exit 1
fi

say "\nApplying GPU wired-memory limit..."
set_gpu_limit

if [ "$DO_MY_APPS" = yes ]; then
    say "\nMy applications"
    quit_apps "DockAltTab" "Dock Exposé" "Dock Profiles" "MacTabletMode" "Recents" "AutoScroll"
    stop_named_processes screenhook
fi

if [ "$DO_UTILITIES" = yes ]; then
    say "\nUtilities and background apps"
    quit_apps "Karabiner-Elements" "Karabiner-EventViewer" "LuLu" "Tailscale" \
        "uFocus macOS QuickLook" "AltTab" "Alfred" "Mos" "JetBrains Toolbox" \
        "Stats" "BetterTouchTool" "ScreenHint" "Pure Paste" "Shazam" \
        "Weather" "News" "Journal" "Widget" "Mail"
    stop_named_processes Karabiner-NotificationWindow karabiner_grabber karabiner_observer \
        com.objective-see.lulu.extension io.tailscale.ipn.macsys.network-extension \
        jetbrains-toolbox shazamd
fi

if [ "$DO_FINDER" = yes ]; then
    say "\nFinder"
    quit_app Finder
fi

if [ "$DO_DOCKER" = yes ]; then
    say "\nDocker Desktop"
    quit_app Docker
fi

if [ "$DO_BROWSERS" = yes ]; then
    say "\nBrowsers"
    quit_apps Safari "Google Chrome" Firefox "Brave Browser" "Microsoft Edge" Arc Vivaldi Opera Orion Chromium
fi

if [ "$DO_IDES" = yes ]; then
    say "\nIDEs"
    quit_apps Xcode "Visual Studio Code" VSCodium Cursor "Sublime Text" "Script Editor" Automator Shortcuts \
        "PyCharm" "WebStorm" "IntelliJ IDEA" GoLand Rider DataGrip "Android Studio" \
        CLion Rubymine AppCode phpstorm
fi

if [ "$DO_ICLOUD" = yes ]; then
    say "\niCloud-related processes"
    stop_named_processes bird cloudphotod com.apple.iCloudHelper mapssyncd appleaccountd
fi

if [ "$DO_INTELLIGENCE" = yes ]; then
    say "\nApple Intelligence / Siri processes"
    stop_named_processes siri siriactionsd intelligence mlhostd mlruntimed \
        intelligenceplatformd intelligencecontextd intelligencetasksd \
        privatecloudcomputed textunderstandingd naturallanguaged \
        localspeechrecognition AppleIntelligence ContextService \
        voice_shortcut_assistant VoiceShortcuts
fi

if [ "$DO_COREDUET" = yes ]; then
    say "\nCoreDuet / Knowledge Agent processes"
    stop_named_processes duet suggestd knowledge-agent proactiveeventtrackerd \
        coreduet duetexpertd coremacprocland
fi

if [ "$DO_SHARING" = yes ]; then
    say "\nSharing / media services"
    stop_named_processes REMD sharingd RapportDaemon bluetoothd AirPlayXPCHelper homed
fi

if [ "$DO_SPOTLIGHT" = yes ]; then
    say "\nSpotlight"
    disable_spotlight
else
    say "\nLeaving Spotlight indexing unchanged."
fi

if [ "$DO_PURGE" = yes ]; then
    say "\nMemory/cache cleanup"
    run_purge
fi

printf '\nCleanup finished. State and undo records are in:\n%s\n' "$STATE_DIR"
printf 'Run ./undo-reclaimRAM after logging back in to restore the recorded changes.\n'

if [ "$MODE" = desktop ]; then
    echo "Desktop cleanup complete; you remain logged in."
    exit 0
fi

if [ -n "$HEADLESS_LAUNCHD_LABEL" ]; then
    case "$HEADLESS_LAUNCHD_LABEL" in
        *[!A-Za-z0-9._-]*)
            warn "HEADLESS_LAUNCHD_LABEL contains unsupported characters; not attempting to start it."
            ;;
        *)
            say "\nStarting system LaunchDaemon: $HEADLESS_LAUNCHD_LABEL"
            if ! sudo /bin/launchctl kickstart -k "system/$HEADLESS_LAUNCHD_LABEL"; then
                warn "Could not kickstart system/$HEADLESS_LAUNCHD_LABEL."
                if ! ask_yes_no "Log out anyway?" no; then
                    echo "Not logging out. Cleanup remains active; run ./undo-reclaimRAM to reverse it."
                    exit 1
                fi
            fi
            ;;
    esac
else
    warn "No HEADLESS_LAUNCHD_LABEL is configured. This script does not install or start llama.cpp."
    say "Your server must already be managed by a system LaunchDaemon (not a GUI LaunchAgent), or be started separately."
fi

if ask_yes_no "Log out now?" no; then
    /usr/bin/osascript -e 'tell application "System Events" to log out'
else
    echo "Not logging out. Cleanup remains active; run ./undo-reclaimRAM to reverse it."
fi
