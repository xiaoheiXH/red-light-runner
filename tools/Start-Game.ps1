[CmdletBinding()]
param([switch]$CheckOnly)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$web = Join-Path $root 'web-controller'
$engine = $env:GODOT_BIN
if (-not $engine) {
    $engine = (Get-Command godot.exe -ErrorAction SilentlyContinue).Source
}
if (-not $engine -or -not (Test-Path -LiteralPath $engine -PathType Leaf)) {
    throw '找不到 Godot 4。请把 godot.exe 加入 PATH，或用环境变量 GODOT_BIN 指定程序的完整路径。'
}

function Test-RunnerService {
    & node (Join-Path $web 'scripts\check-local.mjs') 2>$null
    return ($LASTEXITCODE -eq 0)
}

$service = $null
$lock = [Threading.Mutex]::new($false, 'Local\RedLightRunner-Development')
if (-not $lock.WaitOne(0)) {
    $existing = Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension($engine)) -ErrorAction SilentlyContinue |
        Where-Object { $_.MainWindowTitle -like '*一二三木头人*' } | Select-Object -First 1
    if ($existing) { (New-Object -ComObject WScript.Shell).AppActivate($existing.Id) | Out-Null }
    Write-Host '游戏已启动或正在准备中。'
    exit 0
}

try {
    Write-Host '正在准备手机连接和证书…'
    & (Join-Path $web 'start.ps1') -PrepareOnly
    if (-not (Test-RunnerService)) {
        $listeners = Get-NetTCPConnection -State Listen -LocalPort 3081,3444 -ErrorAction SilentlyContinue
        if ($listeners) { throw '手机服务端口正在使用，证书或服务不匹配。请关闭原来的手机服务后再启动。' }
        $service = Start-Process -FilePath (Get-Command node.exe).Source -ArgumentList 'server.mjs' -WorkingDirectory $web -WindowStyle Hidden -PassThru
        $ready = $false
        for ($n = 0; $n -lt 20; $n++) {
            Start-Sleep -Milliseconds 200
            if ($service.HasExited) { break }
            if (Test-RunnerService) { $ready = $true; break }
        }
        if (-not $ready) { throw '未能启动手机服务，请检查网络、证书以及端口 3081 和 3444。' }
    }
    Write-Host 'HTTP、HTTPS 和手机连接服务已就绪。' -ForegroundColor Green
    if (-not $CheckOnly) {
        Set-Location -LiteralPath $root
        if (-not (Test-Path -LiteralPath (Join-Path $root '.godot\imported'))) {
            $import = Start-Process -FilePath $engine -ArgumentList '--headless --path . --import' -WorkingDirectory $root -WindowStyle Hidden -PassThru -Wait
            if ($import.ExitCode -ne 0) { throw 'Godot 首次导入资源失败。' }
        }
        Write-Host '正在进入游戏，关闭游戏后会自动清理本次启动的手机服务。'
        $game = Start-Process -FilePath $engine -ArgumentList '--path .' -WorkingDirectory $root -PassThru
        $game.WaitForExit()
        if ($game.ExitCode -ne 0) { throw "Godot 已退出，错误代码 $($game.ExitCode)。" }
    }
} finally {
    if ($service -and -not $service.HasExited) { $service.Kill(); $service.WaitForExit() }
    $lock.ReleaseMutex()
    $lock.Dispose()
}
