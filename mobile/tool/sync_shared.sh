#!/usr/bin/env sh
# Copy the single-source-of-truth JSON files from /shared into the Flutter assets.
# Backend tests fail if these copies drift (backend/tests/test_shared_sync.py).
set -e
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
mkdir -p "$ROOT/mobile/assets/shared"
cp "$ROOT"/shared/*.json "$ROOT/mobile/assets/shared/"
echo "synced: $(ls "$ROOT/mobile/assets/shared")"
