#!/usr/bin/env bash
# Usage: ./scripts/use-creds.sh <ACCOUNT_ID> <API_TOKEN>
# Writes .env, restarts the container, and smoke-tests the credentials.
set -euo pipefail

if [ $# -ne 2 ]; then
    echo "Usage: $0 <CLOUDFLARE_ACCOUNT_ID> <CLOUDFLARE_API_TOKEN>" >&2
    exit 1
fi

ACCOUNT_ID="$1"
API_TOKEN="$2"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

# 1. Write .env (gitignored)
cat > "$ROOT/.env" <<EOF
CLOUDFLARE_ACCOUNT_ID=$ACCOUNT_ID
CLOUDFLARE_API_TOKEN=$API_TOKEN
EOF
echo "✓ wrote .env"

# 2. Restart container so Lucee picks up the env
( cd "$ROOT" && docker compose up -d >/dev/null )
echo "✓ container restarted"

# 3. Direct smoke test against Cloudflare (1x1-ish flux generation)
echo "→ testing credentials against Cloudflare Workers AI..."
HTTP=$(curl -s -o /tmp/cf_smoke.out -w "%{http_code}" \
    -X POST "https://api.cloudflare.com/client/v4/accounts/${ACCOUNT_ID}/ai/run/@cf/black-forest-labs/flux-1-schnell" \
    -H "Authorization: Bearer ${API_TOKEN}" \
    -H "Content-Type: application/json" \
    --data '{"prompt":"a tiny red apple on white","num_steps":4}')

if [ "$HTTP" = "200" ]; then
    echo "✓ credentials work (HTTP 200). Open http://localhost/generate.cfm and generate away."
else
    echo "✗ Cloudflare returned HTTP $HTTP. Response:" >&2
    head -c 400 /tmp/cf_smoke.out >&2; echo >&2
    echo "  Check the token has the 'Workers AI' permission and the account ID is correct." >&2
    exit 1
fi
