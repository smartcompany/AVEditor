#!/usr/bin/env bash
# Mac App Store page: copy, screenshots, previews, build, review contact (no submit).

#   ./upload-mac-store.sh --dry-run
#   ./upload-mac-store.sh [--locale ko] [--only text|screenshots|previews|build]
# Files: AVEditor/docs/store-promo/out/mac/<locale>/1.png …, preview.mp4
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KIT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
read_config() {
  node -e "const c=require(process.argv[1]); console.log(c[process.argv[2]]??'');" "$KIT_DIR/app-config.json" "$1" 2>/dev/null || true
}
load_dotenv() { [[ -f "$1" ]] || return 0; set -a; source "$1"; set +a; }
load_dotenv "/Users/smart/Projects/Tabata/client/tools/asc-metadata/.env"
load_dotenv "$SCRIPT_DIR/.env"
export ASC_KEY_ID="${ASC_KEY_ID:-$(read_config ascKeyId)}"
export ASC_PRIVATE_KEY_PATH="${ASC_PRIVATE_KEY_PATH:-$(read_config ascKeyPath)}"
export ASC_BUNDLE_ID="${ASC_BUNDLE_ID_OVERRIDE:-$(read_config bundleId)}"
export ASC_APP_ID=""
exec node "$SCRIPT_DIR/upload-mac-store.mjs" "$@"
