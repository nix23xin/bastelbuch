#!/usr/bin/env zsh
set -euo pipefail

# Baut macOS- und Android-Builds direkt mit den Supabase-Keys aus .env.
# Voraussetzung: docs/supabase_schema.sql wurde einmalig im Supabase SQL Editor ausgeführt.

cd "$(dirname "$0")/.."

if [[ ! -f .env ]]; then
  echo "Fehler: .env nicht gefunden." >&2
  exit 1
fi

flutter build macos --release --dart-define-from-file=.env
flutter build apk --release --dart-define-from-file=.env

echo "Fertig:"
echo "  macOS: build/macos/Build/Products/Release/Bastelbuch.app"
echo "  Android: build/app/outputs/flutter-apk/app-release.apk"
