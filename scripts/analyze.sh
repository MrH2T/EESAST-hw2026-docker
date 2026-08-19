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

input_path="$1"
report_path="$2"

# 输入：转绝对路径（bind mount 源必须是绝对路径），保留文件名中的空格
input_abs="$(cd "$(dirname "$input_path")" && pwd)/$(basename "$input_path")"

# 报告：确保目录存在，取目录绝对路径与报告文件名（文件名可含空格）
report_dir="$(dirname "$report_path")"
report_name="$(basename "$report_path")"
mkdir -p "$report_dir"
report_dir_abs="$(cd "$report_dir" && pwd)"

# Git Bash (MSYS) 会把容器内的 /loglens/... 误转成宿主机路径，
# 这里关闭参数的自动转换；若处于 MSYS 环境则把宿主机路径显式转为
# Windows 风格（docker on Windows 需要 C:/... 形式）。Linux/macOS/WSL2
# 下没有 cygpath，路径原样使用，上面的 env 变量也不会产生副作用。
export MSYS2_ARG_CONV_EXCL='*'
host_to_docker() {
    if command -v cygpath >/dev/null 2>&1; then
        cygpath -m "$1"
    else
        printf '%s' "$1"
    fi
}
host_input="$(host_to_docker "$input_abs")"
host_report_dir="$(host_to_docker "$report_dir_abs")"

# 运行临时容器：用 --mount 把单个输入文件以只读 (readonly) 方式挂入、
# 把报告目录以可写方式挂入；不构建镜像，复用已有镜像；容器退出码由 set -e 透传。
docker run --rm \
    --mount "type=bind,source=$host_input,target=/loglens/input.log,readonly" \
    --mount "type=bind,source=$host_report_dir,target=/loglens/out" \
    "$IMAGE_NAME" \
    /loglens/input.log "/loglens/out/$report_name"
