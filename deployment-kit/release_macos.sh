#!/usr/bin/env bash
set -euo pipefail

# Mac App Store build: flutter release build → Xcode archive → export.
# Signing is automatic: Xcode fetches (or creates) the Mac distribution
# certificates and the Mac App Store profile with the App Store Connect API key.
#
#   ./deployment-kit/release_macos.sh               archive + upload to App Store Connect
#   ./deployment-kit/release_macos.sh --export-only archive + signed .pkg on disk, no upload
#   -n / --build-number N   build number (default: yyMMddHHmm, always increasing)
#
# The marketing version comes from pubspec.yaml (no bump here).

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CLIENT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
CONFIG_JSON="$SCRIPT_DIR/app-config.json"
ASC_ENV="$SCRIPT_DIR/asc-metadata/.env"

EXPORT_ONLY=false
BUILD_NUMBER=""

while [[ $# -gt 0 ]]; do
  arg="$1"
  shift
  case "$arg" in
    --export-only) EXPORT_ONLY=true ;;
    -n|--build-number)
      [[ $# -gt 0 ]] || { echo "[error] $arg 뒤에 빌드 번호가 필요합니다" >&2; exit 1; }
      BUILD_NUMBER="$1"
      shift
      ;;
    -h|--help)
      sed -n '4,12p' "$0"
      exit 0
      ;;
    *)
      echo "[error] 알 수 없는 옵션: $arg" >&2
      exit 1
      ;;
  esac
done

log()  { printf "\n\033[1;34m[macos-release]\033[0m %s\n" "$*"; }
fail() { printf "\n\033[1;31m[error]\033[0m %s\n" "$*" >&2; exit 1; }

command -v flutter >/dev/null || fail "Flutter가 PATH에 없음"
command -v xcodebuild >/dev/null || fail "xcodebuild가 없음"
[ -f "$CONFIG_JSON" ] || fail "app-config.json 없음"
[ -f "$ASC_ENV" ] || fail "asc-metadata/.env 없음"

config_value() {
  python3 -c "import json,sys; print(json.load(open(sys.argv[1]))[sys.argv[2]])" "$CONFIG_JSON" "$1"
}

TEAM_ID="$(config_value developerTeamId)"
ASC_KEY_ID="$(config_value ascKeyId)"
ASC_KEY_PATH="$(config_value ascKeyPath)"
ASC_ISSUER_ID="$(grep '^ASC_ISSUER_ID=' "$ASC_ENV" | head -1 | cut -d= -f2- | tr -d '"' | tr -d "'")"
ASC_KEY_PATH="${ASC_KEY_PATH/#\~/$HOME}"

[ -n "$TEAM_ID" ] || fail "developerTeamId 비어 있음"
[ -n "$ASC_KEY_ID" ] || fail "ascKeyId 비어 있음"
[ -n "$ASC_ISSUER_ID" ] || fail "ASC_ISSUER_ID 비어 있음"
[ -f "$ASC_KEY_PATH" ] || fail "ASC 키 파일 없음 (app-config.json ascKeyPath)"

AUTH_ARGS=(
  -allowProvisioningUpdates
  -authenticationKeyPath "$ASC_KEY_PATH"
  -authenticationKeyID "$ASC_KEY_ID"
  -authenticationKeyIssuerID "$ASC_ISSUER_ID"
)

cd "$CLIENT_DIR"

PUBSPEC_VERSION="$(grep '^version:' pubspec.yaml | awk '{print $2}')"
VERSION_NAME="${PUBSPEC_VERSION%%+*}"
[[ "$VERSION_NAME" =~ ^[0-9]+(\.[0-9]+){1,2}$ ]] || fail "pubspec 버전 형식이 잘못됨: $VERSION_NAME"

if [[ -z "$BUILD_NUMBER" ]]; then
  BUILD_NUMBER="$(date +%y%m%d%H%M)"
fi
[[ "$BUILD_NUMBER" =~ ^[0-9]+$ ]] || fail "빌드 번호는 숫자여야 함: $BUILD_NUMBER"

OUT_DIR="$CLIENT_DIR/build/macos-release"
ARCHIVE_PATH="$OUT_DIR/EasyCut.xcarchive"
EXPORT_DIR="$OUT_DIR/export"
EXPORT_PLIST="$OUT_DIR/ExportOptions.plist"
rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR"

log "version $VERSION_NAME ($BUILD_NUMBER)"

log "flutter build macos --release"
flutter pub get
flutter build macos --release --build-name="$VERSION_NAME" --build-number="$BUILD_NUMBER"

log "xcodebuild archive"
xcodebuild archive \
  -workspace macos/Runner.xcworkspace \
  -scheme Runner \
  -configuration Release \
  -destination 'generic/platform=macOS' \
  -archivePath "$ARCHIVE_PATH" \
  DEVELOPMENT_TEAM="$TEAM_ID" \
  "${AUTH_ARGS[@]}" \
  -quiet

DESTINATION="upload"
if $EXPORT_ONLY; then
  DESTINATION="export"
fi

cat > "$EXPORT_PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key>
  <string>app-store-connect</string>
  <key>destination</key>
  <string>$DESTINATION</string>
  <key>teamID</key>
  <string>$TEAM_ID</string>
  <key>signingStyle</key>
  <string>automatic</string>
  <key>uploadSymbols</key>
  <true/>
  <key>manageAppVersionAndBuildNumber</key>
  <false/>
</dict>
</plist>
EOF

log "xcodebuild -exportArchive (destination: $DESTINATION)"
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE_PATH" \
  -exportPath "$EXPORT_DIR" \
  -exportOptionsPlist "$EXPORT_PLIST" \
  "${AUTH_ARGS[@]}"

if $EXPORT_ONLY; then
  log "완료: $EXPORT_DIR (업로드 안 함)"
else
  log "완료: App Store Connect 업로드 ($VERSION_NAME / $BUILD_NUMBER) — 처리까지 몇 분 걸려요"
fi
