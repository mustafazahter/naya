#!/usr/bin/env bash
# Telefona kurulacak release APK'yı derler. Önce gömülü 3D viewer'ı paketler:
# apps/naya/assets/viewer git'e girmiyor, boşsa APK viewer'sız derlenir ve
# model ekranı açılmaz.
# Kullanım: tools/build_apk.sh                       (canlı sunucu)
#           NAYA_API_URL=http://localhost:8080 tools/build_apk.sh
set -euo pipefail

cd "$(dirname "$0")/.."

api_url="${NAYA_API_URL:-https://naya-3a2520b2.edge-5.komuta.app}"

(cd packages/viewer_web && { [ -d node_modules ] || npm install; } && npm run bundle)

if [ ! -s apps/naya/assets/viewer/index.html ]; then
  echo "Viewer paketlenemedi: apps/naya/assets/viewer/index.html yok." >&2
  exit 1
fi

cd apps/naya
flutter build apk --release --dart-define=NAYA_API_URL="$api_url"
echo "APK: apps/naya/build/app/outputs/flutter-apk/app-release.apk (API: $api_url)"
