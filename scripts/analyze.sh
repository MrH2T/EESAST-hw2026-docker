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

INPUT_PATH="$(realpath "$1")"
REPORT_PATH="$2"
REPORT_DIR="$(dirname "$REPORT_PATH")"
REPORT_NAME="$(basename "$REPORT_PATH")"

mkdir -p "$REPORT_DIR"
REPORT_DIR="$(realpath "$REPORT_DIR")"

docker run --rm \
    -v "$INPUT_PATH:/data/input.log:ro" \
    -v "$REPORT_DIR:/data/reports" \
    "$IMAGE_NAME" \
    /data/input.log "/data/reports/$REPORT_NAME"
