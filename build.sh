#!/usr/bin/env zsh
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="BowieBar"
APP_BUNDLE="$PROJECT_DIR/build/${APP_NAME}.app"

cd "$PROJECT_DIR"

echo "🔨 Compilando ${APP_NAME} (release)..."
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)/${APP_NAME}"

echo "📦 Empacotando ${APP_BUNDLE}..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/${APP_NAME}"
cp "$PROJECT_DIR/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
chmod +x "$APP_BUNDLE/Contents/MacOS/${APP_NAME}"

echo "🔏 Assinando bundle (ad-hoc)..."
codesign --force --deep --sign - "$APP_BUNDLE"

echo "✅ Pronto: $APP_BUNDLE"
echo "   Para abrir: open \"$APP_BUNDLE\""
echo "   Para instalar em /Applications: cp -R \"$APP_BUNDLE\" /Applications/"
