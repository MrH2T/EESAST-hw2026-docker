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

INPUT_DIR="$(cd "$(dirname "$1")" && pwd)"
INPUT_NAME="$(basename "$1")"
INPUT_PATH="$INPUT_DIR/$INPUT_NAME"

REPORT_DIR="$(dirname "$2")"
REPORT_NAME="$(basename "$2")"
mkdir -p "$REPORT_DIR"
REPORT_DIR="$(cd "$REPORT_DIR" && pwd)"

docker run --rm \
    --mount "type=bind,source=$INPUT_PATH,target=/data/input.log,readonly" \
    --mount "type=bind,source=$REPORT_DIR,target=/reports" \
    "$IMAGE_NAME" \
    /data/input.log \
    "/reports/$REPORT_NAME"