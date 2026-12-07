#!/usr/bin/env bash
# Passes local secrets from env.json (gitignored) when it exists.
DEFINES=()
[ -f env.json ] && DEFINES=(--dart-define-from-file=env.json)
flutter run -d chrome --web-hostname localhost --web-port 65228 "${DEFINES[@]}" "$@"
