#!/usr/bin/env bash
set -euo pipefail
[[ $# -eq 1 ]] || { echo "Usage: $0 LOG_FILE" >&2; exit 2; }
log_file=$1
trap 'exit 0' TERM INT
while true; do
    date '+%Y-%m-%d %H:%M:%S %z' >> "$log_file"
    sleep 5
done
