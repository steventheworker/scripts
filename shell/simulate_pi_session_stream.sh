#!/usr/bin/env bash
# Usage: ./stream_pi_session.sh 30

set -euo pipefail

if [[ $# -ne 1 ]] || ! [[ "$1" =~ ^[0-9]+([.][0-9]+)?$ ]] || ! awk -v r="$1" 'BEGIN { exit !(r > 0) }'; then
    echo "Usage: $0 <positive tok/s>" >&2
    exit 1
fi

SESSION_DIR="$HOME/.pi/agent/sessions"

if [[ ! -d "$SESSION_DIR" ]]; then
    echo "Session directory not found: $SESSION_DIR" >&2
    exit 1
fi

python3 - "$1" "$SESSION_DIR" <<'PY'
import os
import re
import sys
import time

rate = float(sys.argv[1])
session_dir = sys.argv[2]
deadline = time.monotonic()

# Approximate token boundaries: words, numbers, and individual punctuation.
token_pattern = re.compile(r"\s+|[\w]+|[^\w\s]", re.UNICODE)

files = []
for root, dirs, names in os.walk(session_dir):
    dirs.sort()
    for name in sorted(names):
        if name.endswith((".json", ".jsonl")):
            files.append(os.path.join(root, name))

for path in files:
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as f:
            for line in f:
                line = line.replace(r"\n", "\n")
                for match in token_pattern.finditer(line):
                    chunk = match.group()
                    sys.stdout.write(chunk)
                    sys.stdout.flush()

                    # Pace non-whitespace chunks as tokens.
                    if not chunk.isspace():
                        deadline += 1 / rate
                        delay = deadline - time.monotonic()
                        if delay > 0:
                            time.sleep(delay)
    except OSError as e:
        print(f"Error reading {path}: {e}", file=sys.stderr)
PY
