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
