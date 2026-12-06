#!/usr/bin/env bash
set -euo pipefail

BUMP=false
# Marketing version override (-v 1.0.1). Empty keeps pubspec's version name.
VERSION_OVERRIDE=""
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# deployment-kit/ lives under client/
CLIENT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
PROJECT_DIR="$CLIENT_DIR"

while [[ $# -gt 0 ]]; do
  arg="$1"
  shift
  case "$arg" in
    -b|--bump) BUMP=true ;;
    -v|--version)
      [[ $# -gt 0 ]] || { echo "[error] $arg 뒤에 버전이 필요합니다 (예: -v 1.0.1)" >&2; exit 1; }
      VERSION_OVERRIDE="$1"
      shift
      ;;
    --version=*) VERSION_OVERRIDE="${arg#*=}" ;;
    -h|--help)
      cat <<EOF
Usage: $(basename "$0") [options] [project_dir]

Options:
  (없음)               pubspec에 설정된 버전 그대로 빌드
  -b, --bump           앱 버전 +1 (예: 1.0.1 → 1.0.2), pubspec에 반영
  -v, --version X.Y.Z  앱 버전 지정 (예: -v 1.1.0), pubspec에 반영
  -h, --help           도움말
EOF
      exit 0
      ;;
    *)
      # Absolute or relative override for the Flutter client root.
      if [[ "$arg" = /* ]]; then
        PROJECT_DIR="$arg"
      else
        PROJECT_DIR="$(cd "$arg" && pwd)"
      fi
      ;;
  esac
done

log()  { printf "\n\033[1;34m[ios-release]\033[0m %s\n" "$*"; }
fail() { printf "\n\033[1;31m[error]\033[0m %s\n" "$*" >&2; exit 1; }

# GUI / empty PATH shells often miss Flutter — pull common install locations.
if ! command -v flutter >/dev/null 2>&1; then
  for candidate in \
    "$HOME/flutter/bin" \
    "$HOME/development/flutter/bin" \
    /opt/homebrew/bin \
    /usr/local/bin
  do
    if [[ -x "$candidate/flutter" ]]; then
      export PATH="$candidate:$PATH"
      break
    fi
  done
fi
command -v flutter >/dev/null || fail "Flutter가 PATH에 없음 (which flutter)"
command -v fastlane >/dev/null 2>&1 || true

cd "$PROJECT_DIR" || fail "프로젝트 경로 진입 실패: $PROJECT_DIR"
log "cwd=$(pwd)"
[ -f pubspec.yaml ] || fail "pubspec.yaml 없음 ($PROJECT_DIR)"
[ -d ios ] || fail "ios 폴더 없음 ($PROJECT_DIR)"

CURRENT_VERSION=$(grep '^version:' pubspec.yaml | awk '{print $2}')
[ -n "$CURRENT_VERSION" ] || fail "pubspec.yaml에서 version을 찾지 못함"

VERSION_NAME="${CURRENT_VERSION%%+*}"
BUILD_NUMBER="${CURRENT_VERSION#*+}"
if [[ "$CURRENT_VERSION" != *"+"* ]]; then
  BUILD_NUMBER="1"
fi

VERSION_PATTERN='^[0-9]+(\.[0-9]+){1,2}$'

# 1.0.1 → 1.0.2, 1.0 → 1.0.1
bump_version() {
  local v="$1"
  local IFS=.
  local -a parts
  read -r -a parts <<< "$v"
  if (( ${#parts[@]} == 2 )); then
    printf '%s.%s.1' "${parts[0]}" "${parts[1]}"
  else
    printf '%s.%s.%s' "${parts[0]}" "${parts[1]}" "$((parts[2] + 1))"
  fi
}

if [[ -n "$VERSION_OVERRIDE" ]] && $BUMP; then
  fail "-v 와 -b 는 함께 쓸 수 없음 (-v: 버전 지정, -b: 버전 +1)"
fi

if [[ -n "$VERSION_OVERRIDE" ]]; then
  [[ "$VERSION_OVERRIDE" =~ $VERSION_PATTERN ]] || fail "버전 형식이 잘못됨: $VERSION_OVERRIDE (예: 1.0.1)"
  log "앱 버전 지정: $VERSION_NAME → $VERSION_OVERRIDE"
  VERSION_NAME="$VERSION_OVERRIDE"
elif $BUMP; then
  [[ "$VERSION_NAME" =~ $VERSION_PATTERN ]] || fail "pubspec 버전 형식이 잘못됨: $VERSION_NAME"
  BUMPED="$(bump_version "$VERSION_NAME")"
  log "앱 버전 +1: $VERSION_NAME → $BUMPED"
  VERSION_NAME="$BUMPED"
else
  log "pubspec 버전 그대로 빌드: $VERSION_NAME"
fi

# iOS build numbers are bumped by fastlane in the Xcode project.
NEW_BUILD_NUMBER="$BUILD_NUMBER"

# Keep pubspec in step with the version being built (FLUTTER_BUILD_NAME).
WRITE_VERSION="${VERSION_NAME}+${NEW_BUILD_NUMBER}"
if [[ "$WRITE_VERSION" != "$CURRENT_VERSION" ]]; then
  if sed --version >/dev/null 2>&1; then
    sed -i "s/^version: .*/version: ${WRITE_VERSION}/" pubspec.yaml
  else
    sed -i '' "s/^version: .*/version: ${WRITE_VERSION}/" pubspec.yaml
  fi
  log "pubspec version: $CURRENT_VERSION → $WRITE_VERSION"
fi

log "flutter pub get"
flutter pub get

if [[ -d ios/fastlane && -f ios/fastlane/Fastfile ]]; then
  command -v fastlane >/dev/null || fail "fastlane이 필요합니다"
  log "flutter build ios --config-only --release"
  flutter build ios --config-only --release --build-name="$VERSION_NAME" --build-number="$NEW_BUILD_NUMBER"
  log "fastlane release"
  (cd ios && fastlane release)
else
  log "fastlane 설정이 없어 flutter build ipa 사용"
  flutter build ipa --release --build-name="$VERSION_NAME" --build-number="$NEW_BUILD_NUMBER"
fi

log "완료"
