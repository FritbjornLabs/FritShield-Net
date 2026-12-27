#!/usr/bin/env bash
# setup-syslog-hub.sh — Configure rsyslog central collector for LAN/VPN Linux & Windows 10 logs.
set -euo pipefail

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
SYSLOG_PORT="${SYSLOG_PORT:-5514}"
LOG_DIR="/var/log/fritshield-net"
DRY_RUN=false

for arg in "$@"; do
    case "$arg" in
        --dry-run) DRY_RUN=true ;;
        -h|--help)
            echo "Usage: $0 [--dry-run]"
            exit 0
            ;;
    esac
done

if [ "$DRY_RUN" = true ]; then
    echo "[DRY-RUN] Would configure rsyslog UDP/TCP receiver on port ${SYSLOG_PORT} writing to ${LOG_DIR} with UFW scoped to ${LAN_SUBNET}${EXTRA_SUBNETS:+ ${EXTRA_SUBNETS}}."
    exit 0
fi

if [ "$(id -u)" -ne 0 ]; then
    echo "[ERROR] Must run as root (e.g., pkexec $0)." >&2
    exit 1
fi

mkdir -p "${LOG_DIR}"
chown syslog:adm "${LOG_DIR}" 2>/dev/null || true
chmod 0750 "${LOG_DIR}"

cat > /etc/rsyslog.d/40-fritshield-hub.conf <<EOF
module(load="imudp")
input(type="imudp" port="${SYSLOG_PORT}")

module(load="imtcp")
input(type="imtcp" port="${SYSLOG_PORT}")

template(name="FritShieldRemote" type="string" string="${LOG_DIR}/%HOSTNAME%/%PROGRAMNAME%.log")
if (\$fromhost-ip != "127.0.0.1") then {
    action(type="omfile" dynaFile="FritShieldRemote" fileCreateMode="0640")
    stop
}
EOF

rsyslogd -N1
if command -v ufw >/dev/null 2>&1; then
    for net in ${LAN_SUBNET} ${EXTRA_SUBNETS}; do
        if [ -n "${net}" ]; then
            ufw allow from "${net}" to any port "${SYSLOG_PORT}" proto udp >/dev/null || true
            ufw allow from "${net}" to any port "${SYSLOG_PORT}" proto tcp >/dev/null || true
        fi
    done
fi

systemctl restart rsyslog
echo "[OK] Rsyslog hub listening on port ${SYSLOG_PORT} -> ${LOG_DIR}"
