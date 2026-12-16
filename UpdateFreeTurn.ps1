param([string]$Source)
$ErrorActionPreference = 'Stop'
$env:PSModulePath = "$PSHOME\Modules;$env:PSModulePath"
if ([string]::IsNullOrWhiteSpace($Source)) {
    Add-Type -AssemblyName System.Windows.Forms
    $picker = New-Object System.Windows.Forms.OpenFileDialog
    $picker.Title = 'Chon turn-credentials.json tai tu rstream'
    $picker.Filter = 'JSON (*.json)|*.json'
    if ($picker.ShowDialog() -ne 'OK') { return }
    $Source = $picker.FileName
}
$file = Get-Item -LiteralPath $Source
if ($file.Length -gt 16384 -or $file.Extension -ne '.json') { throw 'Tep TURN khong hop le.' }
try {
    $data = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
} catch { throw 'Khong doc duoc JSON. Hay tai lai tep tu rstream.' }
if ($data.username -cnotmatch '^[a-z]\d+:([0-9]{10}):[!-~]+$' -or [string]::IsNullOrWhiteSpace($data.credential)) {
    throw 'Thieu thong tin TURN hop le.'
}
$end = [DateTimeOffset]::FromUnixTimeSeconds([long]$Matches[1])
if ($end -le [DateTimeOffset]::Now.AddSeconds(30)) { throw 'Tep TURN da het han.' }
$urls = @($data.urls | Where-Object { $_ -cmatch '^(turn:[a-z0-9-]+\.c\.rstream\.io:3478\?transport=(udp|tcp)|turns:[a-z0-9-]+\.c\.rstream\.io:5349\?transport=tcp)$' })
if (!$urls.Count) { throw 'Khong tim thay may chu rstream tuong thich.' }
$dir = Join-Path $PSScriptRoot '.run'
New-Item -ItemType Directory -Path $dir -Force | Out-Null
$target = Join-Path $dir 'rstream-turn.json'
$tmp = Join-Path $dir ([guid]::NewGuid().ToString() + '.tmp')
$json = @{urls=$urls; username=$data.username; credential=$data.credential} | ConvertTo-Json -Compress
[IO.File]::WriteAllText($tmp, $json)
if (Test-Path -LiteralPath $target) {
    [IO.File]::Replace($tmp, $target, [System.Management.Automation.Language.NullString]::Value)
} else {
    [IO.File]::Move($tmp, $target)
}
Write-Host "Da cap nhat TURN thu nghiem. Het han luc $($end.ToLocalTime().ToString('HH:mm:ss dd/MM/yyyy'))."
Write-Host 'May chu se doc tep moi khi bat dau cuoc goi tiep theo. Khong can khoi dong lai.'
