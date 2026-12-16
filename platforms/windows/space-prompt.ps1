$saved = $env:DF_PROJECTS
foreach ($file in $env:DF_PANE_PATH,$env:DF_TAB_PATH) {
    if ([IO.File]::Exists($file)) {
        try {
            $saved = [IO.File]::ReadAllText($file)
            break
        } catch [IO.IOException] {
            continue
        } catch [UnauthorizedAccessException] {
            continue
        }
    }
}
if (![IO.Directory]::Exists($saved)) { $saved = $env:DF_PROJECTS }
if ([IO.Directory]::Exists($saved)) { Set-Location -LiteralPath $saved }
# Serialize the shared Tab file across PowerShell processes in this Windows session.
$hash = [Security.Cryptography.SHA256]::Create()
try {
    $key = [BitConverter]::ToString($hash.ComputeHash([Text.Encoding]::UTF8.GetBytes($env:DF_TAB_PATH)))
    $global:DotfilesTabLock = New-Object Threading.Mutex($false, "Local\DotfilesHerdr-$key")
} finally { $hash.Dispose() }
$global:DotfilesOriginalPrompt = $function:prompt
function global:prompt {
    $rendered = & $global:DotfilesOriginalPrompt
    if ($PWD.Provider.Name -eq 'FileSystem' -and $global:DotfilesLastPath -ne $PWD.Path) {
        $held = $false
        try {
            try { $held = $global:DotfilesTabLock.WaitOne(150) }
            catch [Threading.AbandonedMutexException] { $held = $true }
            if (!$held) { return $rendered }
            foreach ($file in $env:DF_PANE_PATH,$env:DF_TAB_PATH) {
                $tmp = "$file.$PID"
                try {
                    [IO.File]::WriteAllText($tmp,$PWD.Path)
                    if ([IO.File]::Exists($file)) {
                        [IO.File]::Replace($tmp,$file,"$tmp.bak")
                    } else {
                        [IO.File]::Move($tmp,$file)
                    }
                } finally {
                    [IO.File]::Delete($tmp)
                    [IO.File]::Delete("$tmp.bak")
                }
            }
            $global:DotfilesLastPath = $PWD.Path
        } catch [IO.IOException] {
            Write-Verbose "Cannot save Herdr directory: $_"
        } catch [UnauthorizedAccessException] {
            Write-Verbose "Cannot save Herdr directory: $_"
        } finally {
            if ($held) { $global:DotfilesTabLock.ReleaseMutex() }
        }
    }
    $rendered
}
