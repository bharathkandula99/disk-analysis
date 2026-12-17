#!/bin/bash
# Biggest items inside one folder, including hidden ones, in Finder's units. Read-only.
# Usage: bash drill.sh <folder> [how many, default 15]
source "$(dirname "$0")/lib.sh"
[ -d "${1:-}" ] || { echo "Not a folder: ${1:-}"; exit 1; }
section "INSIDE $(tilde "$1")"
top_children "$1" "${2:-15}" hidden
echo "Total: $(human "$TOP_TOTAL_KB")"
