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

ABS_INPUT="$(realpath "$1")"

REPORT_DIR="$(dirname "$2")"
REPORT_NAME="$(basename "$2")"
mkdir -p "$REPORT_DIR"
ABS_REPORT_DIR="$(realpath "$REPORT_DIR")"

docker run --rm -v "$ABS_INPUT":/input.log:ro -v "$ABS_REPORT_DIR":/output_dir "$IMAGE_NAME" /input.log "/output_dir/$REPORT_NAME"