#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_DIR"

echo "==> Stopping containers and removing networks and volumes..."
docker compose down -v --remove-orphans

echo "SUCCESS: Environment cleaned completely."