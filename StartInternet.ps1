$ErrorActionPreference = 'Stop'
$env:PSModulePath = "$PSHOME\Modules;$env:PSModulePath"
Set-Location -LiteralPath $PSScriptRoot
$run = Join-Path $PSScriptRoot '.run'
New-Item -ItemType Directory -Path $run -Force | Out-Null
$jar = 'VideoCallServer\target\video-call-server-1.0.0.jar'
$invite = Join-Path $run 'KetNoi.txt'
$stopFile = Join-Path $run 'stop-internet'
$tunnelLog = Join-Path $run 'tunnel.log'
$origin = 'http://127.0.0.1:18080'
$tool = Join-Path $run 'cloudflared.exe'
try {
    $lock = [IO.File]::Open((Join-Path $run 'internet.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
} catch {
    # Only handle Windows sharing / lock violations. Preserve other I/O errors.
    $reason = $_.Exception.GetBaseException()
    if ($reason -isnot [IO.IOException] -or ($reason.HResult -band 65535) -notin 32, 33) {
        throw
    }
    if (Test-Path -LiteralPath $stopFile) {
        Write-Host 'Phien Internet dang dung. Hay doi vai giay roi mo lai.'
    } elseif (Test-Path -LiteralPath $invite) {
        Write-Host 'Video Call da co phien Internet. Khong can khoi dong lai.'
        Write-Host "Dia chi va ma truy cap nam trong $invite"
        Write-Host 'Ban co the dong cua so nay. Phien cu van duoc giu nguyen.'
    } else {
        Write-Host 'Mot phien khac dang khoi dong. Hay cho tep .run\KetNoi.txt xuat hien.'
    }
    # Return before the owner cleanup block. Never remove another session's files.
    return
}
$server = $null
$tunnel = $null
try {
    foreach ($file in @($invite, $stopFile)) {
        if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file }
    }
    if (!(Test-Path -LiteralPath $jar)) {
        $mvn = Join-Path $run 'apache-maven-3.9.11\bin\mvn.cmd'
        if (!(Test-Path -LiteralPath $mvn)) { $mvn = 'mvn.cmd' }
        & $mvn -B -ntp -f VideoCallServer\pom.xml package
        if ($LASTEXITCODE) { throw 'Maven build failed.' }
    }
    if (!(Test-Path -LiteralPath $tool)) {
        curl.exe -fsSL --retry 2 https://github.com/cloudflare/cloudflared/releases/download/2026.12.0/cloudflared-windows-amd64.exe -o $tool
        if ($LASTEXITCODE) { throw 'Cannot download cloudflared.' }
    }
    if ((Get-FileHash -LiteralPath $tool -Algorithm SHA256).Hash -ne 'd0e5ea55d46d0d28e5b55029f5a960b08751594634eb75e43652aeeb0082bcba') {
        throw 'Unexpected cloudflared version or checksum.'
    }
    $bytes = New-Object byte[] 12
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    $rng.GetBytes($bytes)
    $rng.Dispose()
    $code = [Convert]::ToBase64String($bytes).Replace('+','-').Replace('/','_')
    $env:VIDEO_CALL_CODE = $code
    $env:VIDEO_CALL_INTERNET = 'true'
    # This launcher uses local, free evaluation credentials only.
    $env:TURN_KEY_ID = $null
    $env:TURN_KEY_API_TOKEN = $null
    $env:VIDEO_CALL_FREE_TURN_FILE = Join-Path $run 'rstream-turn.json'
    # Use the actual JVM. Oracle's javapath launcher can exit leaving its child on port 18080.
    $java = (Get-Command java.exe).Source
    if ($java -like '*\Oracle\Java\javapath*\java.exe') {
        $jdk = Get-ChildItem "$env:ProgramFiles\Java\jdk-*\bin\java.exe" -File -ErrorAction SilentlyContinue |
            Where-Object { $_.VersionInfo.FileMajorPart -ge 21 } |
            Sort-Object { $_.VersionInfo.FileMajorPart } -Descending | Select-Object -First 1
        if ($jdk) { $java = $jdk.FullName }
    }
    $server = Start-Process -FilePath $java -ArgumentList "-jar $jar --server.address=127.0.0.1 --server.port=18080" -WorkingDirectory $PSScriptRoot -WindowStyle Hidden -PassThru -RedirectStandardOutput "$run\internet.log" -RedirectStandardError "$run\internet-error.log"
    $env:VIDEO_CALL_CODE = $null
    $env:VIDEO_CALL_FREE_TURN_FILE = $null
    $ready = $false
    for ($i = 0; $i -lt 60; $i++) {
        if ($server.HasExited) { break }
        Start-Sleep -Seconds 1
        try {
            $status = Invoke-RestMethod "$origin/api/status" -Headers @{Authorization="Bearer $code"} -TimeoutSec 2
            if ($status.service -eq 'VideoCallServer' -and $status.status -eq 'UP') { $ready = $true; break }
        } catch {}
    }
    if (!$ready) { throw 'Cannot start server. See .run\internet.log' }
    # Fail closed if the origin accepts requests without the code.
    $denied = $false
    try { Invoke-RestMethod "$origin/api/users" -TimeoutSec 3 | Out-Null }
    catch { $denied = $_.Exception.Response.StatusCode -eq 401 }
    if (!$denied -or $server.HasExited) { throw 'Access code check failed.' }
    $tunnel = Start-Process -FilePath $tool -ArgumentList "tunnel --no-autoupdate --protocol http2 --url $origin" -WorkingDirectory $PSScriptRoot -WindowStyle Hidden -PassThru -RedirectStandardError $tunnelLog -RedirectStandardOutput "$run\tunnel-out.log"
    $url = $null
    for ($i = 0; $i -lt 90; $i++) {
        if ($server.HasExited -or $tunnel.HasExited) { break }
        Start-Sleep -Seconds 1
        $log = Get-Content -LiteralPath $tunnelLog -Raw
        if ($log -match 'https://[a-z0-9-]+\.trycloudflare\.com') { $url = $Matches[0] }
        if ($url -and $log -match 'Registered tunnel connection') { break }
    }
    if (!$url -or $log -notmatch 'Registered tunnel connection') { throw 'Cannot connect. See .run\tunnel.log' }
    @("May chu: $url","Ma truy cap: $code","Dung chung hai gia tri tren. Moi nguoi dat ten khac nhau. Goi nhom can APK 1.1.0 tro len. Dung phien bang StopInternet.bat.") | Set-Content -LiteralPath $invite -Encoding UTF8
    Write-Host "May chu: $url"
    Write-Host "Ma truy cap nam trong $invite"
    Write-Host 'Giu cua so nay mo. Chay StopInternet.bat de dung.'
    while (!$server.HasExited -and !$tunnel.HasExited -and !(Test-Path -LiteralPath $stopFile)) {
        Start-Sleep -Seconds 2
    }
} finally {
    foreach ($process in @($tunnel, $server)) {
        if ($process -and !$process.HasExited) { $process.Kill(); $process.WaitForExit() }
    }
    if (Test-Path -LiteralPath $invite) { Remove-Item -LiteralPath $invite }
    $lock.Dispose()
}
