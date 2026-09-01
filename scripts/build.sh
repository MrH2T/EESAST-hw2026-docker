#!/usr/bin/env bash
# 只负责构建镜像，不运行分析任务
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

IMAGE_NAME="eesast-hw2026-loglens"

docker build -f docker/Dockerfile -t "$IMAGE_NAME" .
