#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT/backend"
PYTHONPATH=. python -m pytest -q
python -m compileall -q app tests
cd "$ROOT"
python3 scripts/encrypted_backup.py --help >/dev/null
