#!/bin/sh
# Run from any directory. No global packages or platform settings are modified.
set -eu
cd "$(dirname "$0")/.."
target=${1:-check}
case "$target" in
  prepare|check|android|ios|all) ;;
  *) echo "Usage: $0 [prepare|check|android|ios|all]" >&2; exit 2 ;;
esac

if ! command -v node >/dev/null 2>&1 || ! command -v pnpm >/dev/null 2>&1; then
  echo "Rebuilding the player page requires Node.js 24 and pnpm 11.25.0." >&2
  echo "To run the bundled app directly, use: cd apps/host_app && flutter run" >&2
  exit 1
fi

(
  cd apps/player_web
  pnpm install --frozen-lockfile
  if [ "$target" != prepare ]; then
    pnpm format
    pnpm test
  fi
  # Typecheck, build, inspect every emitted asset, then replace the Flutter copy.
  pnpm build
)
(cd apps/host_app && flutter pub get --enforce-lockfile)
if [ "$target" = prepare ]; then exit 0; fi

dart format --output=none --set-exit-if-changed test packages tool/package_game.dart tool/generate_game_sdk.dart \
  apps/host_app/lib apps/host_app/test apps/host_app/integration_test
flutter analyze --no-pub
dart run tool/generate_game_sdk.dart --check
node --test test/game_packages.test.mjs
dart test --reporter expanded
python3 -B -m unittest discover -s tool -p 'test_*.py'
(cd apps/host_app && flutter test --no-pub --reporter expanded)

if [ "$target" = android ] || [ "$target" = all ]; then
  (cd apps/host_app && flutter build apk --release --dart-define=APP_ENV=production --dart-define="GAME_ROOT_PUBLIC_KEY=${GAME_ROOT_PUBLIC_KEY:-}")
  python3 tool/verify_bundle.py apps/host_app/build/app/outputs/flutter-apk/app-release.apk
fi
if [ "$target" = ios ] || [ "$target" = all ]; then
  (cd apps/host_app && flutter build ios --release --no-codesign --dart-define=APP_ENV=production --dart-define="GAME_ROOT_PUBLIC_KEY=${GAME_ROOT_PUBLIC_KEY:-}")
  python3 tool/verify_bundle.py apps/host_app/build/ios/iphoneos/Runner.app
fi
