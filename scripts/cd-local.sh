#!/usr/bin/env bash

set -Eeuo pipefail

if [[ $# -ne 2 ]]; then
    echo "Usage: cd-local.sh PROJECT_REPO RELEASE_CANDIDATE"
    exit 1
fi

REPO="$1"
CANDIDATE="$2"

PORT=18083

echo "========== CD RELEASE SELECTION =========="

test -f "$CANDIDATE"

test "$(wc -l < "$CANDIDATE")" -eq 1

read -r REVISION TAG FRONTEND_ID BACKEND_ID EXTRA \
    < "$CANDIDATE"

if [[ -n "${EXTRA:-}" ]]; then
    echo "FAIL: Unexpected release candidate fields"
    exit 1
fi

if [[ ! "$REVISION" =~ ^[a-f0-9]{40}$ ]]; then
    echo "FAIL: Invalid source revision"
    exit 1
fi

if [[ ! "$TAG" =~ ^git-${REVISION}-[a-f0-9]{10}$ ]]; then
    echo "FAIL: Invalid release tag"
    exit 1
fi

if [[ ! "$FRONTEND_ID" =~ ^sha256:[a-f0-9]{64}$ ]]; then
    echo "FAIL: Invalid frontend image ID"
    exit 1
fi

if [[ ! "$BACKEND_ID" =~ ^sha256:[a-f0-9]{64}$ ]]; then
    echo "FAIL: Invalid backend image ID"
    exit 1
fi

test "$(docker context show)" = "rootless"

docker info --format '{{json .SecurityOptions}}' \
    | grep -q rootless

git -C "$REPO" cat-file -e "${REVISION}^{commit}"

echo "Source revision: $REVISION"
echo "Release tag: $TAG"
echo "PASS: Release candidate format validated"

echo "========== VERIFY TESTED IMAGES =========="

FRONTEND_IMAGE="relieflink-release-frontend:$TAG"
BACKEND_IMAGE="relieflink-release-backend:$TAG"

test "$(docker image inspect \
    --format '{{.Id}}' "$FRONTEND_IMAGE")" = "$FRONTEND_ID"

test "$(docker image inspect \
    --format '{{.Id}}' "$BACKEND_IMAGE")" = "$BACKEND_ID"

docker image inspect mysql:8.4 >/dev/null

echo "PASS: Frontend image identity verified"
echo "PASS: Backend image identity verified"

if [[ -n "$(ss -H -lnt 'sport = :18083')" ]]; then
    echo "FAIL: Staging port already in use"
    exit 1
fi

umask 077

PROJECT="relieflink-cd-$(openssl rand -hex 5)"

TEMP_DIR="$(mktemp -d)"

SOURCE="$TEMP_DIR/source"

ENV_FILE="$TEMP_DIR/staging.env"

OVERRIDE="$TEMP_DIR/compose.cd.yml"

STARTED=0

dc() {
    docker compose \
        --project-directory "$SOURCE" \
        --env-file "$ENV_FILE" \
        -p "$PROJECT" \
        -f "$SOURCE/docker-compose.yml" \
        -f "$OVERRIDE" \
        "$@"
}

cleanup() {

    RESULT=$?

    trap - EXIT

    set +e

    echo "========== CD CLEANUP =========="

    if [[ "$STARTED" == "1" ]]; then

        dc down --volumes --remove-orphans

        if [[ $? -ne 0 ]]; then
            RESULT=1
        fi

    fi

    rm -rf -- "$TEMP_DIR"

    if [[ "$RESULT" == "0" ]]; then
        echo "SUCCESS: Local CD deployment rehearsal completed"
    else
        echo "FAILURE: Local CD deployment rehearsal failed"
    fi

    exit "$RESULT"
}

trap cleanup EXIT

mkdir -p "$SOURCE"

echo "========== PREPARE RELEASE CONFIGURATION =========="

git -C "$REPO" archive "$REVISION" \
    | tar -x -C "$SOURCE"

test -f "$SOURCE/docker-compose.yml"

test ! -e "$SOURCE/.env"
test ! -e "$SOURCE/backend/.env"

echo "========== DATABASE FILE PERMISSIONS =========="

test -f "$SOURCE/database/schema.sql"
test -f "$SOURCE/database/seed.sql"

chmod 644 \
    "$SOURCE/database/schema.sql" \
    "$SOURCE/database/seed.sql"

stat -c '%a %n' \
    "$SOURCE/database/schema.sql" \
    "$SOURCE/database/seed.sql"

echo "PASS: Database initialization files prepared"


unset DB_HOST DB_PORT DB_NAME DB_USER DB_PASSWORD
unset DB_ROOT_PASSWORD JWT_SECRET JWT_EXPIRES_IN
unset ADMIN_PASSWORD CLIENT_ORIGIN FRONTEND_PORT
unset COMPOSE_PROJECT_NAME

cat > "$ENV_FILE" <<EOF
DB_NAME=crisisbridge
DB_USER=relieflink_app
DB_PASSWORD=$(openssl rand -hex 24)
DB_ROOT_PASSWORD=$(openssl rand -hex 24)
JWT_SECRET=$(openssl rand -hex 32)
JWT_EXPIRES_IN=8h
ADMIN_PASSWORD=$(openssl rand -hex 24)
CLIENT_ORIGIN=http://localhost:$PORT
FRONTEND_PORT=$PORT
EOF

cat > "$OVERRIDE" <<EOF
services:
  frontend:
    build: !reset null
    image: "$FRONTEND_IMAGE"
    pull_policy: never

  backend:
    build: !reset null
    image: "$BACKEND_IMAGE"
    pull_policy: never

  db-init:
    image: "$BACKEND_IMAGE"
    pull_policy: never

  db:
    pull_policy: never
EOF

echo "Staging project: $PROJECT"
echo "Staging port: $PORT"

dc config --quiet

echo "PASS: Deployment configuration validated"

echo "========== DEPLOY TESTED RELEASE =========="

STARTED=1


if dc up -d --no-build --pull never; then

    echo "PASS: Staging container startup"

else

    RESULT=$?

    echo "========== STAGING STARTUP DIAGNOSTICS =========="

    dc ps -a || true

    echo "========== MYSQL ERROR LOGS =========="

    dc logs --no-color --tail=100 db || true

    echo "========== MYSQL STARTUP FAILED =========="

    exit "$RESULT"

fi


dc ps -a

echo "PASS: Release deployment started without rebuilding"

echo "========== DEPLOYMENT HEALTH VERIFICATION =========="

python3 - "$PORT" <<'PY'
import json
import sys
import time
import urllib.request

port = sys.argv[1]
base = f"http://127.0.0.1:{port}"

for attempt in range(60):
    try:
        with urllib.request.urlopen(base + "/", timeout=3) as response:
            assert response.status == 200

        with urllib.request.urlopen(
            base + "/api/health", timeout=3
        ) as response:
            health = json.load(response)

        assert health.get("ok") is True
        assert health.get("database") == "connected"

        print("PASS: Deployed frontend availability")
        print("PASS: Deployed backend API health")
        print("PASS: Deployed MySQL connectivity")
        break

    except Exception:
        time.sleep(2)

else:
    raise SystemExit("FAIL: Deployment health verification timed out")
PY

echo "========== DEPLOYED IMAGE VERIFICATION =========="

for SERVICE in frontend backend; do

    CONTAINER="$(dc ps -q "$SERVICE")"

    test -n "$CONTAINER"

    ACTUAL_IMAGE="$(docker inspect \
        --format '{{.Config.Image}}' "$CONTAINER")"

    EXPECTED_IMAGE="relieflink-release-${SERVICE}:${TAG}"

    test "$ACTUAL_IMAGE" = "$EXPECTED_IMAGE"

    echo "PASS: $SERVICE deployed from tested release"

done

test "$(docker image inspect \
    --format '{{.Id}}' "$FRONTEND_IMAGE")" = "$FRONTEND_ID"

test "$(docker image inspect \
    --format '{{.Id}}' "$BACKEND_IMAGE")" = "$BACKEND_ID"

echo "========== DEPLOYMENT SUMMARY =========="

echo "Revision: $REVISION"
echo "Release: $TAG"
echo "Environment: Local staging rehearsal"
echo "Image rebuild: Disabled"
echo "Registry pull: Disabled"
echo "Cloud deployment: Not performed"

echo "PASS: Deployment verification completed"
