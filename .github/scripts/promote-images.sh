#!/usr/bin/env bash
set -euo pipefail

source_tag=${1:?Missing source tag}
target_tag=${2:?Missing target tag}
images=("ghcr.io/${GITHUB_REPOSITORY,,}-backend" "ghcr.io/${GITHUB_REPOSITORY,,}-frontend")
# Resolve both inputs first and promote the exact manifests we checked.
digests=()
for image in "${images[@]}"; do
  digest=$(docker buildx imagetools inspect "$image:$source_tag" --format '{{.Manifest.Digest}}')
  [[ "$digest" =~ ^sha256:[a-f0-9]{64}$ ]] || exit 1
  digests+=("$digest")
done
for i in "${!images[@]}"; do
  image=${images[$i]}
  docker buildx imagetools create --tag "$image:$target_tag" "$image@${digests[$i]}"
done
