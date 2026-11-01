#!/usr/bin/env bash
# Build and optionally push the genome assembly tools image.
#
# Examples:
#   bash dockerfiles/build_assembly-tools.sh
#   PUSH=0 bash dockerfiles/build_assembly-tools.sh
#   IMAGE=registry.example.org/genome-assembly-tools TAG=v1.0 \
#       bash dockerfiles/build_assembly-tools.sh

set -euo pipefail

IMAGE=${IMAGE:-genome-assembly-tools}
TAG=${TAG:-latest}
PUSH=${PUSH:-0}

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

echo "[$(date)] Building ${IMAGE}:${TAG}"
docker build \
    -f "$SCRIPT_DIR/Dockerfile.assembly-tools" \
    -t "${IMAGE}:${TAG}" \
    "$REPO_DIR"

echo "[$(date)] Checking the image"
docker run --rm "${IMAGE}:${TAG}" --version

if [ "$PUSH" = "1" ]; then
    echo "[$(date)] Pushing ${IMAGE}:${TAG}"
    docker push "${IMAGE}:${TAG}"
else
    echo "[$(date)] Built without pushing (PUSH=0)."
fi
