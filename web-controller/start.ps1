[CmdletBinding()]
param([switch]$PrepareOnly)

$ErrorActionPreference = "Stop"
Set-Location -LiteralPath $PSScriptRoot

if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
    throw "未找到 Node.js。请安装 Node.js 20 或更高版本。"
}

$nodeVersion = (& node --version).Trim()
Write-Host "Node.js $nodeVersion" -ForegroundColor DarkGray

function Test-LanFirewallRule {
    param(
        [Parameter(Mandatory = $true)]
        [string]$DisplayName,
        [Parameter(Mandatory = $true)]
        [string]$ExpectedPort
    )

    $rule = Get-NetFirewallRule -DisplayName $DisplayName -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if (-not $rule -or $rule.Enabled -ne "True" -or $rule.Direction -ne "Inbound" -or $rule.Action -ne "Allow") {
        return $false
    }

    $portFilter = $rule | Get-NetFirewallPortFilter
    return @($portFilter.LocalPort) -contains $ExpectedPort
}

$requiredFirewallRules = @(
    @{ Name = "Red Light Runner LAN HTTPS"; Port = "3444" },
    @{ Name = "Red Light Runner Certificate Setup"; Port = "3081" }
)
$missingFirewallRules = @(
    $requiredFirewallRules | Where-Object {
        -not (Test-LanFirewallRule -DisplayName $_.Name -ExpectedPort $_.Port)
    }
)

if ($missingFirewallRules.Count -gt 0) {
    Write-Host "检测到手机端口尚未放行，正在请求 Windows 管理员权限..." -ForegroundColor Yellow
    $firewallScript = Join-Path $PSScriptRoot "scripts\setup-firewall.ps1"
    try {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        $isAdministrator = $principal.IsInRole(
            [Security.Principal.WindowsBuiltInRole]::Administrator
        )
        if ($isAdministrator) {
            & powershell -NoProfile -ExecutionPolicy Bypass -File $firewallScript
            if ($LASTEXITCODE -ne 0) {
                throw "防火墙脚本执行失败。"
            }
        } else {
            $firewallProcess = Start-Process `
                -FilePath "powershell.exe" `
                -Verb RunAs `
                -ArgumentList @(
                    "-NoProfile",
                    "-ExecutionPolicy",
                    "Bypass",
                    "-File",
                    ('"' + $firewallScript + '"')
                ) `
                -Wait `
                -PassThru
            if ($firewallProcess.ExitCode -ne 0) {
                throw "管理员防火墙脚本执行失败。"
            }
        }
    } catch {
        Write-Warning "未能自动放行手机端口：$($_.Exception.Message)"
        Write-Warning "如手机无法打开链接，请以管理员身份运行 npm run firewall。"
    }

    $remainingRules = @(
        $requiredFirewallRules | Where-Object {
            -not (Test-LanFirewallRule -DisplayName $_.Name -ExpectedPort $_.Port)
        }
    )
    if ($remainingRules.Count -eq 0) {
        Write-Host "手机检测端口 3444/3081 已对本地子网放行。" -ForegroundColor Green
    }
}

if (-not (Test-Path -LiteralPath (Join-Path $PSScriptRoot "node_modules\ws"))) {
    Write-Host "首次启动，正在安装 Web 服务依赖..." -ForegroundColor Cyan
    & npm.cmd ci --no-audit --no-fund
    if ($LASTEXITCODE -ne 0) {
        throw "npm ci 失败。"
    }
}

& powershell -NoProfile -ExecutionPolicy Bypass -File (
    Join-Path $PSScriptRoot "scripts\setup-cert.ps1"
)
if ($LASTEXITCODE -ne 0) {
    throw "证书准备失败。"
}

Write-Host ""
Write-Host "若 Windows 浏览器提示本地证书不受信任，可运行：" -ForegroundColor Yellow
Write-Host "  npm run trust" -ForegroundColor Yellow
Write-Host "若手机无法访问，请以管理员身份运行：" -ForegroundColor Yellow
Write-Host "  npm run firewall" -ForegroundColor Yellow
Write-Host ""

if (-not $PrepareOnly) { & node server.mjs }
