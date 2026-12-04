#!/usr/bin/env bash

set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

umask 077

unset DB_NAME DB_USER DB_PASSWORD DB_ROOT_PASSWORD
unset JWT_SECRET JWT_EXPIRES_IN ADMIN_PASSWORD
unset CLIENT_ORIGIN FRONTEND_PORT

PROJECT="relieflink-ci-$(openssl rand -hex 5)"
export COMPOSE_PROJECT_NAME="$PROJECT"

PORT="${CI_FRONTEND_PORT:-18082}"

ENV_FILE="$(mktemp)"

dc() {
    docker compose \
        --env-file "$ENV_FILE" \
        -p "$PROJECT" \
        -f "$ROOT/docker-compose.yml" "$@"
}

cleanup() {
    local result=$?

    trap - EXIT
    set +e

    echo "========== CI CLEANUP =========="

    dc down --volumes --remove-orphans

    local cleanup_result=$?

    rm -f "$ENV_FILE"

    if [ "$result" -eq 0 ] && [ "$cleanup_result" -ne 0 ]; then
        result="$cleanup_result"
    fi

    exit "$result"
}

trap cleanup EXIT

echo "========== CI ENVIRONMENT =========="
echo "Compose project: $PROJECT"
echo "Frontend port: $PORT"

{
    printf 'DB_NAME=crisisbridge\n'
    printf 'DB_USER=relieflink_ci\n'
    printf 'DB_PASSWORD=%s\n' "$(openssl rand -hex 24)"
    printf 'DB_ROOT_PASSWORD=%s\n' "$(openssl rand -hex 24)"
    printf 'JWT_SECRET=%s\n' "$(openssl rand -hex 48)"
    printf 'ADMIN_PASSWORD=%s\n' "$(openssl rand -hex 24)"
    printf 'JWT_EXPIRES_IN=8h\n'
    printf 'CLIENT_ORIGIN=http://localhost:%s\n' "$PORT"
    printf 'FRONTEND_PORT=%s\n' "$PORT"
} > "$ENV_FILE"

echo "PASS: Temporary CI credentials generated"

echo "========== COMPOSE VALIDATION =========="

dc config -q

echo "PASS: Compose configuration"

echo "========== MYSQL IMAGE =========="

dc pull db

echo "========== BUILD IMAGES =========="

dc build backend frontend

echo "PASS: Application images built"

echo "========== APPLICATION STARTUP =========="

dc up -d

dc ps -a

echo "========== BACKEND SECURITY =========="

dc exec -T backend node -e '
if (process.getuid() === 0) {
    console.error("FAIL: Backend running as root");
    process.exit(1);
}
console.log("PASS: Backend non-root execution");
'

echo "========== NGINX VALIDATION =========="

dc exec -T frontend nginx -t

echo "========== SMOKE TESTS =========="

python3 "$ROOT/scripts/smoke-test.py" \
    "http://localhost:$PORT" \
    "$ENV_FILE"

echo "========== WEBSOCKET TEST =========="

dc exec -T backend node --input-type=module -e '
const ws = new WebSocket(
    "ws://frontend/socket.io/?EIO=4&transport=websocket"
);

const timer = setTimeout(() => {
    console.error("FAIL: WebSocket timeout");
    process.exit(1);
}, 10000);

ws.addEventListener("message", event => {
    const message = String(event.data);

    if (message.startsWith("0")) {
        ws.send("40");
    }

    if (message === "2") {
        ws.send("3");
    }

    if (message.includes("system:hello")) {
        clearTimeout(timer);
        console.log("PASS: WebSocket communication");
        ws.close();
    }
});

ws.addEventListener("error", () => {
    console.error("FAIL: WebSocket connection");
    process.exit(1);
});
'

echo "========== DATABASE PERSISTENCE =========="

sql() {
    dc exec -T db sh -c '
        MYSQL_PWD="$MYSQL_PASSWORD" mysql \
            --protocol=TCP \
            -h 127.0.0.1 \
            -u "$MYSQL_USER" \
            "$MYSQL_DATABASE" "$@"
    ' sh "$@"
}

sql -e "
CREATE TABLE ci_persistence_probe (
    id INT PRIMARY KEY,
    message VARCHAR(100)
);

INSERT INTO ci_persistence_probe
VALUES (1, 'ci-persistence-pass');
"

dc down

dc up -d

VALUE="$(sql -N -B -e \
    "SELECT message FROM ci_persistence_probe WHERE id=1;")"

if [ "$VALUE" != "ci-persistence-pass" ]; then
    echo "FAIL: Database persistence"
    exit 1
fi

echo "PASS: Database persistence"

echo "========== POST-RESTART TESTS =========="

python3 "$ROOT/scripts/smoke-test.py" \
    "http://localhost:$PORT" \
    "$ENV_FILE"

echo "======================================"
echo "SUCCESS: ALL CI TESTS PASSED"
echo "======================================"
