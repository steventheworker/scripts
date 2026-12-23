#!/usr/bin/env bash
# Show ChatGPT / Codex subscription usage using pi's OAuth token. Needs only curl + jq (no installs).
set -euo pipefail

auth="${PI_AUTH_JSON:-$HOME/.pi/agent/auth.json}"
[[ -f "$auth" ]] || { echo "no auth file at $auth" >&2; exit 1; }

token=$(jq -r '."openai-codex".access // empty' "$auth")
acct=$(jq -r '."openai-codex".accountId // empty' "$auth")
[[ -n "$token" ]] || { echo "no openai-codex entry in $auth (run /login in pi)" >&2; exit 1; }

body=$(curl -fsS --max-time 20 \
  -H "Authorization: Bearer $token" \
  -H "ChatGPT-Account-Id: ${acct:-}" \
  -H 'User-Agent: codex_cli_rs/0.0.0' \
  https://chatgpt.com/backend-api/wham/usage) \
  || { echo "request failed (token expired? re-login with /login in pi)" >&2; exit 1; }

jq -r --argjson now "$(date +%s)" '
  .rate_limit as $r
  | (($r.primary_window.reset_at   - $now) | floor) as $ps
  | (($r.secondary_window.reset_at - $now) | floor) as $ws
  | "plan: \(.plan_type)    allowed: \($r.allowed)\n"
    + "5h window : \($r.primary_window.used_percent)% used, resets in \($ps/3600|floor)h \($ps%3600/60|floor)m\n"
    + "weekly    : \($r.secondary_window.used_percent)% used, resets in \($ws/86400|floor)d \($ws%86400/3600|floor)h"
    + (if (.credits.has_credits or .credits.unlimited) then "\ncredits: balance \(.credits.balance), unlimited \(.credits.unlimited)" else "" end)
' <<<"$body"