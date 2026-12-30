$ErrorActionPreference = "Stop"

$webRoot = Split-Path -Parent $PSScriptRoot
$certificatePath = Join-Path $webRoot "certs\red-light-runner-ca.cer"

if (-not (Test-Path -LiteralPath $certificatePath)) {
    throw "未找到 CA 证书。请先运行 .\start.ps1 或 .\scripts\setup-cert.ps1。"
}

$certificate = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2($certificatePath)
$store = New-Object System.Security.Cryptography.X509Certificates.X509Store(
    "Root",
    [System.Security.Cryptography.X509Certificates.StoreLocation]::CurrentUser
)
$store.Open([System.Security.Cryptography.X509Certificates.OpenFlags]::ReadWrite)
try {
    $existing = $store.Certificates | Where-Object { $_.Thumbprint -eq $certificate.Thumbprint }
    if (-not $existing) {
        $store.Add($certificate)
        Write-Host "已将本地 CA 加入当前 Windows 用户受信任根证书。" -ForegroundColor Green
    } else {
        Write-Host "本地 CA 已在当前 Windows 用户受信任根证书中。" -ForegroundColor DarkGray
    }
    Write-Host "SHA-256：$($certificate.Thumbprint)"
} finally {
    $store.Close()
    $certificate.Dispose()
}

Write-Host "如果浏览器仍提示证书警告，请完全关闭并重新打开浏览器。"
