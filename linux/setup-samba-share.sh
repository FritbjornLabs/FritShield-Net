#!/usr/bin/env bash
# setup-samba-share.sh — Configure hardened SMBv3-only encrypted Samba share + LAN/VPN UFW rules.
set -euo pipefail

SHARE_NAME="${SHARE_NAME:-fritshield-share}"
SHARE_PATH="${SHARE_PATH:-/srv/fritshield-share}"
SHARE_USER="${SHARE_USER:-${SUDO_USER:-$USER}}"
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
DRY_RUN=false

for arg in "$@"; do
    case "$arg" in
        --dry-run) DRY_RUN=true ;;
        -h|--help)
            echo "Usage: $0 [--dry-run]"
            echo "Env: SHARE_NAME, SHARE_PATH, SHARE_USER, LAN_SUBNET, EXTRA_SUBNETS"
            exit 0
            ;;
    esac
done

echo "[*] Target share: [${SHARE_NAME}] -> ${SHARE_PATH} (user: ${SHARE_USER})"
echo "[*] Allowed subnets: ${LAN_SUBNET}${EXTRA_SUBNETS:+ ${EXTRA_SUBNETS}}"

if [ "$DRY_RUN" = true ]; then
    echo "[DRY-RUN] Would create ${SHARE_PATH}, write /etc/samba/smb.conf.d/fritshield.conf, and allow SMB via UFW for LAN/VPN."
    exit 0
fi

if [ "$(id -u)" -ne 0 ]; then
    echo "[ERROR] Must run as root (e.g., pkexec $0)." >&2
    exit 1
fi

mkdir -p "${SHARE_PATH}" /etc/samba/smb.conf.d
chown "${SHARE_USER}:${SHARE_USER}" "${SHARE_PATH}"
chmod 2770 "${SHARE_PATH}"

CONF_DROPIN="/etc/samba/smb.conf.d/fritshield.conf"
cat > "${CONF_DROPIN}" <<EOF
[global]
   server min protocol = SMB3
   smb encrypt = required
   server signing = mandatory
   hosts allow = 127.0.0.1 ${LAN_SUBNET}${EXTRA_SUBNETS:+ ${EXTRA_SUBNETS}}
   hosts deny = 0.0.0.0/0
   map to guest = Never

[${SHARE_NAME}]
   path = ${SHARE_PATH}
   browseable = yes
   read only = no
   valid users = ${SHARE_USER}
   create mask = 0660
   directory mask = 0770
EOF

if ! grep -q "include = ${CONF_DROPIN}" /etc/samba/smb.conf 2>/dev/null; then
    printf "\ninclude = %s\n" "${CONF_DROPIN}" >> /etc/samba/smb.conf
fi

testparm -s >/dev/null
if command -v ufw >/dev/null 2>&1; then
    for net in ${LAN_SUBNET} ${EXTRA_SUBNETS}; do
        [ -n "${net}" ] && ufw allow from "${net}" to any port 445 proto tcp >/dev/null || true
    done
fi

systemctl enable --now smbd
systemctl restart smbd
echo "[OK] Hardened SMBv3 share '${SHARE_NAME}' active."
echo "     If '${SHARE_USER}' has no Samba password yet, run: sudo smbpasswd -a ${SHARE_USER}"
