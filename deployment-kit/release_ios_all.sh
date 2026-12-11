#!/usr/bin/env bash
set -euo pipefail

# iOS metadata + build. Extra options pass through to release_all.sh:
#   -b / --bump   app version +1 before the build (1.0.3 → 1.0.4)
#   --dry-run     metadata preview only (the build still runs)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

exec "$SCRIPT_DIR/release_all.sh" --ios-meta --ios-build "$@"
