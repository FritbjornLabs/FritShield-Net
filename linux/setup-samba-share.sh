#!/usr/bin/env bash
# setup-samba-share.sh — Configure hardened SMBv3-only encrypted Samba share + LAN/VPN UFW rules.
set -euo pipefail

SHARE_NAME="${SHARE_NAME:-fritshield-share}"
SHARE_PATH="${SHARE_PATH:-/srv/fritshield-share}"
SHARE_USER="${SHARE_USER:-${SUDO_USER:-$USER}}"
LAN_SUBNET="${LAN_SUBNET:-192.168.1.0/24}"
VPN_SUBNET="${VPN_SUBNET:-100.64.0.0/10}"
WG_SUBNET="${WG_SUBNET:-10.88.0.0/24}"
DRY_RUN=false

for arg in "$@"; do
    case "$arg" in
        --dry-run) DRY_RUN=true ;;
        -h|--help)
            echo "Usage: $0 [--dry-run]"
            echo "Env: SHARE_NAME, SHARE_PATH, SHARE_USER, LAN_SUBNET, VPN_SUBNET, WG_SUBNET"
            exit 0
            ;;
    esac
done

echo "[*] Target share: [${SHARE_NAME}] -> ${SHARE_PATH} (user: ${SHARE_USER})"
echo "[*] Allowed subnets: ${LAN_SUBNET}, ${VPN_SUBNET}, ${WG_SUBNET}"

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
   hosts allow = 127.0.0.1 ${LAN_SUBNET} ${VPN_SUBNET} ${WG_SUBNET}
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
    for net in "${LAN_SUBNET}" "${VPN_SUBNET}" "${WG_SUBNET}"; do
        ufw allow from "${net}" to any port 445 proto tcp >/dev/null || true
    done
fi

systemctl enable --now smbd
systemctl restart smbd
echo "[OK] Hardened SMBv3 share '${SHARE_NAME}' active."
echo "     If '${SHARE_USER}' has no Samba password yet, run: sudo smbpasswd -a ${SHARE_USER}"
