#!/usr/bin/env bash
# For a test build only: makes the heavy bundled brush/texture pictures tiny placeholders and
# drops the pre-drawn preview archive, so the test IPA can be sent over a chat. The stock brushes
# themselves draw with their own stand-ins; the multi-megabyte files are the texture picker's
# pictures (not reachable in this shell) and the previews (drawn again on demand, only slower).
# Never run this on the working tree you keep: it rewrites assets/stock-sources in place.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

PNG_B64='iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAIAAAD8GO2jAAAAKElEQVR42u3NQQEAAAQEMCS/6Erw2wqsk9SnqWcCgUAgEAgEAoHgygK+PQHAs0oJIwAAAABJRU5ErkJggg=='
JPG_B64='/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAYEBQYFBAYGBQYHBwYIChAKCgkJChQODwwQFxQYGBcUFhYaHSUfGhsjHBYWICwgIyYnKSopGR8tMC0oMCUoKSj/2wBDAQcHBwoIChMKChMoGhYaKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCj/wAARCAAgACADASIAAhEBAxEB/8QAFAABAAAAAAAAAAAAAAAAAAAAAP/EABQQAQAAAAAAAAAAAAAAAAAAAAD/xAAUAQEAAAAAAAAAAAAAAAAAAAAA/8QAFBEBAAAAAAAAAAAAAAAAAAAAAP/aAAwDAQACEQMRAD8AAAAAAAAA/9k='

decode() {
  if base64 -D </dev/null >/dev/null 2>&1; then
    base64 -D
  else
    base64 -d
  fi
}

rm -f "$ROOT/assets/brushes/quick-look.zip"

replaced=0
kept=0
for f in "$ROOT"/assets/stock-sources/* "$ROOT"/assets/stock/*; do
  [ -f "$f" ] || continue
  ext="${f##*.}"
  case "$ext" in
    png|PNG) data="$PNG_B64" ;;
    jpg|JPG|jpeg|JPEG) data="$JPG_B64" ;;
    *) continue ;;
  esac
  size=$(wc -c <"$f" | tr -d ' ')
  if [ "$size" -gt 30000 ]; then
    printf '%s' "$data" | decode >"$f"
    replaced=$((replaced + 1))
  else
    kept=$((kept + 1))
  fi
done

echo "==> slimmed brush assets: replaced $replaced large pictures, kept $kept small ones"
du -sh "$ROOT/assets" "$ROOT/assets/brushes" "$ROOT/assets/stock-sources"
