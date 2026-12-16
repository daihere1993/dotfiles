# Prepare the local session before attaching the interactive client.
param([string]$Session)
$ErrorActionPreference = 'Stop'
$selector = @()
if ($Session) {
    if ($Session -notmatch '^[a-zA-Z0-9_-]+$') { throw 'Invalid session name' }
    $selector = @('--session', $Session)
}
$mutex = New-Object Threading.Mutex($false, 'Local\DotfilesHerdrSpaces')
try {
    try { $held = $mutex.WaitOne(15000) } catch [Threading.AbandonedMutexException] { $held = $true }
    if (!$held) { throw 'Timed out preparing Herdr' }
    $ErrorActionPreference = 'Continue'
    $list = herdr.exe @selector workspace list 2>$null
    if ($LASTEXITCODE) {
        Start-Process herdr.exe -ArgumentList ($selector + 'server') -WindowStyle Hidden
        for ($i=0; $i -lt 50; $i++) {
            Start-Sleep -Milliseconds 100
            $list = herdr.exe @selector workspace list 2>$null
            if (!$LASTEXITCODE) { break }
        }
    }
    $ErrorActionPreference = 'Stop'
    if ($LASTEXITCODE) { throw 'Herdr server unavailable' }
    $result = ($list | ConvertFrom-Json).result
    if ($result.type -ne 'workspace_list') { throw 'Unexpected workspace response' }
    foreach ($label in 'Git Bash','WSL','PowerShell') {
        if ($result.workspaces.label -ccontains $label) { continue }
        herdr.exe @selector workspace create --label $label --no-focus | Out-Null
        if ($LASTEXITCODE) { throw "Cannot create $label" }
    }
} finally {
    if ($held) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}
