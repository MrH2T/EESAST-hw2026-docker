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

# Convert input path to absolute path
INPUT_PATH="$(realpath "$1")"
INPUT_FILE="$(basename "$INPUT_PATH")"

# Create report directory and get absolute path
REPORT_PATH="$(realpath -m "$2")"
REPORT_DIR="$(dirname "$REPORT_PATH")"
REPORT_FILE="$(basename "$REPORT_PATH")"
mkdir -p "$REPORT_DIR"

# Run container with readonly mount for input, writable mount for output
docker run --rm \
    -v "$INPUT_PATH:/data/$INPUT_FILE:ro" \
    -v "$REPORT_DIR:/out" \
    "$IMAGE_NAME" \
    "/data/$INPUT_FILE" "/out/$REPORT_FILE"