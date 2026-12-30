#!/usr/bin/env bash
# Fail when a secret declared in project.json cannot resolve:
# process env -> .env* files -> macOS Keychain (keychain:// refs).
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"

names=$(python3 - "$root/project.json" <<'PY'
import json, sys
print("\n".join(s.rsplit("/", 1)[-1] for s in json.load(open(sys.argv[1])).get("secrets", [])))
PY
)
[ -z "$names" ] && { echo "0 secrets declared"; exit 0; }

env_files=(
  "$root/web/.env.local"
  "$root/.env.local"
  "$root/.dev.vars.local"
  "$root/.dev.vars"
  "$root/.env"
)

file_val() {
  local f line
  val=""; src_file=""
  for f in "${env_files[@]}"; do
    [ -f "$f" ] || continue
    line=$(grep -E "^$1=" "$f" 2>/dev/null | tail -1)
    [ -n "$line" ] || continue
    src_file=${f##*/}
    val=${line#*=}
    val=${val#\"}
    val=${val%\"}
    val=${val#\'}
    val=${val%\'}
    return 0
  done
  return 1
}

miss=0
while IFS= read -r var; do
  [ -z "$var" ] && continue
  src=env
  val="${!var:-}"; src_file=""
  if [ -z "$val" ]; then file_val "$var" || true; [ -n "$src_file" ] && src=file; fi
  case "$val" in
    keychain://*)
      ref=${val#keychain://}
      if command -v security >/dev/null \
         && security find-generic-password -s "${ref%%/*}" -a "${ref##*/}" >/dev/null 2>&1; then
        echo "ok    $var  <- keychain"
      else
        echo "MISS  $var  (keychain ref unresolved)"
        miss=1
      fi
      ;;
    "") echo "MISS  $var"; miss=1 ;;
    *)
      if [ "$src" = file ] && [ "${src_file:-}" != .dev.vars ]; then
        echo "WARN  $var  (literal in $src_file; prefer keychain:// ref)"
      else
        echo "ok    $var"
      fi
      ;;
  esac
done <<< "$names"
exit "$miss"
