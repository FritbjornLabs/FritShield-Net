#!/usr/bin/env bash
# validate_repo.sh — Static syntax & safety validation for fritshield-net scripts.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
echo "[*] Validating bash scripts in ${REPO_DIR}..."
for sh_file in "${REPO_DIR}"/linux/*.sh "${REPO_DIR}"/tests/*.sh; do
    bash -n "${sh_file}"
    echo "    [OK] bash -n $(basename "${sh_file}")"
done

echo "[*] Checking router, internet & privacy guardrails..."
if grep -rnE "upnpc|natpmp|default deny outgoing|AllowedIPs\s*=\s*0\.0\.0\.0/0" "${REPO_DIR}/linux" "${REPO_DIR}/windows10"; then
    echo "[FAIL] Forbidden router-modifying or internet-blocking directive detected!" >&2
    exit 1
fi
if grep -rnE "/home/[a-zA-Z0-9_-]+/" "${REPO_DIR}/README.md" "${REPO_DIR}/inventory" "${REPO_DIR}/linux" "${REPO_DIR}/windows10" "${REPO_DIR}/install.sh"; then
    echo "[FAIL] Local home path detected in repo!" >&2
    exit 1
fi
echo "    [OK] Zero router-modification, internet-blocking, or personal path leaks found."

echo "[*] Running --dry-run smoke checks..."
"${REPO_DIR}/linux/setup-samba-share.sh" --dry-run >/dev/null
"${REPO_DIR}/linux/setup-wireguard-peer.sh" --dry-run >/dev/null
"${REPO_DIR}/linux/setup-syslog-hub.sh" --dry-run >/dev/null
"${REPO_DIR}/linux/setup-ssh-tunnel.sh" help >/dev/null
echo "[OK] All fritshield-net validations passed."
