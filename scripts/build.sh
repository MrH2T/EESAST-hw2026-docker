#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IMAGE_NAME="eesast-hw2026-loglens"

docker build \
    --file "$ROOT_DIR/docker/Dockerfile" \
    --tag "$IMAGE_NAME" \
    "$ROOT_DIR"
