#!/usr/bin/env bash
# setup-ssh-tunnel.sh — Hardened sshd drop-in + local/SOCKS5 SSH tunnel helper.
set -euo pipefail

MODE="${1:-help}"
_detect_lan_subnet() {
    ip -4 -o addr show scope global 2>/dev/null | awk '{print $4; exit}' | python3 -c 'import ipaddress, sys; s=sys.stdin.read().strip(); print(str(ipaddress.ip_network(s, strict=False)) if s else "")' 2>/dev/null || true
}
DETECTED_LAN="$(_detect_lan_subnet)"
LAN_SUBNET="${LAN_SUBNET:-${DETECTED_LAN:-}}"
if [ -z "$LAN_SUBNET" ]; then
    echo "ERROR: Could not auto-detect LAN_SUBNET. Set LAN_SUBNET (e.g. LAN_SUBNET=192.0.2.0/24) and re-run." >&2
    exit 1
fi
EXTRA_SUBNETS="${EXTRA_SUBNETS:-}"

case "${MODE}" in
    harden-sshd)
        if [ "$(id -u)" -ne 0 ]; then
            echo "[ERROR] harden-sshd must run as root (e.g., pkexec $0 harden-sshd)." >&2
            exit 1
        fi
        mkdir -p /etc/ssh/sshd_config.d
        cat > /etc/ssh/sshd_config.d/90-fritshield-net.conf <<'EOF'
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no
PubkeyAuthentication yes
X11Forwarding no
AllowTcpForwarding local
EOF
        chmod 0644 /etc/ssh/sshd_config.d/90-fritshield-net.conf
        sshd -t
        if command -v ufw >/dev/null 2>&1; then
            for net in ${LAN_SUBNET} ${EXTRA_SUBNETS}; do
                [ -n "${net}" ] && ufw allow from "${net}" to any port 22 proto tcp >/dev/null || true
            done
        fi
        systemctl reload ssh || systemctl reload sshd
        echo "[OK] Hardened sshd drop-in installed and reloaded."
        ;;
    tunnel)
        # Example: ./setup-ssh-tunnel.sh tunnel user@linux-node02.local 13389 127.0.0.1:3389
        TARGET="${2:?Target user@host required}"
        LOCAL_PORT="${3:?Local port required}"
        REMOTE_DEST="${4:?Remote host:port required}"
        echo "[*] Starting encrypted local tunnel 127.0.0.1:${LOCAL_PORT} -> ${REMOTE_DEST} via ${TARGET}"
        exec ssh -N -o ExitOnForwardFailure=yes -o ServerAliveInterval=30 -L "127.0.0.1:${LOCAL_PORT}:${REMOTE_DEST}" "${TARGET}"
        ;;
    socks)
        TARGET="${2:?Target user@host required}"
        SOCKS_PORT="${3:-1080}"
        echo "[*] Starting SOCKS5 tunnel on 127.0.0.1:${SOCKS_PORT} via ${TARGET}"
        exec ssh -N -o ExitOnForwardFailure=yes -o ServerAliveInterval=30 -D "127.0.0.1:${SOCKS_PORT}" "${TARGET}"
        ;;
    *)
        echo "Usage:"
        echo "  $0 harden-sshd                                  # Harden sshd (pubkey-only) + UFW LAN/VPN"
        echo "  $0 tunnel <user@host> <local_port> <dst:port>   # Encrypted local port-forward"
        echo "  $0 socks <user@host> [socks_port]               # Encrypted local SOCKS5 proxy"
        ;;
esac
