function Get-ArchiveDigest($Path) {
    $sha = [Security.Cryptography.SHA256]::Create()
    $stream = [IO.File]::OpenRead($Path)
    try { [BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-','') }
    finally { $stream.Dispose(); $sha.Dispose() }
}

function Add-ToolPath($Bin) {
    $old = [Environment]::GetEnvironmentVariable('Path','User')
    if (($old -split ';') -notcontains $Bin) {
        [Environment]::SetEnvironmentVariable('Path',("$old".TrimEnd(';') + ';' + $Bin + ';'),'User')
    }
}
function Get-MissingArchiveEntry($Directory, $Name) {
    $parts = switch ($Name) {
        'blesh' { 'ble.sh','lib/core-complete.sh' }
        'herdr' { 'conpty','THIRD-PARTY-NOTICES','herdr.exe' }
        'nvim'  { 'nvim-win64/bin/nvim.exe','nvim-win64/share/nvim/runtime' }
        default { throw "Unsupported archive: $Name" }
    }
    foreach ($part in $parts) {
        $type = if ($Name -eq 'blesh') { 'Leaf' } else { 'Any' }
        if (!(Test-Path -LiteralPath "$Directory/$part" -PathType $type)) { return $part }
    }
}

function Test-BleshInstallation($Directory, $Hash) {
    return (Get-Text "$Directory/.dotfiles-sha256") -eq $Hash -and !(Get-MissingArchiveEntry $Directory 'blesh')
}

function Install-ToolArchive($Package) {
    $stage = $null
    if (!$Package.font) {
        $name = $Package.name
        if ($name -notin 'herdr','nvim','blesh') { throw "Unsupported archive: $name" }
        $dest = Join-Path $env:LOCALAPPDATA "Programs\dotfiles-$name"
        $relative = if ($name -eq 'nvim') { 'nvim-win64\bin' } else { '' }
        $bin = if ($relative) { Join-Path $dest $relative } else { $dest }
        $entry = if ($name -eq 'blesh') { 'ble.sh' } else { "$name.exe" }
        Assert-SafeParent "$bin/$entry"
        if ($name -eq 'blesh') {
            if (Test-BleshInstallation $dest $Package.hash) { return }
        } elseif ((Get-Text "$dest/.dotfiles-sha256") -eq $Package.hash -and
            [IO.File]::Exists("$bin/$entry")) {
            Add-ToolPath $bin
            return
        }
    }
    $tempDir = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
    $null = New-Item -ItemType Directory $tempDir -ErrorAction Stop
    try {
        $file = Join-Path $tempDir ([IO.Path]::GetFileName($Package.url))
        & curl.exe -fSsL --max-time 120 --retry 1 -o $file $Package.url
        if ($LASTEXITCODE -or (Get-ArchiveDigest $file) -ne $Package.hash) { throw "Download or checksum failed: $file" }
        $extract = $tempDir
        if (!$Package.font) {
            $stage = "$dest.stage-$([guid]::NewGuid())"
            [void][IO.Directory]::CreateDirectory($stage)
            $extract = $stage
        }
        if ($Package.name -eq 'blesh') {
            & tar.exe xf $file --strip-components=1 -C $extract
        } else {
            & tar.exe xf $file -C $extract
        }
        if ($LASTEXITCODE) { throw 'Extraction failed' }
        if ($Package.font) {
            $folder = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Fonts'
            $key = 'HKCU:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts'
            $null = New-Item -Type Directory -Force $folder
            if (!(Test-Path $key)) { $null = New-Item $key }
            foreach ($item in Get-ChildItem $tempDir -Filter "$($Package.font)-*.ttf") {
                $target = Join-Path $folder $item.Name
                if (!(Test-Path $target)) { [IO.File]::Copy($item.FullName,$target) }
                if ((Get-ArchiveDigest $item.FullName) -ne (Get-ArchiveDigest $target)) { throw "Font conflict: $target" }
                $style = $item.BaseName.Split('-')[-1]
                $label = "$($Package.name) $style (TrueType)"
                $previous = (Get-Item $key).GetValue($label)
                if ($previous -and $previous -ne $target) { throw "Font conflict: $label" }
                Set-ItemProperty -LiteralPath $key -Name $label -Value $target
            }
        } else {
            $missing = Get-MissingArchiveEntry $stage $name
            if ($missing) { throw "Missing archive entry: $missing" }
            [IO.File]::WriteAllText("$stage/.dotfiles-sha256",$Package.hash)
            $backup = $null
            if ([IO.Directory]::Exists($dest)) {
                $backup = "$dest.backup-$([guid]::NewGuid())"
                [IO.Directory]::Move($dest,$backup)
                Write-Warning "Backup $backup"
            }
            try { [IO.Directory]::Move($stage,$dest) }
            catch {
                if ($backup) { [IO.Directory]::Move($backup,$dest) }
                throw
            }
            if ($name -ne 'blesh') { Add-ToolPath $bin }
        }
    } finally {
        if ($stage -and [IO.Directory]::Exists($stage)) {
            [IO.Directory]::Delete($stage,$true)
        }
        Remove-Item -LiteralPath $tempDir -Recurse -Force
    }
}
function Get-ToolLocation($Package) {
    if ($Package.name -eq 'blesh') {
        $dir = Join-Path $env:LOCALAPPDATA 'Programs\dotfiles-blesh'
        if (Test-BleshInstallation $dir $Package.hash) {
            return "$dir/ble.sh"
        }
        return
    }
    if ($Package.font) {
        foreach ($scope in 'HKCU:', 'HKLM:') {
            $key = Get-Item "$scope\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts" -ErrorAction SilentlyContinue
            if (!$key) { continue }
            foreach ($name in $key.GetValueNames()) {
                if ($name -notlike "$($Package.name) *" -or $name -notmatch ('^' + [regex]::Escape($Package.name) + ' (Regular )?\(TrueType\)$')) { continue }
                $file = $key.GetValue($name)
                if (![IO.Path]::IsPathRooted($file)) { $file = Join-Path "$env:windir\Fonts" $file }
                if (Test-Path -LiteralPath $file) { return $file }
            }
        }
        return
    }
    if ($Package.pip) {
        $python = Get-ToolLocation ([pscustomobject]@{name='python'})
        if ($python) {
            $probe = if ($Package.pip -eq 'pynvim') { 'import pynvim' } else { 'import yaml' }
            & $python -B -P -c $probe 2>$null
            if (!$LASTEXITCODE) { return $python }
        }
        return
    }
    $location = Get-Command $Package.name -CommandType Application -All -ErrorAction SilentlyContinue |
        Where-Object { $_.Source -notmatch '\\.cache\\codex-runtimes\\|\\WindowsApps\\python.exe$|\\OpenAI\\Codex\\bin\\' } |
        Select-Object -First 1 -ExpandProperty Source
    if ($location) { return $location }
    if ($Package.name -eq 'unzip') {
        $git = Get-Command git.exe -ErrorAction SilentlyContinue
        if ($git) {
            $unzip = Join-Path (Split-Path (Split-Path $git.Source)) 'usr\bin\unzip.exe'
            if (Test-Path $unzip) { return $unzip }
        }
    }
}

function Sync-PackageSet {
    param([ValidateSet('Apply','Check','Preview')]$Mode='Check',[Parameter(Mandatory)]$Root,[switch]$SkipAgentUpdates)
    Set-StrictMode -Off
    $originalPath = $env:Path
    $ErrorActionPreference = 'Stop'
    $PSNativeCommandUseErrorActionPreference = $false
    try {
        $manifest = Get-Content -LiteralPath (Join-Path $Root 'shared/packages.json') -Raw | ConvertFrom-Json
        foreach ($p in $manifest) {
            $status = 'OK'
            $detail = ''
            try {
                $env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')
                $file = Get-ToolLocation $p
                if ($p.unsupported) { $status='Unsupported'; $detail='No configured Windows provider' }
                elseif (!$file -and $Mode -ne 'Apply') {
                    $status='Missing'
                    $detail="$($p.id)$($p.url)$($p.pip)$($p.npm)$($p.via)"
                    $env:Path = $originalPath
                    $session = Get-ToolLocation $p
                    if ($session) { $detail = "Session PATH only: $session" }
                }
                elseif (!$file) {
                    if ($p.url) {
                        Install-ToolArchive $p
                    } elseif ($p.id) {
                        $output = & winget.exe install --id $p.id --exact --source winget --silent --disable-interactivity --accept-package-agreements --accept-source-agreements --no-upgrade
                        if ($LASTEXITCODE) { throw "winget $LASTEXITCODE $($output | Select-Object -Last 2)" }
                        if ($p.name -in 'make','unzip') { Add-ToolPath "${env:ProgramFiles(x86)}\GnuWin32\bin" }
                    } elseif ($p.npm) {
                        $null = & npm.cmd install --global --ignore-scripts --no-audit --no-fund $p.npm
                        if ($LASTEXITCODE) { throw 'npm install failed' }
                    } elseif ($p.pip) {
                        $py = Get-ToolLocation ([pscustomobject]@{name='python'})
                        if (!$py) { throw 'Python unavailable' }
                        $null = & $py -P -m pip install $p.pip
                        if ($LASTEXITCODE) { throw 'pip install failed' }
                    } else { throw "Install with $($p.via)" }
                    $env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')
                    $file = Get-ToolLocation $p
                    if (!$file) { throw 'Not found after installation' }
                }
                # Upgrade only opted-in WinGet installations, never an unrelated local binary.
                if ($Mode -eq 'Apply' -and !$SkipAgentUpdates -and $env:DOTFILES_UPDATE_AGENTS -eq '1' -and
                    $p.agent -and $p.id -and $file -like "$env:LOCALAPPDATA\Microsoft\WinGet\Links\*") {
                    $output = & winget.exe upgrade --id $p.id --exact --source winget --silent --disable-interactivity --accept-package-agreements --accept-source-agreements
                    if ($LASTEXITCODE -notin 0,-1978335189) { throw "winget upgrade $LASTEXITCODE $($output | Select-Object -Last 2)" }
                }
                if ($file) {
                    $detail = $file
                    if ($p.min -or $p.name -in 'lazygit','herdr') {
                        $version = (& $file --version | Select-Object -First 1)
                        if ($p.min -and ($version -notmatch '(\d+\.\d+)' -or [version]$Matches[1] -lt [version]$p.min)) { throw "Require $($p.min)+; found $version at $file" }
                        $detail = "$version $file"
                    }
                }
            } catch { $status='Failed'; $detail=$_.Exception.Message }
            [pscustomobject]@{Name=$p.name;Status=$status;Required=[bool]$p.required;Detail=$detail}
        }
    } finally { $env:Path=$originalPath }
}
