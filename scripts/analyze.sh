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
# TODO 2：创建报告的宿主机目录，并得到它的绝对路径与报告文件名。
# TODO 3：运行临时容器；单独只读挂载输入文件，可写挂载报告目录。
# 注意：本脚本不得构建镜像，且必须支持路径中的空格。

echo "TODO: complete scripts/analyze.sh" >&2
exit 1
