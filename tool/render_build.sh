#!/usr/bin/env bash
# Render'da web versiyani yig'adi (qarang: render.yaml).
#
# Render'ning statik sayt muhitida Flutter yo'q - shu sabab kerakli
# versiya shu yerda yuklab olinadi. Versiya qat'iy belgilangan: Render
# har doim kompyuterdagi bilan bir xil natija yig'adi.
#
# Kompyuterda sinash (Git Bash / Linux / macOS):
#   bash tool/render_build.sh
# (Flutter allaqachon o'rnatilgan bo'lsa, o'shanisi ishlatiladi.)
set -euo pipefail

FLUTTER_VERSION="3.27.4"

cd "$(dirname "$0")/.."

if command -v flutter >/dev/null 2>&1; then
  echo "==> O'rnatilgan Flutter ishlatiladi: $(command -v flutter)"
else
  FLUTTER_HOME="${FLUTTER_HOME:-$HOME/flutter-sdk}"
  if [ ! -x "$FLUTTER_HOME/bin/flutter" ]; then
    echo "==> Flutter $FLUTTER_VERSION yuklab olinmoqda"
    rm -rf "$FLUTTER_HOME"
    git clone --depth 1 --branch "$FLUTTER_VERSION" \
      https://github.com/flutter/flutter.git "$FLUTTER_HOME"
  fi
  export PATH="$FLUTTER_HOME/bin:$PATH"
  # Render konteynerida repozitoriy boshqa foydalanuvchi nomidan turadi.
  git config --global --add safe.directory "$FLUTTER_HOME" || true
fi

flutter --version
flutter config --no-analytics >/dev/null 2>&1 || true

echo "==> Paketlar"
flutter pub get

echo "==> Web sozlamalari tekshiruvi"
dart run tool/check_web_config.dart

echo "==> Yig'ish"
# --no-web-resources-cdn: chizish dvigateli (CanvasKit) Google CDN'idan
# emas, saytning o'zidan beriladi - tashqi manbaga bog'liqlik kamayadi va
# xavfsizlik siyosati qat'iyroq bo'ladi.
flutter build web --release --no-web-resources-cdn

echo "==> Tayyor: build/web"
