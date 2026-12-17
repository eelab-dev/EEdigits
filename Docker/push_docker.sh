#!/bin/bash
set -euo pipefail
exec python3 -B "$(dirname "${BASH_SOURCE[0]}")/scripts/publish.py" "$@"
