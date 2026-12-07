#!/usr/bin/env bash

set -Eeuo pipefail

if [[ $# -ne 4 ]]; then
    echo "Usage: registry-plan.sh REVISION TAG FRONTEND_ID BACKEND_ID"
    exit 1
fi

REVISION="$1"
TAG="$2"

EXPECTED_FRONTEND_ID="$3"
EXPECTED_BACKEND_ID="$4"

NAMESPACE="${REGISTRY_NAMESPACE:-tharushika2003}"

if [[ ! "$REVISION" =~ ^[a-f0-9]{40}$ ]]; then
    echo "FAIL: Invalid Git revision"
    exit 1
fi

if [[ ! "$TAG" =~ ^git-${REVISION}-[a-f0-9]{10}$ ]]; then
    echo "FAIL: Release tag does not match source revision"
    exit 1
fi

if [[ ! "$NAMESPACE" =~ ^[a-z0-9][a-z0-9_-]*$ ]]; then
    echo "FAIL: Invalid registry namespace"
    exit 1
fi

if [[ "$(docker context show)" != "rootless" ]]; then
    echo "FAIL: Expected rootless Docker context"
    exit 1
fi

RUN_ID="${TAG##*-}"

CI_PROJECT="relieflink-ci-${RUN_ID}"

echo "========== REGISTRY RELEASE VALIDATION =========="

echo "Source revision: $REVISION"
echo "Release tag: $TAG"
echo "CI project: $CI_PROJECT"

for SERVICE in frontend backend; do

    if [[ "$SERVICE" == "frontend" ]]; then
        EXPECTED_ID="$EXPECTED_FRONTEND_ID"
    else
        EXPECTED_ID="$EXPECTED_BACKEND_ID"
    fi

    if [[ ! "$EXPECTED_ID" =~ ^sha256:[a-f0-9]{64}$ ]]; then
        echo "FAIL: Invalid image ID format"
        exit 1
    fi

    SOURCE_IMAGE="${CI_PROJECT}-${SERVICE}:latest"

    RELEASE_IMAGE="relieflink-release-${SERVICE}:${TAG}"

    TARGET_IMAGE="docker.io/${NAMESPACE}/relieflink-devops-${SERVICE}:${TAG}"

    SOURCE_ID="$(docker image inspect \
        --format '{{.Id}}' "$SOURCE_IMAGE")"

    RELEASE_ID="$(docker image inspect \
        --format '{{.Id}}' "$RELEASE_IMAGE")"

    if [[ "$SOURCE_ID" != "$EXPECTED_ID" ]]; then
        echo "FAIL: CI source image identity mismatch"
        exit 1
    fi

    if [[ "$RELEASE_ID" != "$EXPECTED_ID" ]]; then
        echo "FAIL: Release image identity mismatch"
        exit 1
    fi

    echo
    echo "Component: $SERVICE"
    echo "Image ID: $RELEASE_ID"
    echo "Local image: $RELEASE_IMAGE"
    echo "Proposed registry image: $TARGET_IMAGE"

    echo "PASS: $SERVICE release identity verified"

done

echo
echo "PASS: Registry release plan validated"
echo "DRY RUN: No images uploaded"
