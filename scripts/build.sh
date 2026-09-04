#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IMAGE_NAME="eesast-hw2026-loglens"

# build context 必须是仓库根目录 ROOT_DIR，否则 Dockerfile 里的
# COPY src/loglens.cpp 会因源码位于上下文之外而失败。
# 本脚本只负责构建镜像，绝不运行分析任务。
docker build \
  --file "$ROOT_DIR/docker/Dockerfile" \
  --tag "$IMAGE_NAME" \
  "$ROOT_DIR"
