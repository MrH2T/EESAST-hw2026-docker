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

input_abs="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"

report_dir="$(dirname "$2")"
mkdir -p "$report_dir"
report_dir_abs="$(cd "$report_dir" && pwd)"
report_name="$(basename "$2")"

docker run --rm \
    --mount "type=bind,source=$input_abs,target=/input/input.log,readonly" \
    --mount "type=bind,source=$report_dir_abs,target=/output" \
    "$IMAGE_NAME" \
    /input/input.log "/output/$report_name"
