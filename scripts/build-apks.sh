#!/usr/bin/env bash
# Builds the Customer and Partner release APKs the right way, every time:
# live server address + Google Maps key + Java 21 (Gradle rejects Java 25).
# Usage: scripts/build-apks.sh            -> both apps
#        scripts/build-apks.sh customer   -> one app
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
API_BASE_URL="${API_BASE_URL:-https://rasoi-care-01.onrender.com}"
FLUTTER="${FLUTTER:-$(command -v flutter || echo "$HOME/flutter-sdk-dl/flutter/bin/flutter")}"
export JAVA_HOME="${JAVA_HOME_21:-$(/usr/libexec/java_home -v 21)}"

echo "Checking $API_BASE_URL ..."
curl -fsS -m 90 "$API_BASE_URL/api/health" >/dev/null || { echo "Server $API_BASE_URL is not answering — not building." >&2; exit 1; }

build() {
  local dir="$1" name="$2"
  local key
  key="$(grep -E '^MAPS_API_KEY=' "$ROOT/$dir/android/local.properties" | cut -d= -f2- || true)"
  [ -n "$key" ] || { echo "MAPS_API_KEY missing in $dir/android/local.properties" >&2; exit 1; }
  local version
  version="$(grep -E '^version:' "$ROOT/$dir/pubspec.yaml" | awk '{print $2}' | cut -d+ -f1)"
  (cd "$ROOT/$dir" && "$FLUTTER" build apk --release \
      --dart-define=API_BASE_URL="$API_BASE_URL" \
      --dart-define=MAPS_API_KEY="$key")
  cp "$ROOT/$dir/build/app/outputs/flutter-apk/app-release.apk" "$ROOT/RasoiCare-$name-v$version.apk"
  echo "Built RasoiCare-$name-v$version.apk -> $API_BASE_URL"
}

case "${1:-all}" in
  customer) build careplus_flutter Customer ;;
  partner)  build careplus_partner Partner ;;
  all)      build careplus_flutter Customer; build careplus_partner Partner ;;
  *) echo "usage: $0 [customer|partner|all]" >&2; exit 2 ;;
esac
