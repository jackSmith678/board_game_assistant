#!/bin/sh
set -eu
cd "$(dirname "$0")"
(
  cd web
  pnpm install --frozen-lockfile
  pnpm build
)
cd host
flutter pub get --enforce-lockfile
