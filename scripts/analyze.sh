#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IMAGE_NAME="eesast-hw2026-loglens"

if [[ $# -ne 2 ]]; then
    echo "Usage: $0 <input.log> <report.txt>" >&2
    exit 2
fi

if [[ ! -f "$1" ]]; then
    echo "Input file does not exist: $1" >&2
    exit 2
fi

# TODO 1：把输入路径转换为绝对路径，并保持正确引用。
INPUT_ABS="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
# TODO 2：创建报告的宿主机目录，并得到它的绝对路径与报告文件名。
OUTPUT_DIR="$(dirname "$2")"
mkdir -p "$OUTPUT_DIR"
OUTPUT_DIR_ABS="$(cd "$OUTPUT_DIR" && pwd)"
OUTPUT_FILE="$(basename "$2")"
# TODO 3：运行临时容器；单独只读挂载输入文件，可写挂载报告目录。
docker run --rm \
    -v "$INPUT_ABS:/app/data/input.log:ro" \
    -v "$OUTPUT_DIR_ABS:/app/data/reports" \
    "$IMAGE_NAME" \
    "/app/data/input.log" \
    "/app/data/reports/$OUTPUT_FILE"
# 注意：本脚本不得构建镜像，且必须支持路径中的空格。


