#!/usr/bin/env bash
set -euo pipefail

config_dir="${AGENT_CONFIG_DIR:-/config}"
agent_dir="${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}"

mkdir -p "$agent_dir"

# Recipe-managed model configuration is refreshed on every container start.
if [[ -f "$config_dir/models.json" ]]; then
    cp "$config_dir/models.json" "$agent_dir/models.json"
fi

# Seed a fresh profile once; afterwards the profile in the named volume owns
# its own settings.
for file in settings.json AGENTS.md; do
    if [[ -f "$config_dir/$file" && ! -e "$agent_dir/$file" ]]; then
        cp "$config_dir/$file" "$agent_dir/$file"
    fi
done

if [[ $# -eq 0 ]]; then
    set -- sleep infinity
fi

exec "$@"
