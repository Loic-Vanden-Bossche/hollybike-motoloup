#!/usr/bin/env bash
# Only wrap idempotent build steps. Never retry a publication or deployment.
set -euo pipefail
log="$(mktemp)"
trap 'rm -f "$log"' EXIT
for attempt in 1 2 3; do
  if "$@" 2>&1 | tee "$log"; then
    exit 0
  else
    status=$?
  fi
  if [[ "$attempt" == 3 ]] || ! grep -Eiq 'status code (429|502|503|504)|Too Many Requests|Connection reset|Read timed out|Temporary failure in name resolution' "$log"; then
    exit "$status"
  fi
  delay=$((attempt * 30))
  echo "::warning::Transient dependency download error. Retrying in ${delay}s."
  sleep "$delay"
done
