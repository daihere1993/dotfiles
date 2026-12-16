$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path "$PSScriptRoot/..").Path
. "$Root/platforms/windows/files.ps1"
$stamp = [guid]::NewGuid().ToString('N')
$base = Join-Path ([IO.Path]::GetTempPath()) "dotfiles test $stamp"
$script:state = "$base/.config/dotfiles"
$changes = 0
function Add-Change($Path) { $script:changes++ }
function Assert-True($Value,$Label) { if (!$Value) { throw $Label } }

$script:apply = $false
Sync-AgentConfig
Assert-True (!(Test-Path $base)) 'read-only mode created files'
$script:apply = $true
try {
    [void][IO.Directory]::CreateDirectory("$base/wrong")
    [IO.File]::WriteAllText("$base/wrong/original",'user')
    Sync-Directory "$base/link" "$base\wrong"
    $blocked = $false
    try { Sync-File "$base/link/original" 'replacement' } catch { $blocked = $true }
    Assert-True $blocked 'write through a linked parent'
    Sync-Directory "$base/link" "$Root\ai-agent"
    Assert-True ((Get-Text "$base/wrong/original") -eq 'user') 'wrong link target modified'
    Sync-File "$base/example" 'before'
    Sync-File "$base/example" 'after'
    Assert-True ((Get-Text "$base/example.dotfiles-$stamp") -eq 'before') 'missing backup'
    Sync-File "$base/.codex/glm.config.toml" 'local preference'
    Sync-File "$base/.agents/skills/external/SKILL.md" 'external'
    Sync-File "$base/.agents/skills/93g-code-review/SKILL.md" 'prior skill'
    Sync-Directory "$base/.agents/skills/retired" "$base\wrong"
    Sync-File "$base/.config/dotfiles/skills.json" (ConvertTo-Json -InputObject @(
        @{name='retired';target="$base\wrong"}
    ))
    Sync-AgentConfig
    Assert-True ((Get-Text "$base/.agents/skills-backup-$stamp/93g-code-review/SKILL.md") -eq 'prior skill') 'skill backup'
    Assert-True (!(Test-Path "$base/.agents/skills/retired")) 'stale skill link'
    Assert-True ((Get-Text "$base/wrong/original") -eq 'user') 'retired link target modified'
    Assert-True ((Get-Text "$base/.codex/glm.config.toml") -eq 'local preference') 'local profile overwritten'
    Assert-True ((Get-Text "$base/.agents/skills/external/SKILL.md") -eq 'external') 'external skill overwritten'
    foreach ($dir in '.agents','.cursor','.claude','.zcode') {
        Assert-True (!(Test-Path "$base/$dir/skills/93p-vibe-coding-workflow-architect")) 'project skill installed globally'
    }
    $changes = 0
    Sync-AgentConfig
    Assert-True ($changes -eq 0) 'agent drift'
    $main = "$Root/platforms/windows/main.ps1"
    # Windows PowerShell turns the expected native stderr into a terminating error.
    try {
        $ErrorActionPreference = 'Continue'
        $output = & powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File $main rebuild --repo "$base/wrong" --dry-run 2>$null
    } finally { $ErrorActionPreference = 'Stop' }
    Assert-True ($LASTEXITCODE -ne 0) 'invalid root accepted'
    Sync-Directory "$base/repo space" $Root
    $output = & powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File $main rebuild --repo "$base/repo space" --only wezterm --dry-run
    Assert-True ($LASTEXITCODE -eq 0 -and ($output -match 'Preview changes=1 failures=0')) 'module preview'
    Write-Output 'Windows ownership and isolation tests passed'
} finally {
    # Never traverse a junction when cleaning the test home.
    foreach ($dir in '.agents','.cursor','.claude','.zcode') {
        foreach ($entry in Get-ChildItem -LiteralPath "$base/$dir/skills" -Directory -ErrorAction SilentlyContinue) {
            if ($entry.LinkType -eq 'Junction') { [IO.Directory]::Delete($entry.FullName,$false) }
        }
    }
    foreach ($link in 'repo space','link',"link.dotfiles-$stamp") {
        if ((Get-Item -LiteralPath "$base/$link" -ErrorAction SilentlyContinue).LinkType -eq 'Junction') {
            [IO.Directory]::Delete("$base/$link",$false)
        }
    }
    if ((Split-Path $base -Leaf) -eq "dotfiles test $stamp") { Remove-Item -LiteralPath $base -Recurse -Force }
}
