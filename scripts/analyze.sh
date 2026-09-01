#!/usr/bin/env bash
# 用法: bash scripts/analyze.sh <宿主机输入路径> <宿主机报告路径>
# 只运行容器传递数据，绝不构建镜像
set -euo pipefail

IMAGE_NAME="eesast-hw2026-loglens"

if [[ $# -ne 2 ]]; then
    echo "Usage: bash scripts/analyze.sh <input.log> <report.txt>" >&2
    exit 1
fi

INPUT_PATH="$1"
REPORT_PATH="$2"

if [[ ! -f "$INPUT_PATH" ]]; then
    echo "Input file not found: $INPUT_PATH" >&2
    exit 1
fi

# 规范为绝对路径（容器内挂载点需要）
INPUT_ABS="$(cd "$(dirname "$INPUT_PATH")" && pwd)/$(basename "$INPUT_PATH")"

mkdir -p "$(dirname "$REPORT_PATH")"
REPORT_DIR_ABS="$(cd "$(dirname "$REPORT_PATH")" && pwd)"
REPORT_BASENAME="$(basename "$REPORT_PATH")"

# 输入文件以只读 bind mount 提供给容器；报告目录以可写 bind mount 写回宿主机。
# 使用 --mount 语法：readonly 标志显式声明只读，路径全程加引号以支持空格。
docker run --rm \
    --mount "type=bind,src=$INPUT_ABS,dst=/data/input/input.log,readonly" \
    --mount "type=bind,src=$REPORT_DIR_ABS,dst=/data/output" \
    "$IMAGE_NAME" \
    /data/input/input.log "/data/output/$REPORT_BASENAME"
