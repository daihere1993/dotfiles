$distribution = 'Ubuntu-24.04'
$previous = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
$installed = ((wsl.exe --list --quiet 2>$null) -replace "\x00","") -contains $distribution
$ErrorActionPreference = $previous
if (!$apply) {
    if (!$installed) { Write-Output "WSL optional: $distribution missing or restart pending"; return }
    if ($mode -eq 'Check') {
        $probe = Get-Content -Raw -LiteralPath "$Root/platforms/wsl/ready.sh"
        wsl.exe -d $distribution --exec /bin/sh -c $probe
        if ($LASTEXITCODE) { throw 'WSL Space routing missing. Run rebuild --only wsl' }
        wsl.exe -d $distribution --exec /usr/bin/zsh -ilc 'command -v starship && command -v git'
        if ($LASTEXITCODE) { throw 'WSL Zsh check failed' }
    }
    return
}
if (!$installed) {
    wsl.exe --install -d $distribution --no-launch
    if ($LASTEXITCODE) { throw 'Finish WSL installation and restart Windows, then retry rebuild --only wsl' }
}
$user = wsl.exe -d $distribution --exec id -un
if ($LASTEXITCODE -or !$user -or $user -eq 'root') { throw 'Start Ubuntu-24.04, complete regular user setup, then retry' }
$linuxRoot = wsl.exe -d $distribution --exec wslpath -u $Root | Select-Object -Last 1
if ($LASTEXITCODE -or !$linuxRoot) { throw 'Complete Ubuntu user setup, then retry' }
wsl.exe -d $distribution --exec bash "$linuxRoot/platforms/wsl/bootstrap.sh"
if ($LASTEXITCODE) { throw 'WSL setup failed' }
