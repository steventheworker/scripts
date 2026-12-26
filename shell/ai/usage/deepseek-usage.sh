#!/usr/bin/env bash
# Show DeepSeek API credit balance using curl + jq only (no installs).
# Auth: DEEPSEEK_API_KEY, else the deepseek provider in pi's ~/.pi/agent/models.json
# or ~/.pi/agent/auth.json (plain API key, so no login flow is needed).
# Note: DeepSeek exposes no per-window quota (no 5h/weekly limit) — only a balance.
set -euo pipefail

base="${DEEPSEEK_BASE:-}"
models_json="${PI_MODELS_JSON:-$HOME/.pi/agent/models.json}"
[[ -n "$base" && -f "$models_json" ]] || base=$(jq -r '(.providers // {}).deepseek.baseUrl // empty' "$models_json" 2>/dev/null)
[[ -n "$base" ]] || base="https://api.deepseek.com"

key="${DEEPSEEK_API_KEY:-${DEEPSEEK_KEY:-}}"
if [[ -z "$key" ]]; then
  for f in "$models_json" "${PI_AUTH_JSON:-$HOME/.pi/agent/auth.json}"; do
    [[ -f "$f" ]] || continue
    key=$(jq -r '(.providers // .) | .deepseek | (.apiKey // .access // empty)' "$f")
    [[ -n "$key" ]] && break
  done
fi
[[ -n "$key" ]] || { echo "no deepseek provider in ~/.pi/agent/models.json (and no DEEPSEEK_API_KEY)" >&2; exit 1; }

json=$(curl -fsS --max-time 20 \
  -H "Authorization: Bearer $key" \
  -H 'Accept: application/json' \
  "$base/user/balance") \
  || { echo "balance request failed (bad key? see https://platform.deepseek.com/api_keys)" >&2; exit 1; }

jq -r '
  (.balance_infos // []) as $infos
  | (if ($infos | length) == 0 then "no balance info" else
      [$infos[] | select(.currency == "USD")] as $pick
      | (($pick[0] // $infos[0])) as $b
      | "available : \(if .is_available then "yes" else "no -> add credits" end)\n"
        + "balance   : \($b.total_balance) \($b.currency)"
        + " (granted \($b.granted_balance), topped-up \($b.topped_up_balance))"
     end)
' <<<"$json"

# Spend/token history is only in the private Platform dashboard (platform.deepseek.com),
# which an API key cannot reach — use that page for per-day usage/cost.