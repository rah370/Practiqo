#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

echo "Starting Practiqo stack..."

if [[ ! -f services/api/.env ]]; then
  cp services/api/.env.example services/api/.env
  echo "Created services/api/.env from .env.example"
fi
perl -i -pe 's/^DEV_AUTH_BYPASS=.*/DEV_AUTH_BYPASS=true/' services/api/.env
echo "DEV_AUTH_BYPASS=true (local dev only)"

echo "Starting Docker (Postgres + API)..."
docker compose up --build -d

echo "Waiting for API..."
until curl -sf http://127.0.0.1:8000/health >/dev/null; do
  sleep 2
done
echo "API is up at http://localhost:8000"

# Default: Android emulator. Pass "ios" for iOS Simulator.
TARGET="${1:-android}"
cd apps/student-mobile
flutter pub get
case "$TARGET" in
  ios)
    echo "Starting Flutter (iOS Simulator → 127.0.0.1:8000)..."
    flutter run --dart-define=PRACTIQO_API=http://127.0.0.1:8000
    ;;
  macos)
    echo "Starting Flutter (macOS → 127.0.0.1:8000)..."
    flutter run -d macos --dart-define=PRACTIQO_API=http://127.0.0.1:8000
    ;;
  android|*)
    echo "Starting Flutter (Android emulator → 10.0.2.2:8000)..."
    flutter run --dart-define=PRACTIQO_API=http://10.0.2.2:8000
    ;;
esac
