#!/bin/sh
# Probe an isolated container without exposing storage or binding ports.
set -eu
image=${1:?Pass the locally built MinIO image}
docker run --rm --pull=never --network none --memory 768m --cpus 1 \
  --cap-drop ALL --security-opt no-new-privileges \
  --entrypoint sh "$image" -ec '
    test "$(id -u)" = 1000
    minio --version | grep -F "RELEASE.2025-10-15T17-29-55Z"
    mkdir /data/hollybike
    minio server /data >/tmp/server.log 2>&1 &
    pid=$!
    for attempt in $(seq 1 45); do
      kill -0 "$pid"
      if wget -qO /dev/null http://127.0.0.1:9000/minio/health/ready &&
         wget -qO /dev/null http://127.0.0.1:9000/minio/health/live; then
        echo "MinIO is ready"
        exit 0
      fi
      sleep 1
    done
    echo "MinIO did not become ready" >&2
    exit 1
  '
