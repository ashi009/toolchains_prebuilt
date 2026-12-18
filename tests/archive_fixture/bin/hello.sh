#!/bin/bash
set -euo pipefail

msg=$(< "$(dirname "$0")/message.txt")
if [[ $# -ge 1 ]]; then
  printf '%s\n' "${msg}" > "$1"
else
  printf '%s\n' "${msg}"
fi
