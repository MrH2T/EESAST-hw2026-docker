#!/usr/bin/env bash
set -euo pipefail

IMAGE_NAME="eesast-hw2026-loglens"

if [[ $# -ne 2 ]]; then
    echo "Usage: $0 <input.log> <report.txt>" >&2
    exit 2
fi

if [[ ! -f "$1" ]]; then
    echo "Input file does not exist: $1" >&2
    exit 2
fi

INPUT_DIR="$(dirname -- "$1")"
INPUT_NAME="$(basename -- "$1")"
INPUT_PATH="$(cd -- "$INPUT_DIR" && pwd -P)/$INPUT_NAME"

if [[ -z "$2" || -d "$2" ]]; then
    echo "Report path must name a file: $2" >&2
    exit 2
fi

REPORT_PARENT="$(dirname -- "$2")"
REPORT_NAME="$(basename -- "$2")"
mkdir -p -- "$REPORT_PARENT"
REPORT_DIR="$(cd -- "$REPORT_PARENT" && pwd -P)"

CONTAINER_INPUT="/input.log"
CONTAINER_REPORT_DIR="/reports"

docker run --rm \
    --mount "type=bind,source=$INPUT_PATH,target=$CONTAINER_INPUT,readonly" \
    --mount "type=bind,source=$REPORT_DIR,target=$CONTAINER_REPORT_DIR" \
    "$IMAGE_NAME" \
    "$CONTAINER_INPUT" \
    "$CONTAINER_REPORT_DIR/$REPORT_NAME"
