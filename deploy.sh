#!/usr/bin/env bash
# Build cv.stanimeros.com into dist/ and, with --yes, deploy it to Cloudflare Pages.
#   ./deploy.sh          -> build dist/ only (dry run)
#   ./deploy.sh --yes    -> build and deploy to the Pages project "cv" (production)
#   ./deploy.sh --serve  -> build and preview at http://localhost:4321
# Uses your Cloudflare login: run `npx wrangler login` once. The Pages project, domain and DNS already exist.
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

npx wrangler pages deploy dist --project-name "$project" --branch main --commit-dirty=true
echo "Done. https://$domain"
