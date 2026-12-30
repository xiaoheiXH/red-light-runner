[CmdletBinding()]
param(
    [switch]$Force
)

$ErrorActionPreference = "Stop"

$webRoot = Split-Path -Parent $PSScriptRoot
$projectRoot = Split-Path -Parent $webRoot
$certRoot = Join-Path $webRoot "certs"
$godotCertificateRoot = Join-Path $projectRoot "certificates"
$caKeyPath = Join-Path $certRoot "red-light-runner-ca-key.pem"
$caCertPath = Join-Path $certRoot "red-light-runner-ca.pem"
$caDerPath = Join-Path $certRoot "red-light-runner-ca.cer"
$serverKeyPath = Join-Path $certRoot "server-key.pem"
$serverCertPath = Join-Path $certRoot "server-cert.pem"
$serverCsrPath = Join-Path $certRoot "server.csr"
$extensionPath = Join-Path $certRoot "server-ext.cnf"

function Find-OpenSsl {
    $command = Get-Command openssl.exe -ErrorAction SilentlyContinue
    if ($command) {
        return $command.Source
    }

    $candidates = @(
        "C:\Program Files\Git\usr\bin\openssl.exe",
        "C:\Program Files\Git\mingw64\bin\openssl.exe",
        "C:\Program Files\OpenSSL-Win64\bin\openssl.exe"
    )
    foreach ($candidate in $candidates) {
        if (Test-Path -LiteralPath $candidate) {
            return $candidate
        }
    }

    throw "未找到 OpenSSL。请安装 Git for Windows，或安装 OpenSSL 后重试。"
}

function Invoke-OpenSsl {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Executable,
        [Parameter(Mandatory = $true)]
        [string[]]$Arguments
    )

    & $Executable @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "OpenSSL 命令失败，退出码：$LASTEXITCODE"
    }
}

function Get-LocalCertificateIps {
    $addresses = New-Object System.Collections.Generic.List[string]
    $configurations = Get-NetIPConfiguration -ErrorAction SilentlyContinue |
        Where-Object {
            $_.IPv4DefaultGateway -ne $null -and
            $_.IPv4Address -ne $null -and
            $_.InterfaceAlias -notmatch "Radmin|VPN|vEthernet|Virtual|VMware|VirtualBox|Loopback|Bluetooth|蓝牙"
        }

    foreach ($configuration in $configurations) {
        foreach ($address in $configuration.IPv4Address) {
            if (
                $address.IPAddress -and
                $address.IPAddress -notmatch "^(127\.|169\.254\.)" -and
                -not $addresses.Contains($address.IPAddress)
            ) {
                $addresses.Add($address.IPAddress)
            }
        }
    }

    return @($addresses)
}

$openSsl = Find-OpenSsl
$localIps = @(Get-LocalCertificateIps)
New-Item -ItemType Directory -Path $certRoot -Force | Out-Null
New-Item -ItemType Directory -Path $godotCertificateRoot -Force | Out-Null

if ($Force) {
    @($caKeyPath, $caCertPath, $caDerPath, $serverKeyPath, $serverCertPath, $serverCsrPath, $extensionPath) |
        ForEach-Object {
            if (Test-Path -LiteralPath $_) {
                Remove-Item -LiteralPath $_ -Force
            }
        }
}

if (-not (Test-Path -LiteralPath $caKeyPath) -or -not (Test-Path -LiteralPath $caCertPath)) {
    Write-Host "正在创建一二三木头人本地 CA..." -ForegroundColor Cyan
    Invoke-OpenSsl -Executable $openSsl -Arguments @(
        "req", "-x509", "-newkey", "rsa:2048", "-sha256", "-nodes", "-days", "3650",
        "-keyout", $caKeyPath,
        "-out", $caCertPath,
        "-subj", "/CN=Red Light Runner Local CA/O=Red Light Runner/OU=Local Development",
        "-addext", "basicConstraints=critical,CA:TRUE,pathlen:0",
        "-addext", "keyUsage=critical,keyCertSign,cRLSign",
        "-addext", "subjectKeyIdentifier=hash"
    )
} else {
    Write-Host "复用已有本地 CA；已信任它的手机无需重复安装。" -ForegroundColor DarkGray
}

$needsServerCertificate = $true
if (Test-Path -LiteralPath $serverCertPath) {
    & $openSsl x509 -in $serverCertPath -checkend 86400 -noout 2>$null | Out-Null
    $needsServerCertificate = $LASTEXITCODE -ne 0

    if (-not $needsServerCertificate) {
        $certificateText = (& $openSsl x509 -in $serverCertPath -noout -text 2>$null) -join "`n"
        foreach ($ip in $localIps) {
            if ($certificateText -notmatch [regex]::Escape("IP Address:$ip")) {
                $needsServerCertificate = $true
                break
            }
        }
    }
}

if ($needsServerCertificate) {
    Write-Host "正在为当前局域网地址签发服务器证书..." -ForegroundColor Cyan
    $sanEntries = @("DNS:localhost", "IP:127.0.0.1")
    foreach ($ip in $localIps) {
        $sanEntries += "IP:$ip"
    }

    $extensionContent = @(
        "basicConstraints=critical,CA:FALSE",
        "keyUsage=critical,digitalSignature,keyEncipherment",
        "extendedKeyUsage=serverAuth",
        ("subjectAltName=" + ($sanEntries -join ",")),
        "subjectKeyIdentifier=hash",
        "authorityKeyIdentifier=keyid,issuer"
    ) -join "`n"
    Set-Content -LiteralPath $extensionPath -Value $extensionContent -Encoding Ascii

    Invoke-OpenSsl -Executable $openSsl -Arguments @(
        "req", "-new", "-newkey", "rsa:2048", "-nodes",
        "-keyout", $serverKeyPath,
        "-out", $serverCsrPath,
        "-subj", "/CN=Red Light Runner LAN Server/O=Red Light Runner/OU=Local Development"
    )

    Invoke-OpenSsl -Executable $openSsl -Arguments @(
        "x509", "-req",
        "-in", $serverCsrPath,
        "-CA", $caCertPath,
        "-CAkey", $caKeyPath,
        "-CAcreateserial",
        "-out", $serverCertPath,
        "-days", "825",
        "-sha256",
        "-extfile", $extensionPath
    )

    Remove-Item -LiteralPath $serverCsrPath, $extensionPath -Force -ErrorAction SilentlyContinue
}

Invoke-OpenSsl -Executable $openSsl -Arguments @(
    "x509",
    "-in", $caCertPath,
    "-outform", "der",
    "-out", $caDerPath
)

Copy-Item -LiteralPath $caCertPath -Destination (
    Join-Path $godotCertificateRoot "red-light-runner-ca.pem"
) -Force
Copy-Item -LiteralPath $caCertPath -Destination (
    Join-Path $certRoot "red-light-runner-ca.crt"
) -Force

$fingerprint = (& $openSsl x509 -in $caCertPath -noout -fingerprint -sha256) -join ""
Write-Host ""
Write-Host "证书准备完成。" -ForegroundColor Green
Write-Host "手机 CA 文件：$caDerPath"
Write-Host "Godot CA 文件：$(Join-Path $godotCertificateRoot 'red-light-runner-ca.pem')"
Write-Host $fingerprint
if ($localIps.Count -gt 0) {
    Write-Host "服务器证书覆盖地址：$($localIps -join ', ')"
} else {
    Write-Warning "未找到活动 WLAN IPv4，目前只覆盖 localhost。手机无法连接，请先连接 Wi-Fi。"
}
Write-Host ""
