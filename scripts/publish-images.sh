#!/usr/bin/env bash

set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [[ $# -ne 4 ]]; then

    echo "Usage: publish-images.sh REVISION TAG FRONTEND_ID BACKEND_ID"
    exit 1

fi

REVISION="$1"
TAG="$2"
FRONTEND_ID="$3"
BACKEND_ID="$4"

NAMESPACE="${REGISTRY_NAMESPACE:-tharushika2003}"

MODE="${PUBLISH_IMAGES:-0}"

export REGISTRY_NAMESPACE="$NAMESPACE"

echo "========== RELEASE VALIDATION =========="

bash "$ROOT/scripts/registry-plan.sh" \
    "$REVISION" \
    "$TAG" \
    "$FRONTEND_ID" \
    "$BACKEND_ID"

echo "PASS: Release validation completed"

echo "========== PUBLISHING PLAN =========="

for SERVICE in frontend backend; do

    SOURCE="relieflink-release-${SERVICE}:${TAG}"

    TARGET="docker.io/${NAMESPACE}/relieflink-devops-${SERVICE}:${TAG}"

    echo "Source: $SOURCE"
    echo "Target: $TARGET"

done

if [[ "$MODE" == "0" ]]; then

    echo "PASS: Publishing plan validated"
    echo "DRY RUN: Authentication and upload disabled"

    exit 0

fi

if [[ "$MODE" != "1" ]]; then

    echo "FAIL: Invalid publishing mode"
    exit 1

fi

: "${REGISTRY_NAMESPACE:?Registry namespace required}"
: "${REGISTRY_USER:?Authorized registry username required}"
: "${REGISTRY_TOKEN:?Authorized registry token required}"
: "${RELEASE_MANIFEST:?Release manifest output path required}"

if [[ -e "$RELEASE_MANIFEST" ]]; then

    echo "FAIL: Release manifest already exists"
    exit 1

fi

ENDPOINT="$(docker context inspect rootless \
    --format '{{.Endpoints.docker.Host}}')"

if [[ "$ENDPOINT" != unix://* ]]; then

    echo "FAIL: Expected local rootless Docker socket"
    exit 1

fi

umask 077

TEMP_DIR="$(mktemp -d)"

cleanup() {

    rm -rf -- "$TEMP_DIR"

}

trap cleanup EXIT

mkdir -p "$TEMP_DIR/docker"

printf '{}\n' > "$TEMP_DIR/docker/config.json"

unset DOCKER_CONTEXT DOCKER_HOST

dk() {

    docker \
        --config "$TEMP_DIR/docker" \
        --host "$ENDPOINT" "$@"

}

dk info --format '{{json .SecurityOptions}}' \
    | grep -q rootless

dk buildx version

echo "========== REGISTRY AUTHENTICATION =========="

printf '%s' "$REGISTRY_TOKEN" \
    | dk login docker.io \
        --username "$REGISTRY_USER" \
        --password-stdin

unset REGISTRY_TOKEN

echo "PASS: Registry authentication"

printf 'component\trevision\ttag\timage_reference\tdigest\n' \
    > "$TEMP_DIR/release.tsv"

for SERVICE in frontend backend; do

    if [[ "$SERVICE" == "frontend" ]]; then

        EXPECTED_ID="$FRONTEND_ID"

    else

        EXPECTED_ID="$BACKEND_ID"

    fi

    SOURCE="relieflink-release-${SERVICE}:${TAG}"

    REPOSITORY="docker.io/${NAMESPACE}/relieflink-devops-${SERVICE}"

    TARGET="${REPOSITORY}:${TAG}"

    SOURCE_ID="$(dk image inspect \
        --format '{{.Id}}' "$SOURCE")"

    if [[ "$SOURCE_ID" != "$EXPECTED_ID" ]]; then

        echo "FAIL: Release image identity mismatch"
        exit 1

    fi

    if dk buildx imagetools inspect "$TARGET" \
        >/dev/null 2>&1; then

        echo "FAIL: Remote release tag already exists"
        exit 1

    fi

    echo "========== PUBLISHING $SERVICE =========="

    dk tag "$SOURCE" "$TARGET"

    TARGET_ID="$(dk image inspect \
        --format '{{.Id}}' "$TARGET")"

    if [[ "$TARGET_ID" != "$EXPECTED_ID" ]]; then

        echo "FAIL: Tagged image identity mismatch"
        exit 1

    fi

    dk push "$TARGET" \
        | tee "$TEMP_DIR/${SERVICE}-push.log"

    PUSH_DIGEST="$(awk '
        /digest: sha256:/ {
            for (i=1; i<=NF; i++) {
                if ($i == "digest:") print $(i+1)
            }
        }
    ' "$TEMP_DIR/${SERVICE}-push.log" | tail -n 1)"

    REMOTE_DIGEST="$(dk buildx imagetools inspect "$TARGET" \
        | awk '$1 == "Digest:" && !seen++ {print $2}')"

    if [[ ! "$REMOTE_DIGEST" =~ ^sha256:[a-f0-9]{64}$ ]]; then

        echo "FAIL: Invalid remote image digest"
        exit 1

    fi

    if [[ "$REMOTE_DIGEST" != "$PUSH_DIGEST" ]]; then

        echo "FAIL: Remote digest verification"
        exit 1

    fi

    
    echo "========== VERIFY PUBLISHED IMAGE =========="

    dk pull "${REPOSITORY}@${REMOTE_DIGEST}"

    PULLED_ID="$(dk image inspect \
        --format '{{.Id}}' \
        "${REPOSITORY}@${REMOTE_DIGEST}")"

    if [[ "$PULLED_ID" != "$EXPECTED_ID" ]]; then

        echo "FAIL: Pulled image identity mismatch"
        exit 1

    fi

    echo "PASS: Published image identity verified"

echo "PASS: $SERVICE image published"
    echo "PASS: Remote digest verified"
    echo "Digest: $REMOTE_DIGEST"

    printf '%s\t%s\t%s\t%s\t%s\n' \
        "$SERVICE" \
        "$REVISION" \
        "$TAG" \
        "${REPOSITORY}@${REMOTE_DIGEST}" \
        "$REMOTE_DIGEST" \
        >> "$TEMP_DIR/release.tsv"

done

dk logout docker.io

cp "$TEMP_DIR/release.tsv" "$RELEASE_MANIFEST"

echo "PASS: Release manifest generated"

echo "SUCCESS: Docker Hub publishing completed"
