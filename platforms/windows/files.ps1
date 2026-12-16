# All mutations pass through these functions. Keep backups on the original volume.
function Get-Text($Path) {
    if ([IO.File]::Exists($Path)) { return [IO.File]::ReadAllText($Path) }
    return ''
}

function Assert-SafeParent($Path) {
    $parent = [IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($Path))
    while ($parent) {
        $item = Get-Item -LiteralPath $parent -Force -ErrorAction SilentlyContinue
        if ($item -and ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Refusing to write through linked parent: $parent"
        }
        $parent = [IO.Path]::GetDirectoryName($parent)
    }
}

function Save-Original($Path) {
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if (!$item) { return }
    $backup = "$Path.dotfiles-$stamp"
    if ((Split-Path (Split-Path $Path -Parent) -Leaf) -eq 'skills') {
        $dir = Join-Path (Split-Path (Split-Path $Path -Parent) -Parent) "skills-backup-$stamp"
        $backup = Join-Path $dir (Split-Path $Path -Leaf)
        Assert-SafeParent $backup
        [void][IO.Directory]::CreateDirectory($dir)
    }
    if ($item.PSIsContainer) {
        [IO.Directory]::Move($Path,$backup)
    } else {
        [IO.File]::Move($Path,$backup)
    }
    if (!(Get-Item -LiteralPath $backup -Force)) { throw "Backup failed: $Path" }
    Write-Output "Backup $backup"
}

function Sync-File($Path, [string]$Text, [switch]$Seed) {
    Assert-SafeParent $Path
    $existing = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if ($existing -and $Seed) { return }
    if ($existing -and !$existing.PSIsContainer -and !$existing.LinkType -and (Get-Text $Path) -ceq $Text) { return }
    Add-Change $Path
    if (!$apply) { return }
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent $Path))
    $tmp = "$Path.tmp-$stamp"
    [IO.File]::WriteAllText($tmp,$Text)
    if ($existing -and !$existing.PSIsContainer -and !$existing.LinkType) {
        $backup = "$Path.dotfiles-$stamp"
        if (Test-Path -LiteralPath $backup) { throw "Backup already exists: $backup" }
        [IO.File]::Replace($tmp,$Path,$backup)
        Write-Output "Backup $backup"
        return
    }
    if ($existing) { Save-Original $Path }
    [IO.File]::Move($tmp,$Path)
}

function Sync-Directory($Path,$Source) {
    Assert-SafeParent $Path
    if (![IO.Directory]::Exists($Source)) { throw "Missing source: $Source" }
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if ($item -and $item.LinkType -and [string]$item.Target -eq $Source) { return }
    Add-Change $Path
    if (!$apply) { return }
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent $Path))
    Save-Original $Path
    [void](New-Item -ItemType Junction -Path $Path -Target $Source)
}

function Sync-Include($Path,$Line) {
    $old = Get-Text $Path
    if (($old -split '\r?\n') -ccontains $Line) { return }
    Sync-File $Path ($old.TrimEnd() + "`n" + $Line + "`n")
}

function Sync-AgentConfig {
    $source = Join-Path $Root 'ai-agent'
    foreach ($file in '.codex/AGENTS.md','.claude/CLAUDE.md','.pi/agent/AGENTS.md','.zcode/AGENTS.md') {
        Sync-File "$base/$file" (Get-Text "$source/AGENTS.md")
    }
    $skills = @(Get-ChildItem "$source/skills" -Directory)
    foreach ($skill in $skills) {
        if ($skill.Name -cnotmatch '^93g-[a-z0-9]+(-[a-z0-9]+)*$' -or !(Test-Path "$($skill.FullName)/SKILL.md")) {
            throw "Invalid skill: $($skill.Name)"
        }
    }
    $registry = "$state/skills.json"
    $old = Get-Text $registry
    foreach ($dir in '.agents','.cursor','.claude','.zcode') {
        $dest = "$base/$dir/skills"
        foreach ($skill in $skills) { Sync-Directory "$dest/$($skill.Name)" $skill.FullName }
        if ($old) {
            foreach ($entry in ($old | ConvertFrom-Json)) {
                if ($entry.name -cnotmatch '^[a-z0-9-]+$' -or $entry.name -in $skills.Name) { continue }
                $path = "$dest/$($entry.name)"
                Assert-SafeParent $path
                $link = Get-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
                if ($link.LinkType -eq 'Junction' -and [string]$link.Target -eq $entry.target) {
                    Add-Change "Retire $path"
                    if ($apply) { [IO.Directory]::Delete($path,$false) }
                }
            }
        }
    }
    $records = @($skills | ForEach-Object { [ordered]@{name=$_.Name;target=$_.FullName} })
    Sync-File $registry (ConvertTo-Json -InputObject $records)
    Sync-File "$base/.codex/glm-models.json" (Get-Text "$Root/home/config/codex/glm-models.json")
    $catalog = "$base/.codex/glm-models.json".Replace('\','/') | ConvertTo-Json -Compress
    Sync-File "$base/.codex/glm.config.toml" @"
model = "glm-5.3-flash"
model_provider = "ZAI"
model_reasoning_effort = "max"
model_catalog_json = $catalog
[model_providers.ZAI]
name = "ZAI"
base_url = "https://open.bigmodel.cn/api/v1"
wire_api = "responses"
[model_providers.ZAI.auth]
command = "powershell.exe"
args = ["-NoProfile", "-Command", 'Get-Content -Raw -LiteralPath (Join-Path `$HOME .config/dotfiles/glm-api-key)']
"@ -Seed
}
