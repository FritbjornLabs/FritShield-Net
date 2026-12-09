#!/usr/bin/env bash
# install.sh — Non-root local user installation for fritshield-net CLI helpers.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN_DIR="${HOME}/.local/bin"
CFG_DIR="${HOME}/.config/fritshield-net"

mkdir -p "${BIN_DIR}" "${CFG_DIR}"
ln -sf "${REPO_DIR}/linux/setup-ssh-tunnel.sh" "${BIN_DIR}/fritshield-tunnel"
ln -sf "${REPO_DIR}/tests/validate_repo.sh" "${BIN_DIR}/fritshield-net-validate"

if [ ! -f "${CFG_DIR}/hosts.yml" ]; then
    cp "${REPO_DIR}/inventory/hosts.example.yml" "${CFG_DIR}/hosts.yml"
fi

echo "[OK] fritshield-net installed locally:"
echo "     Tunnel helper: ${BIN_DIR}/fritshield-tunnel"
echo "     Validator:     ${BIN_DIR}/fritshield-net-validate"
echo "     Inventory:     ${CFG_DIR}/hosts.yml"
