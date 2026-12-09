# FritShield Net (`fritshield-net`)

Unified **Linux + Windows 10 Local Network, Tunneling, VPN & Security Layer** for the FritShield suite (`FritShield AI` + `FritShield HUD`).

## Network Topology (LAN + Overlay VPN)

- **Physical LAN**: `192.168.1.0/24` (or your local router subnet; supports dynamic DHCP via mDNS `.local` & Tailscale MagicDNS)
- **Overlay VPN / Mesh**:
  - **Tailscale**: `100.64.0.0/10` (`tailscale0`) for zero-config encrypted access across Linux & Windows 10 nodes
  - **WireGuard**: `10.88.0.0/24` (`wg0`, UDP `51820`) for self-hosted site-to-site or road-warrior tunneling
- **Security Hub (Linux Host)**:
  - Runs **FritShield AI** (`sentinel-healer.service`), **FritShield HUD** (`127.0.0.1:8787`), **Samba SMBv3** encrypted file server, **OpenSSH** tunnel bastion, and **Rsyslog** central collector.

## Safety & Non-Interference Guarantees

- **Zero Router Modification**: `fritshield-net` never uses UPnP, NAT-PMP, SNMP, or router admin APIs, and never alters router DHCP/DNS/port-forwarding settings.
- **No Wider-Internet Blocking**:
  - Firewall rules only add *inbound* `Allow` rules scoped to LAN (`192.168.1.0/24` / your `LAN_SUBNET`) and VPN (`100.64.0.0/10`, `10.88.0.0/24`) subnets; outbound internet traffic and default routes are never blocked or altered.
  - WireGuard configs use **split-tunneling** (`10.88.0.0/24`), never `0.0.0.0/0` full-tunnel overrides.
  - Dynamic DHCP is supported natively via **Tailscale MagicDNS** and **mDNS (`.local`)**.

## Repository Layout

- `inventory/hosts.example.yml` — Example static DHCP & VPN IP inventory for Linux & Windows 10 nodes
- `linux/setup-samba-share.sh` — Hardened SMBv3 encrypted Samba share + UFW rules scoped to LAN/VPN
- `linux/setup-wireguard-peer.sh` — WireGuard (`wg0`) keygen & config generator (`0600`)
- `linux/setup-ssh-tunnel.sh` — SSH bastion hardening + local/SOCKS5 tunnel helper (`-L` / `-D`)
- `linux/setup-syslog-hub.sh` — Central `rsyslog` collector for Linux & Windows 10 security logs
- `windows10/harden-and-join-lan.ps1` — PowerShell script to harden Windows 10 firewall (LAN/VPN-scoped RDP/WinRM/SMB), enforce SMBv3 signing/encryption, disable SMBv1, and verify Defender/Tailscale
- `tests/validate_repo.sh` — Syntax & static safety check (`bash -n`, permissions, no hardcoded secrets)

## Planned FritShield HUD Integration

- **Network & VPN Panel**: Live status for `tailscale0`, `wg0`, active SSH tunnels, SMB sessions (`smbstatus`), and LAN/VPN peer reachability via `/api/v1/network/tunnels`.
- **One-Click Tunnel & VPN Actions**: Allowlisted Command Deck actions in `sentinel-console` to inspect peers, start/stop WireGuard (`pkexec`), and launch SSH port-forwards.
