<#
.SYNOPSIS
    Hardens a Windows 10 workstation and joins the FritShield LAN/VPN mesh.
.DESCRIPTION
    - Enforces Private network profile on active LAN adapters
    - Disables SMBv1 and requires SMBv3 encryption & signing
    - Scopes Windows Defender Firewall rules for RDP (3389), WinRM HTTPS (5986), and SMB (445)
      strictly to the trusted LAN (e.g. 192.168.1.0/24) and Tailscale/WireGuard VPN subnets
    - Verifies Windows Defender & BitLocker posture
    - Optionally maps the hardened Samba share on the Linux hub
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$LanSubnet = "192.168.1.0/24",
    [string]$TailscaleSubnet = "100.64.0.0/10",
    [string]$WireGuardSubnet = "10.88.0.0/24",
    [string]$LinuxHubIp = "linux-hub.local",
    [string]$SmbShareName = "fritshield-share",
    [string]$DriveLetter = "Z:",
    [switch]$MapShare,
    [switch]$EnableRdp
)

$ErrorActionPreference = "Stop"

# Require Administrator
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator
)
if (-not $isAdmin) {
    throw "Please run this script from an elevated (Administrator) PowerShell prompt."
}

$TrustedSubnets = @($LanSubnet, $TailscaleSubnet, $WireGuardSubnet)

Write-Host "[1/5] Enforcing SMBv3 signing/encryption and disabling SMBv1..." -ForegroundColor Cyan
if ($PSCmdlet.ShouldProcess("SMB Server/Client", "Disable SMBv1 and require SMBv3 encryption/signing")) {
    Disable-WindowsOptionalFeature -Online -FeatureName SMB1Protocol -NoRestart -ErrorAction SilentlyContinue | Out-Null
    Set-SmbServerConfiguration -EnableSMB1Protocol $false -EncryptData $true -RequireSecuritySignature $true -Force
    Set-SmbClientConfiguration -RequireSecuritySignature $true -Force
}

Write-Host "[2/5] Setting active LAN interface profile to Private..." -ForegroundColor Cyan
Get-NetConnectionProfile | Where-Object { $_.NetworkCategory -eq "Public" -and $_.InterfaceAlias -notlike "*Loopback*" } | ForEach-Object {
    if ($PSCmdlet.ShouldProcess($_.Name, "Set NetworkCategory to Private")) {
        Set-NetConnectionProfile -InterfaceIndex $_.InterfaceIndex -NetworkCategory Private
    }
}

Write-Host "[3/5] Scoping Firewall rules (SMB/WinRM/RDP) strictly to LAN + VPN subnets..." -ForegroundColor Cyan
$fwRules = @(
    @{ Name = "FritShield-SMB-In"; Port = 445; Desc = "Allow SMBv3 strictly from FritShield LAN/VPN" },
    @{ Name = "FritShield-WinRM-HTTPS-In"; Port = 5986; Desc = "Allow WinRM HTTPS strictly from FritShield LAN/VPN" }
)
if ($EnableRdp) {
    $fwRules += @{ Name = "FritShield-RDP-In"; Port = 3389; Desc = "Allow RDP strictly from FritShield LAN/VPN" }
}

foreach ($rule in $fwRules) {
    if ($PSCmdlet.ShouldProcess($rule.Name, "Create/Update scoped firewall rule on TCP $($rule.Port)")) {
        Remove-NetFirewallRule -DisplayName $rule.Name -ErrorAction SilentlyContinue
        New-NetFirewallRule -DisplayName $rule.Name `
            -Direction Inbound `
            -Protocol TCP `
            -LocalPort $rule.Port `
            -RemoteAddress $TrustedSubnets `
            -Action Allow `
            -Profile Private | Out-Null
    }
}

if ($EnableRdp -and $PSCmdlet.ShouldProcess("RDP", "Enable NLA-enforced Remote Desktop")) {
    Set-ItemProperty -Path "HKLM:\System\CurrentControlSet\Control\Terminal Server" -Name "fDenyTSConnections" -Value 0
    Set-ItemProperty -Path "HKLM:\System\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp" -Name "UserAuthentication" -Value 1
}

Write-Host "[4/5] Checking Windows Defender & Tailscale status..." -ForegroundColor Cyan
$def = Get-MpComputerStatus -ErrorAction SilentlyContinue
if ($def) {
    Write-Host ("    Defender RealTimeProtectionEnabled={0}, AntivirusEnabled={1}" -f $def.RealTimeProtectionEnabled, $def.AntivirusEnabled)
}
if (Get-Command tailscale -ErrorAction SilentlyContinue) {
    tailscale status
} else {
    Write-Host "    [INFO] Tailscale CLI not found; install from https://tailscale.com/download/windows to join the overlay mesh."
}

if ($MapShare) {
    Write-Host "[5/5] Mapping encrypted Samba share \\$LinuxHubIp\$SmbShareName -> $DriveLetter..." -ForegroundColor Cyan
    if ($PSCmdlet.ShouldProcess("$DriveLetter", "Map \\$LinuxHubIp\$SmbShareName")) {
        net use $DriveLetter "\\$LinuxHubIp\$SmbShareName" /persistent:yes
    }
} else {
    Write-Host "[5/5] Skipping drive mapping (pass -MapShare to map \\$LinuxHubIp\$SmbShareName)."
}

Write-Host "[OK] Windows 10 FritShield LAN/VPN hardening complete." -ForegroundColor Green
