#!/usr/bin/env bash
set -euo pipefail

IMAGE_NAME="${IMAGE_NAME:-gmr-retarget}"

echo "Building image: ${IMAGE_NAME}"

docker build \
  --network=host \
  -t "${IMAGE_NAME}" \
  -f Dockerfile .
