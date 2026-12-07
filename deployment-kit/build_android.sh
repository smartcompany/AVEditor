#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# deployment-kit/ lives under client/
CLIENT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

# Broken sdkman JAVA_HOME breaks plugin Kotlin→Java compile.
if [[ -z "${JAVA_HOME:-}" || ! -x "${JAVA_HOME}/bin/java" ]]; then
  if [[ -x "/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/java" ]]; then
    export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
  elif [[ -x "/opt/homebrew/opt/openjdk@17/bin/java" ]]; then
    export JAVA_HOME="/opt/homebrew/opt/openjdk@17"
  fi
fi

cd "$CLIENT_DIR"

PUBSPEC_FILE="pubspec.yaml"
KEY_PROPERTIES="android/key.properties"

if [[ ! -f "$KEY_PROPERTIES" ]]; then
  echo "ERROR: $KEY_PROPERTIES not found. Create your Android release keystore config first."
  exit 1
fi

CURRENT_VERSION=$(grep "^version:" "$PUBSPEC_FILE" | sed 's/version: //')
VERSION_NAME=$(echo "$CURRENT_VERSION" | cut -d'+' -f1)
BUILD_NUMBER=$(echo "$CURRENT_VERSION" | cut -d'+' -f2)
if [[ "$CURRENT_VERSION" != *"+"* ]]; then
  BUILD_NUMBER=1
fi

NEW_BUILD_NUMBER=$((BUILD_NUMBER + 1))
NEW_VERSION="$VERSION_NAME+$NEW_BUILD_NUMBER"

echo "Updating version from $CURRENT_VERSION to $NEW_VERSION"
echo "Using JAVA_HOME=${JAVA_HOME:-"(unset)"}"

LOG_DIR="$(mktemp -d)"

# pub get lists every outdated package; show it only when it fails.
if ! flutter pub get >"$LOG_DIR/pub.log" 2>&1; then
  cat "$LOG_DIR/pub.log"
  exit 1
fi

# Known noise: Flutter's built-in Kotlin migration notice (third-party plugins
# still apply KGP, so android.builtInKotlin stays false) and the icon
# tree-shake note. The full log is printed when the build fails.
set +e
flutter build appbundle --release --build-number="$NEW_BUILD_NUMBER" >"$LOG_DIR/build.log" 2>&1
build_status=$?
set -e
if [[ $build_status -ne 0 ]]; then
  cat "$LOG_DIR/build.log"
  exit $build_status
fi
grep -v -E 'Kotlin Gradle Plugin|KGP|Built-in Kotlin|built-in-kotlin|migrate your (app|plugin)|changelogs of these plugins|report the issue to the plugin|filing $|^an issue against a plugin|located at: .*build.gradle|Future versions of Flutter will fail|tree-shaken|^\s*$' "$LOG_DIR/build.log" || true
if grep -q 'KGP' "$LOG_DIR/build.log"; then
  echo "(note) Built-in Kotlin migration notice hidden — plugins still apply KGP. Full log: $LOG_DIR/build.log"
fi

if sed --version >/dev/null 2>&1; then
  sed -i "s/^version: .*/version: $NEW_VERSION/" "$PUBSPEC_FILE"
else
  sed -i '' "s/^version: .*/version: $NEW_VERSION/" "$PUBSPEC_FILE"
fi

echo "Build completed with version $NEW_VERSION"
