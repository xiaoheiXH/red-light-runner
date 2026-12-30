[CmdletBinding()]
param(
    [int]$HttpsPort = 3444,
    [int]$SetupHttpPort = 3081
)

$ErrorActionPreference = "Stop"

$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($identity)
$isAdministrator = $principal.IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator
)

if (-not $isAdministrator) {
    throw "需要管理员权限。请右键打开 PowerShell，然后运行此脚本。"
}

$rules = @(
    @{
        Name = "Red Light Runner LAN HTTPS"
        Port = $HttpsPort
        Description = "一二三木头人手机 HTTPS 与 WSS 通道，仅限本地子网。"
    },
    @{
        Name = "Red Light Runner Certificate Setup"
        Port = $SetupHttpPort
        Description = "一二三木头人手机证书引导页，仅限本地子网。"
    }
)

foreach ($rule in $rules) {
    $existing = Get-NetFirewallRule -DisplayName $rule.Name -ErrorAction SilentlyContinue
    if ($existing) {
        Set-NetFirewallRule -DisplayName $rule.Name -Enabled True -Action Allow
        Write-Host "已更新防火墙规则：$($rule.Name)" -ForegroundColor DarkGray
    } else {
        New-NetFirewallRule `
            -DisplayName $rule.Name `
            -Description $rule.Description `
            -Direction Inbound `
            -Action Allow `
            -Protocol TCP `
            -LocalPort $rule.Port `
            -RemoteAddress LocalSubnet `
            -Profile Any | Out-Null
        Write-Host "已创建防火墙规则：$($rule.Name) / TCP $($rule.Port)" -ForegroundColor Green
    }
}

Write-Host "完成。放行范围仅为本地子网，不向公网开放。" -ForegroundColor Green
