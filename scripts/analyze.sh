#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IMAGE_NAME="eesast-hw2026-loglens"

# Git Bash otherwise rewrites container paths such as /data/input.log.
export MSYS_NO_PATHCONV=1

if [[ $# -ne 2 ]]; then
    echo "Usage: $0 <input.log> <report.txt>" >&2
    exit 2
fi

if [[ ! -f "$1" ]]; then
    echo "Input file does not exist: $1" >&2
    exit 2
fi

input_dir="$(cd "$(dirname "$1")" && pwd -P)"
input_path="$input_dir/$(basename "$1")"

report_dir="$(dirname "$2")"
report_name="$(basename "$2")"
mkdir -p "$report_dir"
report_dir="$(cd "$report_dir" && pwd -P)"
report_path="$report_dir/$report_name"

if [[ "$input_path" == "$report_path" ]]; then
    echo "Report path must differ from input path: $2" >&2
    exit 2
fi

docker run --rm \
    --mount "type=bind,source=$input_path,target=/data/input.log,readonly" \
    --mount "type=bind,source=$report_dir,target=/data/reports" \
    "$IMAGE_NAME" \
    /data/input.log "/data/reports/$report_name"
