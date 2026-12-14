#!/usr/bin/env bash
# Build cv.stanimeros.com into dist/ and, with --yes, deploy it to Cloudflare Pages.
#   ./deploy.sh          -> build dist/ only (dry run)
#   ./deploy.sh --yes    -> build and deploy to the Pages project "cv" (production)
#   ./deploy.sh --serve  -> build and preview at http://localhost:4321
# Token: CLOUDFLARE_API_TOKEN from the environment, or from $CF_ENV_FILE
# (default ~/Developer/ai-assistant/.local/cloudflare/.env). Never commit it.
set -euo pipefail
cd "$(dirname "$0")"

mode=build
for arg in "$@"; do
  case "$arg" in
    --yes) mode=deploy ;;
    --serve) mode=serve ;;
    *) echo "Usage: $0 [--yes|--serve]" >&2; exit 1 ;;
  esac
done

project=cv
domain=cv.stanimeros.com
zone_name=stanimeros.com

[[ -d node_modules ]] || npm install --silent

rm -rf dist && mkdir dist
cp src/index.html src/og.png src/photo.jpg dist/
npx tailwindcss -i src/style.css -o dist/style.css --minify
[[ -s dist/style.css ]] || { echo "Tailwind build failed (no output)" >&2; exit 1; }
grep -q -- '--color-paper' dist/style.css && grep -q -- '.bg-paper{' dist/style.css \
  || { echo "dist/style.css looks like stale or uncompiled CSS; fix the Tailwind build" >&2; exit 1; }
css_v=$(shasum -a 256 dist/style.css | awk '{print substr($1,1,12)}')
sed -i '' "s/href=\"style.css\"/href=\"style.css?v=${css_v}\"/" dist/index.html
cat > dist/_headers <<'EOF'
/*
  X-Content-Type-Options: nosniff
  Referrer-Policy: strict-origin-when-cross-origin
/style.css
  Cache-Control: public, max-age=3600
EOF

echo "→ dist/"
( cd dist && ls -l | awk 'NR>1{printf "  %8d  %s\n", $5, $9}' )

case $mode in
  build) echo "Dry run. ./deploy.sh --serve to preview, --yes to deploy to https://$domain"; exit 0 ;;
  serve) echo "→ http://localhost:4321 (Ctrl+C to stop)"; exec python3 -m http.server 4321 --bind 127.0.0.1 --directory dist ;;
esac

if [[ -z ${CLOUDFLARE_API_TOKEN:-} ]]; then
  env_file=${CF_ENV_FILE:-$HOME/Developer/ai-assistant/.local/cloudflare/.env}
  [[ -f $env_file ]] || { echo "Set CLOUDFLARE_API_TOKEN or CF_ENV_FILE" >&2; exit 1; }
  set -a; source "$env_file"; set +a
fi
auth="Authorization: Bearer $CLOUDFLARE_API_TOKEN"
cf() { curl -s -H "$auth" -H "Content-Type: application/json" "$@"; }

# Account and zone come from the zone itself, so no IDs live in the repo
zone_json=$(cf "https://api.cloudflare.com/client/v4/zones?name=$zone_name")
zone_id=$(printf '%s' "$zone_json" | sed -n 's/.*"result":\[{"id":"\([0-9a-f]*\)".*/\1/p')
export CLOUDFLARE_ACCOUNT_ID=${CLOUDFLARE_ACCOUNT_ID:-$(printf '%s' "$zone_json" | sed -n 's/.*"account":{"id":"\([0-9a-f]*\)".*/\1/p')}
[[ -n $zone_id && -n $CLOUDFLARE_ACCOUNT_ID ]] || { echo "Could not read zone $zone_name with this token" >&2; exit 1; }
pages="https://api.cloudflare.com/client/v4/accounts/$CLOUDFLARE_ACCOUNT_ID/pages/projects"

# Create the Pages project through the API: newer wrangler turns `pages project create` into a Workers setup
if ! cf "$pages/$project" | grep -q '"success": *true'; then
  echo "→ creating Pages project $project"
  cf -X POST --data "{\"name\":\"$project\",\"production_branch\":\"main\"}" "$pages" | grep -q '"success": *true' \
    || { echo "Could not create Pages project $project" >&2; exit 1; }
fi
npx wrangler pages deploy dist --project-name "$project" --branch main --commit-dirty=true

# Custom domain on the Pages project, once
if ! cf "$pages/$project/domains" | grep -q "\"name\": *\"$domain\""; then
  echo "→ attaching $domain"
  cf -X POST --data "{\"name\":\"$domain\"}" "$pages/$project/domains" | grep -q '"success": *true' \
    && echo "  ✓ attached" || echo "  ! could not attach, add it in Pages > $project > Custom domains" >&2
fi

# DNS: proxied CNAME -> <project>.pages.dev, once
dns="https://api.cloudflare.com/client/v4/zones/$zone_id/dns_records"
target=$(cf "$pages/$project" | sed -n 's/.*"subdomain": *"\([^"]*\)".*/\1/p' | head -1)
if [[ -n $target ]] && ! cf "$dns?name=$domain" | grep -q "\"name\": *\"$domain\""; then
  echo "→ DNS CNAME $domain → $target"
  cf -X POST --data "{\"type\":\"CNAME\",\"name\":\"${domain%%.*}\",\"content\":\"$target\",\"proxied\":true}" "$dns" \
    | grep -q '"success": *true' && echo "  ✓ added" || echo "  ! could not add the DNS record" >&2
fi
echo "Done. https://$domain (a new domain can take a few minutes for SSL)"
