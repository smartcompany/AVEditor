#!/usr/bin/env bash
# Upload the release AAB to a Play testing track (default: closed testing "alpha", draft).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLAY_DIR="$SCRIPT_DIR/play-metadata"

if [[ -f "$PLAY_DIR/.env" ]]; then
  set -a
  # shellcheck disable=SC1091
  source "$PLAY_DIR/.env"
  set +a
fi

if [[ ! -d "$PLAY_DIR/node_modules/googleapis" ]]; then
  (cd "$PLAY_DIR" && npm install --no-fund --no-audit)
fi

exec node "$PLAY_DIR/upload-bundle.mjs" "$@"
