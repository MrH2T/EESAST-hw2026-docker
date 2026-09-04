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

INPUT_PATH="$1"
REPORT_PATH="$2"

# 输入路径转绝对路径（保留空格），容器内固定读到 /data/input.log
INPUT_ABS="$(cd "$(dirname "$INPUT_PATH")" && pwd)/$(basename "$INPUT_PATH")"

# 报告目录：先创建再求绝对路径（目录不存在时 cd 会失败，所以必须先 mkdir）；
# 只挂载报告所在目录，报告文件名作为程序参数传入容器
REPORT_PARENT="$(dirname "$REPORT_PATH")"
mkdir -p "$REPORT_PARENT"
REPORT_DIR_ABS="$(cd "$REPORT_PARENT" && pwd)"
REPORT_BASENAME="$(basename "$REPORT_PATH")"

# 本脚本只负责运行容器并传递数据，不在此构建镜像（镜像由 scripts/build.sh 提供）；
# 镜像必须复用同一份，绝不重新构建。
# 输入文件以只读(readonly, :ro)方式单独 bind mount，容器无法修改宿主机输入；
# 报告目录以可写方式 bind mount；--rm 保证容器退出后立即删除。
docker run --rm \
  -v "$INPUT_ABS:/data/input.log:ro" \
  -v "$REPORT_DIR_ABS:/data/report" \
  "$IMAGE_NAME" \
  /data/input.log "/data/report/$REPORT_BASENAME"
