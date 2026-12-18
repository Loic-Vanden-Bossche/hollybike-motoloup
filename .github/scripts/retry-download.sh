#!/usr/bin/env bash
# Only wrap idempotent build steps. Never retry a publication or deployment.
set -euo pipefail
log="$(mktemp)"
trap 'rm -f "$log"' EXIT
# Gradle can report a failed plugin marker download without the HTTP status.
download_error='status code (429|502|503|504)|Too Many Requests|Connection reset|Read timed out|Temporary failure in name resolution|could not resolve plugin artifact .*\.gradle\.plugin:'
for attempt in 1 2 3; do
  # Try the Central mirror once, then return to the canonical repositories.
  export HOLLYBIKE_MIRROR_PLUGINS=false
  if [[ "$attempt" == 2 ]]; then
    export HOLLYBIKE_MIRROR_PLUGINS=true
  fi
  if "$@" 2>&1 | tee "$log"; then
    exit 0
  else
    status=$?
  fi
  if [[ "$attempt" == 3 ]] || ! grep -Eiq "$download_error" "$log"; then
    exit "$status"
  fi
  delay=$((attempt * 30))
  echo "::warning::Transient dependency download error. Retrying in ${delay}s."
  sleep "$delay"
done
