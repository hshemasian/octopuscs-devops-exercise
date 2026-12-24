#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_DIR"

APP_URL="http://localhost:8080"

echo "==> [1/4] Checking prerequisites..."
for cmd in docker curl; do
  if ! command -v "$cmd" > /dev/null 2>&1; then
    echo "ERROR: '$cmd' is not installed."
    exit 1
  fi
done
docker compose version > /dev/null 2>&1 || {
  echo "ERROR: Docker Compose v2 plugin is not available."
  exit 1
}

echo "==> [2/4] Building and starting containers..."
docker compose up -d --build

echo "==> [3/4] Waiting for application at $APP_URL..."
READY=false
for i in $(seq 1 20); do
  if curl -sf "$APP_URL" > /dev/null; then
    READY=true
    break
  fi
  sleep 2
done

if [ "$READY" != "true" ]; then
  echo "ERROR: Application did not respond at $APP_URL in time."
  docker compose ps
  exit 1
fi

echo "==> [4/4] Running automated verification tests..."
EXPECTED_APPLES="$(docker exec mongo mongosh fruits_db --quiet --eval "db.fruits.findOne({name: 'apples'}).qty" | tr -d '[:space:]')"
if [ -z "$EXPECTED_APPLES" ]; then
  echo "ERROR: Failed to read apples qty from MongoDB."
  exit 1
fi

PAGE="$(curl -s "$APP_URL")"
if ! echo "$PAGE" | grep -q "Number of apples in DB: ${EXPECTED_APPLES}"; then
  echo "ERROR: HTML page does not display expected apples count (${EXPECTED_APPLES})."
  echo "$PAGE"
  exit 1
fi
echo "PASS: HTML displays dynamic apples count from MongoDB (${EXPECTED_APPLES})."

RESPONSES=""
for i in $(seq 1 6); do
  RESPONSES+="$(curl -s "$APP_URL" | grep "Served by container:" || true)"$'\n'
done

if echo "$RESPONSES" | grep -q "app1" && echo "$RESPONSES" | grep -q "app2"; then
  echo "PASS: Load balancer distributes traffic between app1 and app2."
else
  echo "ERROR: Load balancer did not route requests to both app1 and app2."
  echo "$RESPONSES"
  exit 1
fi

echo ""
echo "SUCCESS! Application is up and verified at $APP_URL"
docker compose ps