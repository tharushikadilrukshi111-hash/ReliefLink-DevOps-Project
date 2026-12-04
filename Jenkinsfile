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

    environment {
        CI_FRONTEND_PORT = '18082'
    }

    stages {

        stage('Source Checkout') {

            steps {

                deleteDir()

                checkout scm

                sh '''
                    echo "========== SOURCE REVISION =========="

                    git rev-parse HEAD

                    test ! -e .env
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
                    docker context show

                    docker info --format \
                        '{{json .SecurityOptions}}' \
                        | grep rootless

                    python3 --version
                    openssl version
                '''
            }
        }

        stage('Validate Test Scripts') {

            steps {

                sh '''
                    set -eu

                    bash -n scripts/ci-verify.sh

                    python3 -c 'import ast; ast.parse(open("scripts/smoke-test.py").read())'

                    echo "PASS: Test scripts validated"
                '''
            }
        }

        stage('Build and Integration Tests') {

            steps {

                sh '''
                    RELEASE_REVISION="$(git rev-parse HEAD)" bash scripts/ci-verify.sh
                '''
            }
        }
    }

    post {

        success {
            echo 'SUCCESS: ReliefLink CI pipeline passed'
        }

        failure {
            echo 'FAILURE: Review build and test logs'
        }

        always {
            echo 'ReliefLink pipeline execution completed'
        }
    }
}
