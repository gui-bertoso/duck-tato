#!/usr/bin/env bash
set -euo pipefail
TASK_BOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
exec python3 "$TASK_BOT_DIR/launch.py" "$@"
