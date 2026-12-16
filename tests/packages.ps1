$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
. (Join-Path $root 'platforms/windows/files.ps1')
. (Join-Path $root 'platforms/windows/packages.ps1')
$list = Get-Content -LiteralPath (Join-Path $root 'shared/packages.json') -Raw | ConvertFrom-Json
if ($list | Group-Object name | Where-Object Count -gt 1) { throw 'Duplicate package' }
foreach ($item in $list) {
    if (!$item.mac -or !$item.name) { throw 'Missing package name' }
    if ($item.url -and ($item.hash -notmatch '^[a-f0-9]{64}$' -or $item.url -notlike 'https://github.com/*')) { throw 'Unpinned archive' }
}
& {
    $fixture = Join-Path ([IO.Path]::GetTempPath()) "package test $([guid]::NewGuid())"
    $local = $env:LOCALAPPDATA
    $oldPath = $env:Path
    try {
        $env:LOCALAPPDATA = $fixture
        [void][IO.Directory]::CreateDirectory("$fixture/shared")
        Copy-Item "$env:windir/System32/where.exe" "$fixture/session-only-test.exe"
        $env:Path = "$fixture;$oldPath"
        '[{"name":"session-only-test","required":true}]' | Set-Content "$fixture/shared/packages.json"
        $result = Sync-PackageSet Check $fixture
        if ($result.Status -ne 'Missing' -or $result.Detail -notlike 'Session PATH only:*') { throw 'transient PATH' }

        function Add-ToolPath($Bin) {
            if ($failPath) { throw 'simulated PATH failure' }
            if (!(Test-Path "$Bin/$name.exe")) { throw 'invalid tool path' }
        }
        function curl.exe {
            if ($offline) { throw 'unexpected download' }
            [IO.File]::WriteAllText($args[-2],'abc')
            $global:LASTEXITCODE = 0
        }
        function tar.exe {
            $out = $args[-1]
            if ($name -eq 'blesh') {
                if ($args -notcontains '--strip-components=1') { throw 'Missing archive prefix removal' }
                [void][IO.Directory]::CreateDirectory("$out/lib")
                [IO.File]::WriteAllText("$out/ble.sh",'test')
                if (!$partial) { [IO.File]::WriteAllText("$out/lib/core-complete.sh",'test') }
                $global:LASTEXITCODE = 0
                return
            }
            if ($name -eq 'herdr') {
                [void][IO.Directory]::CreateDirectory("$out/conpty")
                [IO.File]::WriteAllText("$out/THIRD-PARTY-NOTICES",'notice')
            } else {
                [void][IO.Directory]::CreateDirectory("$out/nvim-win64/share/nvim/runtime")
                $out = "$out/nvim-win64/bin"
                [void][IO.Directory]::CreateDirectory($out)
            }
            if (!$partial) { [IO.File]::WriteAllText("$out/$name.exe",'test') }
            $global:LASTEXITCODE = 0
        }
        foreach ($name in 'herdr','nvim','blesh') {
            $dest = "$fixture/Programs/dotfiles-$name"
            [void][IO.Directory]::CreateDirectory("$dest/nvim-win64")
            [IO.File]::WriteAllText("$dest/original",'keep')
            $pkg = @{name=$name;url='https://example.invalid/a.zip';hash='ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad'}
            $offline = $false
            $partial = $true
            try { Install-ToolArchive $pkg; throw 'accepted incomplete archive' }
            catch { if ($_.Exception.Message -notlike 'Missing archive entry:*') { throw } }
            if ((Get-Text "$dest/original") -ne 'keep') { throw 'lost original' }
            $partial = $false
            $failPath = $true
            if ($name -eq 'blesh') {
                Install-ToolArchive $pkg
                if (!(Get-ToolLocation $pkg)) { throw 'Missing ble.sh' }
                ConvertTo-Json -InputObject @($pkg) | Set-Content "$fixture/shared/packages.json"
                $module = "$dest/lib/core-complete.sh"
                Remove-Item -LiteralPath $module
                $check = Sync-PackageSet Check $fixture
                $apply = Sync-PackageSet Apply $fixture
                if ($check.Status -ne 'Missing' -or $apply.Status -ne 'OK' -or ![IO.File]::Exists($module)) {
                    throw "Incomplete ble.sh installation: Check=$($check.Status), Apply=$($apply.Status), restored=$([IO.File]::Exists($module)), detail=$($apply.Detail)"
                }
            } else {
                try { Install-ToolArchive $pkg; throw 'ignored PATH error' }
                catch { if ($_.Exception.Message -ne 'simulated PATH failure') { throw } }
                $failPath = $false
            }
            $offline = $true
            Install-ToolArchive $pkg
            $backup = Get-Item "$dest.backup-*/original"
            if ((Get-Text $backup.FullName) -ne 'keep') { throw 'missing backup' }
        }
    } finally {
        $env:LOCALAPPDATA = $local
        $env:Path = $oldPath
        if ((Split-Path $fixture -Parent) -eq [IO.Path]::GetTempPath().TrimEnd('\') -and
            (Split-Path $fixture -Leaf) -like 'package test *') {
            Remove-Item -LiteralPath $fixture -Recurse -Force
        }
    }
}
function Get-ToolLocation($Package) { return $null }
function Install-ToolArchive { throw 'Unexpected archive install' }
function winget.exe { throw 'Unexpected WinGet call' }
$before = $env:Path
foreach ($mode in 'Check','Preview') {
    $items = @(Sync-PackageSet -Root $root -Mode $mode)
    if ($items.Count -ne $list.Count -or ($items | Where-Object Status -notin 'Missing','Unsupported')) { throw 'Unexpected probe status' }
    if ($env:Path -ne $before) { throw 'PATH leaked' }
}
