#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo
echo "[release-android-all] Android build"
"$SCRIPT_DIR/build_android.sh"

echo
echo "[release-android-all] Android bundle → ${ANDROID_TRACK:-alpha} (${ANDROID_RELEASE_STATUS:-draft})"
bundle_args=(--track "${ANDROID_TRACK:-alpha}" --status "${ANDROID_RELEASE_STATUS:-draft}")
for arg in "$@"; do
  [[ "$arg" == "--dry-run" ]] && bundle_args+=(--dry-run)
done
"$SCRIPT_DIR/upload_android_bundle.sh" "${bundle_args[@]}"

echo
echo "[release-android-all] Android metadata"
set +e
"$SCRIPT_DIR/upload_android_metadata.sh" "$@"
android_meta_status=$?
set -e

if [[ $android_meta_status -eq 2 ]]; then
  echo "[release-android-all] Android metadata skipped — Play Console app not found yet."
  echo "Check the package name in play-metadata/.env and the service account access."
  exit 0
fi

exit $android_meta_status
