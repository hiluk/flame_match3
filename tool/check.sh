#!/usr/bin/env bash
# Все проверки кода: их запускают CI и .githooks/pre-push.
set -euo pipefail
cd "$(dirname "$0")/.."

packages=(packages/match3_rules packages/slot_rules)

flutter pub get --enforce-lockfile
# Анализатор проверяет и вложенные пакеты, им нужны свои зависимости.
for package in "${packages[@]}"; do dart pub get -C "$package"; done
dart pub get -C server --enforce-lockfile

dart format --output=none --set-exit-if-changed lib test tool packages server
flutter analyze
flutter test
for package in "${packages[@]}" server; do (cd "$package" && dart test); done
