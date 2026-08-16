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

INPUT_ABS="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
mkdir -p "$(dirname "$2")"
REPORT_DIR_ABS="$(cd "$(dirname "$2")" && pwd)"
REPORT_FILENAME="$(basename "$2")"

docker run --rm \
    --mount type=bind,source="$INPUT_ABS",target=/input.log,readonly \
    -v "$REPORT_DIR_ABS:/output_dir" \
    "$IMAGE_NAME" \
    "/input.log" "/output_dir/$REPORT_FILENAME"