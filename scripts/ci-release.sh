#!/usr/bin/env bash

set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

REVISION="${1:?Git revision required}"

if [[ ! "$REVISION" =~ ^[a-f0-9]{40}$ ]]; then
    echo "FAIL: Invalid release revision"
    exit 1
fi

umask 077

LOG_FILE="$(mktemp)"

trap 'rm -f "$LOG_FILE"' EXIT

echo "========== TEST-GATED RELEASE =========="

RELEASE_REVISION="$REVISION" \
    bash "$ROOT/scripts/ci-verify.sh" | tee "$LOG_FILE"

echo "PASS: Integration tests and cleanup completed"

mapfile -t TAGS < <(
    awk '/^Release tag: / {print $3}' "$LOG_FILE"
)

mapfile -t IMAGE_IDS < <(
    awk '/^Image ID: / {print $3}' "$LOG_FILE"
)

if [[ "${#TAGS[@]}" -ne 1 ]]; then
    echo "FAIL: Expected exactly one release tag"
    exit 1
fi

if [[ "${#IMAGE_IDS[@]}" -ne 2 ]]; then
    echo "FAIL: Expected exactly two release image IDs"
    exit 1
fi

TAG="${TAGS[0]}"

CI_PROJECT="relieflink-ci-${TAG##*-}"

echo "========== VERIFY CI CLEANUP =========="

CONTAINERS="$(docker ps -aq \
    --filter "label=com.docker.compose.project=$CI_PROJECT")"

NETWORKS="$(docker network ls -q \
    --filter "label=com.docker.compose.project=$CI_PROJECT")"

VOLUMES="$(docker volume ls -q \
    --filter "label=com.docker.compose.project=$CI_PROJECT")"

if [[ -n "$CONTAINERS" || -n "$NETWORKS" || -n "$VOLUMES" ]]; then
    echo "FAIL: Temporary CI resources remain"
    exit 1
fi

echo "PASS: CI resource cleanup verified"

PUBLISH_IMAGES=0 bash "$ROOT/scripts/publish-images.sh" \
    "$REVISION" \
    "$TAG" \
    "${IMAGE_IDS[0]}" \
    "${IMAGE_IDS[1]}"

if [[ -n "${RELEASE_CANDIDATE:-}" ]]; then

    if [[ -e "$RELEASE_CANDIDATE" ]]; then
        echo "FAIL: Release candidate already exists"
        exit 1
    fi

    printf '%s\t%s\t%s\t%s\n' \
        "$REVISION" \
        "$TAG" \
        "${IMAGE_IDS[0]}" \
        "${IMAGE_IDS[1]}" \
        > "$RELEASE_CANDIDATE"

    echo "PASS: Release candidate manifest generated"

fi

echo "SUCCESS: Registry release preparation completed"
