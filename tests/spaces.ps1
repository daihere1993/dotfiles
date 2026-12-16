# Live integration test after deploying Windows and WSL dotfiles.
$ErrorActionPreference = 'Stop'
$name = 'space-test-' + [guid]::NewGuid().ToString('N')
function Start-TestSpaces {
    & "$PSScriptRoot/../platforms/windows/spaces.ps1" -Session $name
    $spaces = (herdr.exe --session $name workspace list | ConvertFrom-Json).result.workspaces
    if (($spaces.label -join ',') -ne 'Git Bash,WSL,PowerShell') { throw 'Unexpected Spaces' }
}
function Assert-Pane($id,$pattern) {
    for ($i=0; $i -lt 75; $i++) {
        $screen = herdr.exe --session $name pane read $id | Out-String
        if ($screen -match $pattern) { return }
        Start-Sleep -Milliseconds 200
    }
    throw "Unexpected output in $id $screen"
}
function Invoke-TestPane($id,$command) {
    herdr.exe --session $name pane run $id $command | Out-Null
    if ($LASTEXITCODE) { throw "Command failed in $id" }
}
function Stop-TestSpaces {
    herdr.exe --session $name server stop | Out-Null
    Start-Sleep -Seconds 1
}
try {
    Start-TestSpaces
    Start-TestSpaces
    foreach ($label in 'two','three') {
        herdr.exe --session $name tab create --workspace w1 --label $label | Out-Null
    }
    $paths = @{ 'w1:p1'='/usr/bin'; 'w1:p2'='/etc'; 'w1:p3'='/usr'; 'w2:p1'='/tmp' }
    foreach ($id in $paths.Keys) {
        Assert-Pane $id '\u276f'
        Invoke-TestPane $id ("cd " + $paths[$id] + '; pwd')
        Assert-Pane $id ("(?m)^" + $paths[$id] + "\s*$")
    }
    Assert-Pane 'w3:p1' 'PS .+>'
    Invoke-TestPane 'w3:p1' 'cd C:\Windows'
    Assert-Pane 'w3:p1' 'PS C:\\Windows>'
    herdr.exe --session $name tab rename w1:t2 renamed | Out-Null
    herdr.exe --session $name pane split w1:p2 --direction right | Out-Null
    Assert-Pane 'w1:p4' '\u276f'
    Invoke-TestPane 'w1:p4' 'pwd'
    Assert-Pane 'w1:p4' '(?m)^/etc\s*$'
    Stop-TestSpaces
    Start-TestSpaces
    $tabs = (herdr.exe --session $name tab list --workspace w1 | ConvertFrom-Json).result.tabs
    if ($tabs.Count -ne 3 -or $tabs[1].label -ne 'renamed') { throw 'Tabs not restored' }
    foreach ($id in $paths.Keys) {
        Assert-Pane $id '\u276f'
        Invoke-TestPane $id 'pwd'
        Assert-Pane $id ("(?m)^" + $paths[$id] + "\s*$")
    }
    Assert-Pane 'w3:p1' 'PS C:\\Windows>'
    'Space routing and restart passed'
} finally {
    Stop-TestSpaces
    herdr.exe session delete $name
    $state = Join-Path $HOME ".local/state/dotfiles/herdr/$name"
    if (Test-Path -LiteralPath $state) {
        Get-ChildItem -LiteralPath $state -Recurse -File | Where-Object Name -Match '^w\d+-[pt]\d+$' | Remove-Item
    }
    wsl.exe -d Ubuntu-24.04 --exec sh -c 'cd "$HOME/.local/state/dotfiles/herdr/$1" && rm -f w2-p1 w2-t1 && rmdir "$HOME/.local/state/dotfiles/herdr/$1"' sh $name
}
