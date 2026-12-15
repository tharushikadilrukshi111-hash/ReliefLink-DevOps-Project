#!/usr/bin/env bash
# Install the CD tools (Ansible, Azure CLI, Terraform) for the current user
# only. No sudo or password needed. Everything goes into:
#   ~/relieflink-tools/venv/bin   (ansible-playbook, az)
#   ~/.local/bin                  (terraform, if it is not installed already)
#
# Run it as the same Linux user that the Jenkins agent runs as:
#   bash scripts/setup-cd-tools.sh

set -Eeuo pipefail

TOOLS="$HOME/relieflink-tools"
VENV="$TOOLS/venv"
BIN="$HOME/.local/bin"
TF_VERSION="1.9.8"

mkdir -p "$TOOLS" "$BIN"

echo "========== PYTHON ENVIRONMENT =========="

PIP=""

if python3 -m venv "$VENV" >/dev/null 2>&1 && [[ -x "$VENV/bin/pip" ]]; then
    PIP="$VENV/bin/pip"
    echo "PASS: Virtual environment created at $VENV"
else
    # python3-venv is not installed and we cannot use sudo:
    # build the environment without pip, then add pip ourselves.
    rm -rf "$VENV"
    python3 -m venv --without-pip "$VENV"
    curl -fsSL https://bootstrap.pypa.io/get-pip.py -o "$TOOLS/get-pip.py"
    "$VENV/bin/python" "$TOOLS/get-pip.py" --quiet
    PIP="$VENV/bin/pip"
    echo "PASS: Virtual environment created at $VENV (pip bootstrapped)"
fi

"$PIP" install --quiet --upgrade pip

echo "========== ANSIBLE =========="
"$PIP" install --quiet ansible-core
"$VENV/bin/ansible-playbook" --version | head -n 1

echo "========== AZURE CLI (takes a few minutes) =========="
"$PIP" install --quiet azure-cli
"$VENV/bin/az" version --output table

echo "========== TERRAFORM =========="
if command -v terraform >/dev/null 2>&1; then
    echo "Terraform already installed: $(command -v terraform)"
else
    curl -fsSL -o "$TOOLS/terraform.zip" \
        "https://releases.hashicorp.com/terraform/${TF_VERSION}/terraform_${TF_VERSION}_linux_amd64.zip"
    python3 -c "import zipfile,sys; zipfile.ZipFile(sys.argv[1]).extract('terraform', sys.argv[2])" \
        "$TOOLS/terraform.zip" "$BIN"
    chmod +x "$BIN/terraform"
fi
PATH="$VENV/bin:$BIN:$PATH" terraform version | head -n 1

echo "========== SHELL PATH =========="
LINE='export PATH="$HOME/relieflink-tools/venv/bin:$HOME/.local/bin:$PATH"'
grep -qxF "$LINE" "$HOME/.bashrc" 2>/dev/null || echo "$LINE" >> "$HOME/.bashrc"

echo "PASS: CD tools ready. Open a new terminal (or run: source ~/.bashrc)"
