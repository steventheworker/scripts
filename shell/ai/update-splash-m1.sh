#!/usr/bin/env zsh
# Update the unofficial Splash M1/M2 build (github.com/paperniuk/splash).
#
#   update-splash.sh                 update to the latest release
#   update-splash.sh --check         report installed and latest, change nothing
#   update-splash.sh --force         reinstall the latest release
#   update-splash.sh --keep 2        keep the new release plus one older one
#   update-splash.sh --no-restart    leave a running server alone (it keeps the old build)
#
# The official Splash (incoai/splash, `brew install incoai/tap/splash`, command
# `splash`) is never touched. Only `splash-m1` from this fork is updated.
#
# Old releases are pruned to `--keep` (default 1) because each one takes about
# 300 MB. To roll back to a kept release, rerun with
# SPLASH_M1_VERSION=<tag> (e.g. 1.8.0-m1.1) after installing it from its release
# page, or restore the pruned one with:
#   curl -fsSL https://github.com/paperniuk/splash/releases/download/<tag>/install-m1.sh | sh
set -euo pipefail

REPO=paperniuk/splash
APP=${SPLASH_M1_HOME:-"$HOME/Library/Application Support/Splash-M1"}
KEEP=${SPLASH_M1_KEEP:-1}
CHECK=0
FORCE=0
RESTART=auto          # auto | yes | no
SPACE_MB=600          # installer needs the tarball, the unpacked release and slack

die() { echo "update-splash: $*" >&2; exit 1; }

while [ $# -gt 0 ]; do
  case $1 in
    --check) CHECK=1 ;;
    --force) FORCE=1 ;;
    --no-restart) RESTART=no ;;
    --restart) RESTART=yes ;;
    --keep) shift; [ $# -gt 0 ] || die "--keep needs a number"; KEEP=$1 ;;
    --keep=*) KEEP=${1#*=} ;;
    -h|--help) awk 'NR>1 { if (!/^#/) exit; sub(/^# ?/, ""); print }' "$0"; exit 0 ;;
    *) die "unknown option $1 (try --help)" ;;
  esac
  shift
done

case $KEEP in ''|*[!0-9]*) die "--keep must be a number, got '$KEEP'" ;; esac

[ "$(uname -s)" = Darwin ] || die "needs macOS"

# Installed version: the release.json the installer writes, else the command.
installed() {
  local v=""
  if [ -f "$APP/current/release.json" ]; then
    v=$(plutil -extract version raw -o - "$APP/current/release.json" 2>/dev/null || true)
  fi
  if [ -z "$v" ] && command -v splash-m1 >/dev/null 2>&1; then
    v=$(splash-m1 --version 2>/dev/null | tr ' ' '\n' | grep -Em1 '^[0-9]+\.[0-9]+\.[0-9]+-m1(\.[0-9]+)?$' || true)
  fi
  printf '%s\n' "${v:-none}"
}

# Latest release tag, without the API's 60-requests-an-hour limit: the
# releases/latest redirect lands on /releases/tag/<tag>.
latest() {
  local url tag
  url=$(curl -fsSIL -o /dev/null -w '%{url_effective}' "https://github.com/$REPO/releases/latest") \
    || die "could not reach github.com/$REPO"
  tag=${url##*/tag/}
  case $tag in
    [0-9]*-m1*) printf '%s\n' "$tag" ;;
    *) die "unexpected release redirect: $url" ;;
  esac
}

# A running server keeps the build it started with, so it has to restart.
running_pids() {
  pgrep -f "Splash-M1/current" 2>/dev/null || true
}

launchd_label() {
  { launchctl list 2>/dev/null || true; } | awk '/[s]plash/ {print $3; exit}'
}

restart_service() {
  local label pids
  label=$(launchd_label)
  pids=$(running_pids)
  if [ -z "$pids" ]; then
    echo "No Splash server is running; nothing to restart."
    return 0
  fi
  if [ "$RESTART" = no ]; then
    echo "Left the running server alone (pid $(echo $pids)): it serves the old build"
    echo "until restarted. SIGTERM it, or rerun with --restart."
    return 0
  fi
  if [ -n "$label" ]; then
    if [ "$(id -u)" -eq 0 ]; then
      launchctl kickstart -k "system/$label" || die "kickstart system/$label failed"
    else
      launchctl kickstart -k "gui/$(id -u)/$label" || die "kickstart gui/$(id -u)/$label failed"
    fi
    echo "Restarted launchd job $label."
    return 0
  fi
  if [ "$RESTART" = auto ]; then
    echo "Server pid $(echo $pids) still runs the old build: no launchd job found to"
    echo "respawn it. Start it again however you started it, or use --restart to just"
    echo "stop it now."
    return 0
  fi
  kill $pids 2>/dev/null || true
  sleep 2
  echo "Stopped the old server; start it again with your usual command."
}

cur=$(installed)
new=$(latest)

echo "installed: $cur"
echo "latest:    $new"

if [ "$CHECK" = 1 ]; then
  [ "$cur" = "$new" ] && echo "Up to date." || echo "Update available: $new"
  exit 0
fi

if [ "$cur" = "$new" ] && [ "$FORCE" = 0 ]; then
  echo "Already up to date (use --force to reinstall)."
  exit 0
fi

mkdir -p "$APP"
avail=$(df -m "$APP" | awk 'NR==2 {print $4}')
[ "$avail" -ge "$SPACE_MB" ] \
  || die "only ${avail} MB free under $APP; the release needs about $SPACE_MB MB"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT INT TERM
echo "Fetching install-m1.sh for $new ..."
curl -fsSL "https://github.com/$REPO/releases/download/$new/install-m1.sh" -o "$tmp/install-m1.sh" \
  || die "could not download the installer for $new"

# The installer verifies the archive's SHA-256, unpacks next to the old release
# and repoints `current`, so a failed download leaves the old build in place.
echo "Installing $new ..."
SPLASH_M1_VERSION=$new SPLASH_M1_KEEP=$KEEP sh "$tmp/install-m1.sh" || die "installer failed"

now=$(installed)
[ "$now" = "$new" ] || die "installed version reads '$now', expected '$new'"
echo "Updated $cur -> $now"

restart_service
