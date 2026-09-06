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

input="$1"
report="$2"

input_dir="$(cd "$(dirname "$input")" && pwd)"
input_name="$(basename "$input")"
input_abs="$input_dir/$input_name"

report_dir="$(dirname "$report")"
mkdir -p "$report_dir"
report_dir_abs="$(cd "$report_dir" && pwd)"
report_name="$(basename "$report")"

# Input bind mount is readonly; output directory bind mount is writable.
docker run --rm \
    -v "$input_abs:/data/input.log:ro" \
    -v "$report_dir_abs:/data/reports" \
    "$IMAGE_NAME" \
    /data/input.log "/data/reports/$report_name"
