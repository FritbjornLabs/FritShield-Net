#!/usr/bin/env bash
# setup-wireguard-peer.sh — Generate a 0600 WireGuard wg0 config and optional UFW rule.
set -euo pipefail

WG_IFACE="${WG_IFACE:-wg0}"
WG_ADDR="${WG_ADDR:-10.88.0.1/24}"
WG_PORT="${WG_PORT:-51820}"
WG_DIR="/etc/wireguard"
DRY_RUN=false

for arg in "$@"; do
    case "$arg" in
        --dry-run) DRY_RUN=true ;;
        -h|--help)
            echo "Usage: $0 [--dry-run]"
            echo "Env: WG_IFACE, WG_ADDR, WG_PORT"
            exit 0
            ;;
    esac
done

if [ "$DRY_RUN" = true ]; then
    echo "[DRY-RUN] Would generate keys in ${WG_DIR} and write ${WG_DIR}/${WG_IFACE}.conf (${WG_ADDR}, UDP ${WG_PORT})."
    exit 0
fi

if [ "$(id -u)" -ne 0 ]; then
    echo "[ERROR] Must run as root (e.g., pkexec $0)." >&2
    exit 1
fi

umask 077
mkdir -p "${WG_DIR}"
PRIV_FILE="${WG_DIR}/${WG_IFACE}.key"
PUB_FILE="${WG_DIR}/${WG_IFACE}.pub"
CONF_FILE="${WG_DIR}/${WG_IFACE}.conf"

if [ ! -f "${PRIV_FILE}" ]; then
    wg genkey | tee "${PRIV_FILE}" | wg pubkey > "${PUB_FILE}"
    chmod 0600 "${PRIV_FILE}" "${PUB_FILE}"
fi

PRIV_KEY="$(cat "${PRIV_FILE}")"
if [ ! -f "${CONF_FILE}" ]; then
    cat > "${CONF_FILE}" <<EOF
[Interface]
Address = ${WG_ADDR}
ListenPort = ${WG_PORT}
PrivateKey = ${PRIV_KEY}

# Add [Peer] blocks below for Windows 10 / Linux clients:
# [Peer]
# PublicKey = <CLIENT_PUBLIC_KEY>
# AllowedIPs = 10.88.0.10/32
EOF
    chmod 0600 "${CONF_FILE}"
fi

if command -v ufw >/dev/null 2>&1; then
    ufw allow "${WG_PORT}/udp" >/dev/null || true
fi

echo "[OK] WireGuard ${WG_IFACE} ready (${CONF_FILE})."
echo "     Public Key: $(cat "${PUB_FILE}")"
echo "     Enable with: sudo systemctl enable --now wg-quick@${WG_IFACE}"
