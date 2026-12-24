#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_DIR"

APP_URL="http://localhost:8080"
EXPECTED_APPLES="${EXPECTED_APPLES:-5}"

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

if [ ! -f .env ]; then
  PROJECT="$(docker compose --env-file .env.example config | sed -n 's/^name: //p')"
  if [ -n "$(docker volume ls -q --filter "label=com.docker.compose.project=$PROJECT" --filter "label=com.docker.compose.volume=mongo-data")" ]; then
    echo "ERROR: .env is missing but a MongoDB volume already exists, so new passwords would not match it."
    echo "Restore .env, or run ./scripts/teardown.sh to delete the data and start clean."
    exit 1
  fi
  echo "    Generating .env with random MongoDB passwords..."
  random_password() { od -An -N16 -tx1 /dev/urandom | tr -d ' \n'; }
  (
    umask 077
    cat > .env <<EOF
MONGO_ROOT_USER=root
MONGO_ROOT_PASSWORD=$(random_password)
MONGO_APP_USER=apples_app
MONGO_APP_PASSWORD=$(random_password)
EOF
  )
fi

echo "==> [2/4] Building and starting containers..."
docker compose build
# One service at a time: on a redeploy, app2 keeps serving until the new app1 is healthy.
for service in mongo app1 app2 nginx; do
  docker compose up -d --wait "$service"
done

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
DB_APPLES="$(docker compose exec -T mongo sh -c 'mongosh fruits_db --quiet -u "$MONGO_APP_USER" -p "$MONGO_APP_PASSWORD" --eval "db.fruits.findOne({name: \"apples\"}).qty"' | tr -d '[:space:]')"
if [ "$DB_APPLES" != "$EXPECTED_APPLES" ]; then
  echo "ERROR: MongoDB has '${DB_APPLES}' apples, expected ${EXPECTED_APPLES}."
  echo "If you changed the data on purpose, run: EXPECTED_APPLES=<count> ./scripts/provision.sh"
  exit 1
fi

PAGE="$(curl -s "$APP_URL")"
if ! echo "$PAGE" | grep -q "Number of apples in DB: ${EXPECTED_APPLES}<"; then
  echo "ERROR: HTML page does not display expected apples count (${EXPECTED_APPLES})."
  echo "$PAGE"
  exit 1
fi
echo "PASS: MongoDB and the HTML page both show ${EXPECTED_APPLES} apples."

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
