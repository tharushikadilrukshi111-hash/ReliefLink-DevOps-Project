pipeline {

    agent {
        label 'rootless-docker'
    }

    options {
        timestamps()
        disableConcurrentBuilds()
        skipDefaultCheckout()
        timeout(time: 25, unit: 'MINUTES')
    }

    parameters {

        booleanParam(
            name: 'PUBLISH_RELEASE',
            defaultValue: false,
            description: 'Publish an approved main-branch release to Docker Hub'
        )
    }

    environment {

        CI_FRONTEND_PORT = '18082'

        REGISTRY_NAMESPACE = 'tharushika2003'
    }

    stages {

        stage('Source Checkout') {

            steps {

                deleteDir()

                checkout scm

                sh '''
                    set -eu

                    echo "========== SOURCE REVISION =========="

                    git rev-parse HEAD

                    test ! -e .env
                    test ! -e backend/.env
                '''
            }
        }

        stage('Environment Verification') {

            steps {

                sh '''
                    set -eu

                    whoami
                    hostname

                    java -version
                    git --version

                    docker --version
                    docker compose version
                    docker buildx version

                    docker context show

                    docker info --format \
                        '{{json .SecurityOptions}}' \
                        | grep rootless

                    python3 --version
                    openssl version

                    echo "PASS: Environment verification"
                '''
            }
        }

        stage('Validate Test Scripts') {

            steps {

                sh '''
                    set -eu

                    bash -n scripts/ci-verify.sh

                    bash -n scripts/ci-release.sh

                    bash -n scripts/registry-plan.sh

                    bash -n scripts/publish-images.sh

                    python3 -c 'import ast; ast.parse(open("scripts/smoke-test.py").read())'

                    echo "PASS: All CI and publishing scripts validated"
                '''
            }
        }

        stage('Build Test and Prepare Release') {

            steps {

                sh '''
                    set -eu

                    REVISION="$(git rev-parse HEAD)"

                    RELEASE_CANDIDATE="$PWD/release-candidate.tsv" \
                        bash scripts/ci-release.sh "$REVISION"
                '''

                archiveArtifacts(
                    artifacts: 'release-candidate.tsv',
                    fingerprint: true
                )
            }
        }

        stage('Build and Test Database Image') {

            steps {

                sh '''#!/usr/bin/env bash
set -Eeuo pipefail

read -r REVISION TAG FRONTEND_ID BACKEND_ID < release-candidate.tsv

DB_IMAGE="relieflink-release-database:$TAG"

echo "========== BUILD DATABASE IMAGE =========="

docker build --pull \
    --label "org.opencontainers.image.revision=$REVISION" \
    -t "$DB_IMAGE" database/

echo "========== TEST DATABASE IMAGE =========="

NAME="relieflink-db-ci-$BUILD_NUMBER"
PW="$(openssl rand -hex 16)"

cleanup() { docker rm -f "$NAME" >/dev/null 2>&1 || true; }
trap cleanup EXIT

docker run -d --name "$NAME" \
    -e MYSQL_DATABASE=crisisbridge \
    -e MYSQL_USER=ci_test \
    -e MYSQL_PASSWORD="$PW" \
    -e MYSQL_RANDOM_ROOT_PASSWORD=yes \
    "$DB_IMAGE" >/dev/null

for i in $(seq 1 60); do
    if docker exec -e MYSQL_PWD="$PW" "$NAME" \
        mysql --protocol=TCP -h 127.0.0.1 -u ci_test crisisbridge \
        -e "SELECT COUNT(*) FROM users" >/dev/null 2>&1; then
        echo "PASS: Database image created schema and seed data"
        exit 0
    fi
    sleep 3
done

echo "FAIL: Database image did not initialise"
docker logs --tail 60 "$NAME" || true
exit 1
'''
            }
        }

        stage('Publish Approved Release') {

            when {

                expression {
                    return params.PUBLISH_RELEASE == true
                }
            }

            steps {

                sh '''
                    set -eu

                    HEAD_REVISION="$(git rev-parse HEAD)"

                    MAIN_REVISION="$(git rev-parse --verify refs/remotes/origin/main)"

                    if [ "$HEAD_REVISION" != "$MAIN_REVISION" ]; then

                        echo "FAIL: Publishing is restricted to approved main revision"

                        exit 1

                    fi

                    echo "PASS: Main revision verified"
                '''

                withCredentials([usernamePassword(
                    credentialsId: 'dockerhub-creds',
                    usernameVariable: 'REGISTRY_USER',
                    passwordVariable: 'REGISTRY_TOKEN'
                )]) {

                    sh '''#!/usr/bin/env bash
set +x
set -Eeuo pipefail

read -r REVISION TAG FRONTEND_ID BACKEND_ID \
    < release-candidate.tsv

test "$REVISION" = "$(git rev-parse HEAD)"

export PUBLISH_IMAGES=1

export RELEASE_MANIFEST="$PWD/release.tsv"

bash scripts/publish-images.sh \
    "$REVISION" \
    "$TAG" \
    "$FRONTEND_ID" \
    "$BACKEND_ID"
'''
                }

                withCredentials([usernamePassword(
                    credentialsId: 'dockerhub-creds',
                    usernameVariable: 'REGISTRY_USER',
                    passwordVariable: 'REGISTRY_TOKEN'
                )]) {

                    sh '''#!/usr/bin/env bash
set +x
set -Eeuo pipefail

read -r REVISION TAG FRONTEND_ID BACKEND_ID < release-candidate.tsv

SOURCE="relieflink-release-database:$TAG"
TARGET="docker.io/${REGISTRY_NAMESPACE}/relieflink-devops-database:$TAG"

ENDPOINT="$(docker context inspect rootless --format '{{.Endpoints.docker.Host}}')"
CFG="$(mktemp -d)"
trap 'rm -rf "$CFG"' EXIT
printf '{}\\n' > "$CFG/config.json"

dk() { docker --config "$CFG" --host "$ENDPOINT" "$@"; }

echo "========== PUBLISHING database =========="

printf '%s' "$REGISTRY_TOKEN" | dk login docker.io --username "$REGISTRY_USER" --password-stdin
unset REGISTRY_TOKEN

dk tag "$SOURCE" "$TARGET"
dk push "$TARGET"

printf 'database\\t%s\\t%s\\t%s\\n' "$REVISION" "$TAG" "$TARGET" >> release.tsv

echo "PASS: Database image published as $TARGET"
'''
                }

                archiveArtifacts(
                    artifacts: 'release.tsv',
                    fingerprint: true
                )
            }
        }
    }

    post {

        success {

            echo 'SUCCESS: ReliefLink CI completed'

            echo 'SUCCESS: Release preparation verified'

            script {

                // Hand the published release to the Azure CD pipeline
                if (params.PUBLISH_RELEASE && fileExists('release-candidate.tsv')) {

                    def releaseTag = readFile('release-candidate.tsv').trim().split(/\s+/)[1]

                    echo "Triggering ReliefLink-CD-Azure with release ${releaseTag}"

                    try {
                        build(
                            job: 'ReliefLink-CD-Azure',
                            parameters: [
                                string(name: 'IMAGE_TAG', value: releaseTag)
                            ],
                            wait: false
                        )
                    } catch (err) {
                        echo "WARNING: Could not trigger ReliefLink-CD-Azure: ${err}"
                    }
                }
            }
        }

        failure {

            echo 'FAILURE: Review CI and publishing logs'

            echo 'FAILURE: Deployment must not proceed'
        }

        always {

            echo 'ReliefLink pipeline execution completed'
        }
    }
}
