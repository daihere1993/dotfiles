# Windows PowerShell 5.1+, intentionally use positional CLI parsing for GNU flags.
$ErrorActionPreference = 'Stop'
if ($env:OS -ne 'Windows_NT') { throw 'Windows required' }
$Root = (Resolve-Path "$PSScriptRoot/../..").Path
. "$PSScriptRoot/files.ps1"
$action = $args[0]
if ($action -notin 'bootstrap','rebuild','doctor') { throw 'Expected bootstrap, rebuild or doctor' }
$mode = if ($action -eq 'doctor') { 'Check' } else { 'Apply' }
$modules = 'packages','shell','git','wezterm','nvim','herdr','agents','clash','wsl'
$only = $null
$skipUpdates = $false
$isolated = $false
$launch = $false
for ($i=1; $i -lt $args.Count; $i++) {
    switch ($args[$i]) {
        '--only' { $only = $args[++$i]; if ($only -notin $modules) { throw "Choose: $modules" } }
        '--check' { $mode = 'Check' }
        '--dry-run' { $mode = 'Preview' }
        '--skip-agent-updates' { $skipUpdates = $true }
        '--verbose' { $VerbosePreference = 'Continue' }
        '--launch' { $launch = $true }
        '--repo' {
            $Root = (Resolve-Path -LiteralPath $args[++$i]).Path
            $isolated = $true
        }
        default { throw "Unknown option: $($args[$i])" }
    }
}
$apply = $mode -eq 'Apply'
if ($launch -and (!$isolated -or !$apply -or $only)) { throw '--launch requires a full isolated --repo preview' }
$stamp = [guid]::NewGuid().ToString('N')
$base = $HOME
$appLocal = $env:LOCALAPPDATA
$script:roaming = $env:APPDATA
if ($isolated) {
    $base = Join-Path ([IO.Path]::GetTempPath()) "dotfiles-$stamp"
    $appLocal = "$base/AppData/Local"
    $script:roaming = "$base/AppData/Roaming"
    Write-Output "Isolated preview: $base (no global installs or registration)"
}
$state = "$base/.config/dotfiles"
$localConfig = Get-Text "$state/local.json" | ConvertFrom-Json
$config = "$Root/home/config"
Write-Verbose "Root=$Root Home=$base Mode=$mode Isolated=$isolated"
foreach ($file in 'wezterm/wezterm.lua','starship.toml','aliases.sh','git.inc','herdr/config.toml','nvim/init.lua','codex/glm-models.json') {
    if (![IO.File]::Exists("$config/$file")) { throw "Missing $config/$file" }
}
if (![IO.File]::Exists("$Root/ai-agent/AGENTS.md")) { throw 'Missing agent rules' }
$changes = 0
$failed = 0
$optional = 0
function Add-Change($Name) {
    $script:changes++
    Write-Output "[$mode] $Name"
}
function Sync-Shell {
    Sync-File "$state/local.json" '{}' -Seed
    Sync-File "$state/root" $Root
    $port = [int]$localConfig.ProxyPort
    if ($port -lt 0 -or $port -gt 65535) { throw 'Invalid proxy port' }
    $portSetting = if ($null -ne $localConfig.ProxyPort) { "export DOTFILES_PROXY_PORT=$port" }
    Sync-File "$state/init.sh" @"
export DOTFILES_ROOT="`$(cygpath -u "`$(cat "`$HOME/.config/dotfiles/root")")"
$portSetting
source "`$DOTFILES_ROOT/platforms/windows/bash.sh"
"@
    if ($isolated) {
        Sync-File "$base/.bashrc" @'
export HOME="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
export HISTFILE="$HOME/.bash_history" XDG_CACHE_HOME="$HOME/.cache"
export CODEX_HOME="$HOME/.codex" DOTFILES_ISOLATED=1
source "$HOME/.config/dotfiles/init.sh"
'@
        return
    }
    Sync-Include "$base/.bashrc" '[[ ! -r ~/.config/dotfiles/init.sh ]] || source ~/.config/dotfiles/init.sh'
    $login = '.bash_profile','.bash_login','.profile' | Where-Object { Test-Path "$base/$_" } | Select-Object -First 1
    if (!$login) { $login = '.bash_profile' }
    if ((Get-Text "$base/$login") -notmatch '(?m)^\s*(?:source|\.)\s+.*\.bashrc') {
        Sync-Include "$base/$login" '[[ ! -r ~/.bashrc ]] || source ~/.bashrc'
    }
    $bin = Join-Path $base '.local\bin'
    foreach ($cmd in 'rebuild','bootstrap','doctor') {
        Sync-File "$bin/$cmd.cmd" "@echo off`r`npowershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File `"$Root\platforms\windows\main.ps1`" $cmd %*`r`n"
    }
    $path = [Environment]::GetEnvironmentVariable('Path','User')
    if ($bin -notin ($path -split ';')) {
        Add-Change "User PATH + $bin"
        if ($apply) { [Environment]::SetEnvironmentVariable('Path',("$path;".TrimStart(';')+$bin),'User') }
    }
}
function Sync-Git {
    Sync-File "$state/git.inc" ("[include]`n    path = `"" + $config.Replace('\','/') + "/git.inc`"`n")
    $git = Get-Text "$base/.gitconfig"
    if (!$git.Contains('path = ~/.config/dotfiles/git.inc')) { $git = "[include]`n    path = ~/.config/dotfiles/git.inc`n" + $git }
    if (!$git.Contains('path = ~/.config/git/local.inc')) { $git += "`n[include]`n    path = ~/.config/git/local.inc`n" }
    Sync-File "$base/.gitconfig" $git
    $ssh = Get-Text "$base/.ssh/config"
    if ($ssh -notmatch '(?im)^\s*Include\s+~/.ssh/config\.local\s*$') {
        $ssh = "Include ~/.ssh/config.local`n" + $ssh
    }
    if ($ssh -notmatch '(?im)^\s*Host\s+[^\r\n]*\bgithub\.com\b') {
        $ssh += "`nHost github.com`n    HostName ssh.github.com`n    Port 443`n    User git`n"
    }
    Sync-File "$base/.ssh/config" $ssh
    Sync-File "$appLocal/lazygit/config.yml" "gui:`n  nerdFontsVersion: '3'`n" -Seed
}
function Sync-Wezterm {
    $work = if ($localConfig.WorkDir) { $localConfig.WorkDir } else { Split-Path $Root -Parent }
    $file = "$config/wezterm/wezterm.lua".Replace('\','/')
    $cwd = ([string]$work).Replace('\','/')
    if ($cwd.Contains(']==]') -or $file.Contains(']==]')) { throw 'Invalid Lua path' }
    Sync-File "$base/.wezterm.lua" @"
local wezterm = require 'wezterm'
wezterm.add_to_config_reload_watch_list([==[$file]==])
local config = dofile([==[$file]==])
local cwd = [==[$cwd]==]
if not os.getenv('DOTFILES_WORKDIR') and pcall(wezterm.read_dir, cwd) then config.default_cwd = cwd end
return config
"@
    if ($isolated -and $apply) { Write-Output "Preview config: $base/.wezterm.lua" }
}
function Get-GitBash {
    $gitHome = Split-Path (Split-Path (Get-Command git.exe).Source)
    foreach ($path in $env:DOTFILES_GIT_BASH,"$gitHome/bin/bash.exe","$env:ProgramFiles/Git/bin/bash.exe","$env:LOCALAPPDATA/Programs/Git/bin/bash.exe") {
        if ($path -and [IO.File]::Exists($path)) { return [IO.Path]::GetFullPath($path) }
    }
    throw 'Git Bash unavailable. Set DOTFILES_GIT_BASH to the full path of bash.exe.'
}
function Sync-Herdr {
    $template = Get-Text "$config/herdr/config.toml"
    $bash = (Get-GitBash).Replace('\','/') | ConvertTo-Json -Compress
    $terminal = "[terminal]`ndefault_shell = $bash`nshell_mode = `"login`""
    Sync-File "$roaming/herdr/config.toml" ($template.TrimEnd() + "`n`n$terminal`n")
}
function Sync-Editor {
    $dir = "$appLocal/nvim"
    Sync-Directory "$dir/lua" (Join-Path $Root 'home\config\nvim\lua')
    $init = "$config/nvim/init.lua".Replace('\','/')
    if ($init.Contains(']==]')) { throw 'Invalid Lua path' }
    Sync-File "$dir/init.lua" "dofile([==[$init]==])`n"
    Sync-File "$dir/nvim-pack-lock.json" (Get-Text "$config/nvim/nvim-pack-lock.json") -Seed
}
function Sync-ToolSet {
    . "$PSScriptRoot/packages.ps1"
    $results = @(Sync-PackageSet -Mode $mode -Root $Root -SkipAgentUpdates:$skipUpdates)
    foreach ($r in $results) {
        Write-Output "$($r.Name) $($r.Status) $($r.Detail)"
        if ($r.Status -ne 'OK' -and $r.Required -and $mode -ne 'Preview') { $script:failed++ }
        if ($r.Status -ne 'OK' -and !$r.Required) { $script:optional++ }
    }
}
$mutex = New-Object Threading.Mutex($false,'Local\DotfilesRebuild')
$held = $false
try {
    if ($apply -and !$isolated) {
        try { $held = $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $held = $true }
        if (!$held) { throw 'Another rebuild is running' }
    }
    foreach ($module in $modules) {
        if ($module -eq 'wsl' -and ($isolated -or (!$only -and $action -ne 'doctor'))) { continue }
        if ($only -and $module -ne $only) { continue }
        if ($isolated -and $module -in 'packages','clash') { Write-Output "Skipped $module in isolation"; continue }
        Write-Output "== $module =="
        try {
            switch ($module) {
                packages { Sync-ToolSet }
                shell { Sync-Shell }
                git { Sync-Git }
                wezterm { Sync-Wezterm }
                nvim { Sync-Editor }
                wsl { & "$PSScriptRoot/wsl.ps1" }
                herdr {
                    Sync-Herdr
                    if ($action -eq 'doctor' -and !$isolated) {
                        Get-Command jq.exe,herdr.exe -ErrorAction Stop | ForEach-Object { Write-Output $_.Source }
                        if (!(Test-Path "$Root/platforms/windows/space.sh")) { throw 'Missing Space router' }
                    }
                }
                agents { Sync-AgentConfig }
                clash {
                    $original = $env:Path
                    try {
                        $env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')
                        . "$PSScriptRoot/clash.ps1"
                        Sync-Clash
                    } finally { $env:Path = $original }
                }
            }
        } catch {
            $failed++
            Write-Warning "$module $($_.Exception.Message) $($_.InvocationInfo.PositionMessage)"
        }
    }
} finally {
    if ($held) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}
Write-Output "$mode changes=$changes failures=$failed optionalIssues=$optional"
if ($failed) { exit 1 }
if ($launch) {
    $bash = Get-GitBash
    $preview = @{
        DOTFILES_ISOLATED = '1'; DOTFILES_GIT_BASH = $bash; DOTFILES_WORKDIR = $base
        HOME = $base; USERPROFILE = $base; LOCALAPPDATA = $appLocal; APPDATA = $roaming
        CODEX_HOME = "$base/.codex"; XDG_CONFIG_HOME = $appLocal
        XDG_DATA_HOME = $appLocal; XDG_STATE_HOME = "$base/.state"; XDG_CACHE_HOME = "$base/.cache"
    }
    $saved = @{}
    try {
        foreach ($key in $preview.Keys) {
            $saved[$key] = [Environment]::GetEnvironmentVariable($key)
            [Environment]::SetEnvironmentVariable($key,$preview[$key])
        }
        & wezterm.exe --config-file "$base/.wezterm.lua" start --always-new-process --cwd $base -- $bash --noprofile --rcfile "$base/.bashrc" -i
        exit $LASTEXITCODE
    } finally {
        foreach ($key in $saved.Keys) { [Environment]::SetEnvironmentVariable($key,$saved[$key]) }
    }
}
if ($mode -eq 'Check' -and $changes) { exit 2 }
exit 0
