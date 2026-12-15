$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path "$PSScriptRoot/..").Path
. "$Root/platforms/windows/files.ps1"
. "$Root/platforms/windows/clash.ps1"
$stamp = [guid]::NewGuid().ToString('N')
$roaming = Join-Path ([IO.Path]::GetTempPath()) "clash test $stamp"
$dir = "$roaming/io.github.clash-verge-rev.clash-verge-rev"
$changes = [Collections.Generic.List[string]]::new()
function Add-Change($path) { $changes.Add($path) }
try {
    $localConfig = [pscustomobject]@{}
    Sync-Clash
    $localConfig = [pscustomobject]@{Clash=@{MergeUid='m1';RulesUid='r2';ProxyGroup="A # O'Brien"}}
    Sync-Clash
    [void][IO.Directory]::CreateDirectory("$dir/profiles")
    $index = @'
items:
  - {uid: m1, type: merge, file: m1.yaml}
  - {uid: r2, type: rules, file: r2.yaml}
  - {uid: r3, type: remote, file: r3.yaml}
'@
    [IO.File]::WriteAllText("$dir/profiles.yaml",$index)
    foreach ($name in 'm1','r2','r3') { [IO.File]::WriteAllText("$dir/profiles/$name.yaml",'old') }
    $script:apply = $false
    Sync-Clash
    if ($changes.Count -ne 2 -or (Get-Text "$dir/profiles/m1.yaml") -ne 'old') { throw 'preview' }
    $script:apply = $true
    Sync-Clash
    Sync-Clash
    if ($changes.Count -ne 4 -or (Get-Text "$dir/profiles/m1.yaml.dotfiles-$stamp") -ne 'old') { throw 'backup' }
    if (!(Get-Text "$dir/profiles/r2.yaml").Contains("A # O''Brien")) { throw 'quoting' }
    $localConfig.Clash.RulesUid = 'r3'
    $rejected = $false
    try { Sync-Clash } catch { $rejected = $true }
    if (!$rejected -or (Get-Text "$dir/profiles/r3.yaml") -ne 'old' -or
        (Get-Text "$dir/profiles.yaml") -cne $index) { throw 'subscription protection' }
    Write-Output 'Clash fixtures passed'
} finally {
    if ((Resolve-Path -LiteralPath $roaming).Path -eq (Join-Path ([IO.Path]::GetTempPath()) "clash test $stamp")) {
        Remove-Item -LiteralPath $roaming -Recurse -Force
    }
}
# A PowerShell script's final cleanup state is not a test result. Make the
# fixtures' success explicit instead of inheriting a runner-specific code.
exit 0
