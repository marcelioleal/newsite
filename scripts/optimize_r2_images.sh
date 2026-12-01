#!/usr/bin/env bash
# Phase 2.5 — Download, optimize, and re-upload R2 images that exceed a size budget.
#
# Flow per image:
#   1. Download from R2 to a local temp dir
#   2. Compress: JPG → quality 82, PNG → palette 256, both → strip EXIF, max 2000px wide
#   3. Compare bytes: only re-upload when the compressed version is smaller
#   4. Preserve the original filename (R2 key) so no markdown reference needs updating
#
# Idempotent: re-runs on already-optimized images produce no delta and no upload.
#
# Env vars required (loaded from ./.env.r2 or the shell):
#   R2_ACCESS_KEY_ID, R2_SECRET_ACCESS_KEY, R2_ENDPOINT, R2_PUBLIC_URL
#
# Prereqs:
#   - rclone (brew install rclone) — already present from the CDN migration
#   - imagemagick (brew install imagemagick) — already present

set -euo pipefail

if [ -f .env.r2 ]; then
  set -a; source .env.r2; set +a
fi

: "${R2_ACCESS_KEY_ID:?set R2_ACCESS_KEY_ID in env or .env.r2}"
: "${R2_SECRET_ACCESS_KEY:?set R2_SECRET_ACCESS_KEY in env or .env.r2}"
: "${R2_ENDPOINT:?set R2_ENDPOINT in env or .env.r2}"
: "${R2_PUBLIC_URL:?set R2_PUBLIC_URL in env or .env.r2}"

BUCKET="marcelioleal-images"
REMOTE="r2:${BUCKET}"
MIN_SIZE_KB="${MIN_SIZE_KB:-200}"  # Only touch images over this (default 200KB)
MAX_WIDTH="${MAX_WIDTH:-2000}"
JPG_QUALITY="${JPG_QUALITY:-82}"
WORK_DIR=$(mktemp -d /tmp/r2-optimize.XXXXXX)
LOG="${WORK_DIR}/report.txt"

export RCLONE_CONFIG_R2_TYPE="s3"
export RCLONE_CONFIG_R2_PROVIDER="Cloudflare"
export RCLONE_CONFIG_R2_ACCESS_KEY_ID="${R2_ACCESS_KEY_ID}"
export RCLONE_CONFIG_R2_SECRET_ACCESS_KEY="${R2_SECRET_ACCESS_KEY}"
export RCLONE_CONFIG_R2_ENDPOINT="${R2_ENDPOINT}"

cmd="${1:-plan}"

echo "work dir: $WORK_DIR"
echo "min size: ${MIN_SIZE_KB}KB"
echo "max width: ${MAX_WIDTH}px"
echo "jpg quality: ${JPG_QUALITY}"
echo "mode: $cmd"
echo ""

case "$cmd" in
  plan|--plan)
    echo "=== Listing R2 objects over ${MIN_SIZE_KB}KB ==="
    min_bytes=$((MIN_SIZE_KB * 1024))
    rclone lsjson -R --files-only "$REMOTE" --s3-no-check-bucket \
      | python3 -c "
import json, sys
items = json.load(sys.stdin)
big = [i for i in items if i['Size'] > $min_bytes and i['Name'].lower().endswith(('.jpg', '.jpeg', '.png'))]
big.sort(key=lambda x: -x['Size'])
total = sum(i['Size'] for i in big)
print(f'Files over ${MIN_SIZE_KB}KB: {len(big)}  ({total / 1024 / 1024:.1f}MB total)')
print()
print('Top 20 heaviest:')
for item in big[:20]:
    print(f\"  {item['Size'] / 1024 / 1024:6.2f}MB  {item['Path']}\")
"
    ;;

  run|--run)
    echo "=== Running optimization pass ==="
    mkdir -p "${WORK_DIR}/orig" "${WORK_DIR}/opt"
    : > "$LOG"
    min_bytes=$((MIN_SIZE_KB * 1024))

    # Fetch list of candidates
    candidates_file="${WORK_DIR}/candidates.txt"
    rclone lsjson -R --files-only "$REMOTE" --s3-no-check-bucket \
      | python3 -c "
import json, sys, os
items = json.load(sys.stdin)
big = [i for i in items if i['Size'] > $min_bytes and i['Path'].lower().endswith(('.jpg', '.jpeg', '.png'))]
for item in sorted(big, key=lambda x: -x['Size']):
    print(item['Path'])
" > "$candidates_file"

    total=$(wc -l < "$candidates_file" | tr -d ' ')
    echo "Candidates to process: $total"
    echo "" >> "$LOG"

    saved_total=0
    i=0
    while read -r key; do
      i=$((i + 1))
      orig_path="${WORK_DIR}/orig/${key}"
      opt_path="${WORK_DIR}/opt/${key}"
      mkdir -p "$(dirname "$orig_path")" "$(dirname "$opt_path")"

      echo "[${i}/${total}] ${key}"
      if ! rclone copyto "${REMOTE}/${key}" "$orig_path" --s3-no-check-bucket --quiet 2>&1; then
        echo "  download FAIL" | tee -a "$LOG"
        continue
      fi

      orig_bytes=$(stat -f%z "$orig_path")

      key_lc=$(printf '%s' "$key" | tr '[:upper:]' '[:lower:]')
      case "$key_lc" in
        *.jpg|*.jpeg)
          magick "$orig_path" -strip -interlace Plane -quality "$JPG_QUALITY" \
            -resize "${MAX_WIDTH}x${MAX_WIDTH}>" "$opt_path" 2>/dev/null || true
          ;;
        *.png)
          magick "$orig_path" -strip -resize "${MAX_WIDTH}x${MAX_WIDTH}>" \
            -colors 256 PNG8:"$opt_path" 2>/dev/null || true
          ;;
      esac

      if [ ! -f "$opt_path" ]; then
        echo "  compress FAIL" | tee -a "$LOG"
        continue
      fi

      opt_bytes=$(stat -f%z "$opt_path")

      if [ "$opt_bytes" -lt "$orig_bytes" ]; then
        saved=$((orig_bytes - opt_bytes))
        pct=$(( saved * 100 / orig_bytes ))
        echo "  ${orig_bytes} → ${opt_bytes} bytes (-${pct}%)" | tee -a "$LOG"

        if rclone copyto "$opt_path" "${REMOTE}/${key}" --s3-no-check-bucket --quiet 2>&1; then
          echo "  uploaded" | tee -a "$LOG"
          saved_total=$((saved_total + saved))
        else
          echo "  upload FAIL" | tee -a "$LOG"
        fi
      else
        echo "  no gain (orig=$orig_bytes opt=$opt_bytes) — skipping" | tee -a "$LOG"
      fi
    done < "$candidates_file"

    echo "" | tee -a "$LOG"
    echo "Total bytes saved: ${saved_total} (~$((saved_total / 1024 / 1024))MB)" | tee -a "$LOG"
    echo "Report: $LOG"
    ;;

  *)
    cat <<EOF
Usage: $0 plan     # list candidates, no changes
       $0 run      # download, compress, re-upload (destructive on R2)

Env overrides:
  MIN_SIZE_KB    threshold (default 200)
  MAX_WIDTH      max image width in px (default 2000)
  JPG_QUALITY    JPG quality 0-100 (default 82)
EOF
    ;;
esac
