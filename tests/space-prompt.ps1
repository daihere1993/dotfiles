# Run in a fresh powershell.exe -NoProfile process.
$ErrorActionPreference = 'Stop'
$dir = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'))
$env:DF_PROJECTS = $PWD.Path
$env:DF_PANE_PATH = Join-Path $dir 'pane'
$env:DF_TAB_PATH = Join-Path $dir 'tab'
function global:prompt { 'original>' }
. "$PSScriptRoot/../platforms/windows/space-prompt.ps1"
if ((prompt) -ne 'original>' -or $global:DotfilesLastPath) { throw 'Failed write broke prompt' }
[void][IO.Directory]::CreateDirectory($dir)
try {
    foreach ($pass in 1,2) {
        $global:DotfilesLastPath = $null
        if ((prompt) -ne 'original>') { throw 'Unexpected prompt' }
        foreach ($path in $env:DF_PANE_PATH,$env:DF_TAB_PATH) {
            if ([IO.File]::ReadAllText($path) -ne $PWD.Path) { throw 'Directory not saved' }
        }
    }
    if ([IO.Directory]::GetFiles($dir).Length -ne 2) { throw 'Temporary files left behind' }
    [IO.File]::Delete($env:DF_TAB_PATH)
    $scriptPath = (Resolve-Path "$PSScriptRoot/../platforms/windows/space-prompt.ps1").Path
    $jobs = 1..6 | ForEach-Object {
        Start-Job -ArgumentList $dir,$scriptPath,$_ -ScriptBlock {
            param($dir,$scriptPath,$index)
            $ErrorActionPreference = 'Stop'
            $env:DF_PROJECTS = $dir
            $env:DF_PANE_PATH = "$dir/pane$index"
            $env:DF_TAB_PATH = "$dir/tab"
            function global:prompt { 'ok>' }
            . $scriptPath
            [IO.File]::WriteAllText("$dir/ready$index",'')
            $limit = [datetime]::UtcNow.AddSeconds(20)
            while ([IO.Directory]::GetFiles($dir,'ready*').Length -lt 6) {
                if ([datetime]::UtcNow -gt $limit) { throw 'Concurrent startup timed out' }
                Start-Sleep -Milliseconds 10
            }
            foreach ($iteration in 1..50) {
                $global:DotfilesLastPath = $null
                if ((prompt) -ne 'ok>' -or !$global:DotfilesLastPath) { throw 'Concurrent save failed' }
            }
        }
    }
    $jobs | Wait-Job | Receive-Job
    if ([IO.File]::ReadAllText("$dir/tab") -ne $dir) { throw 'Invalid shared Tab state' }
} finally {
    if ($jobs) { $jobs | Remove-Job -Force }
    foreach ($index in 1..6) {
        [IO.File]::Delete("$dir/ready$index")
        [IO.File]::Delete("$dir/pane$index")
    }
    [IO.File]::Delete($env:DF_PANE_PATH)
    [IO.File]::Delete($env:DF_TAB_PATH)
    [IO.Directory]::Delete($dir)
}
'PowerShell prompt checks passed'
