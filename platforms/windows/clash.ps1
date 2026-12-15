function Sync-Clash {
    if (!$localConfig -or !$localConfig.PSObject.Properties['Clash'] -or !$localConfig.Clash) { return }
    $mapping = $localConfig.Clash
    $merge = [string]$mapping.MergeUid
    $rules = [string]$mapping.RulesUid
    $group = [string]$mapping.ProxyGroup
    if (!$merge -and !$rules) { return }
    foreach ($uid in $merge,$rules) {
        if ($uid -cnotmatch '\A[A-Za-z0-9]+\z') { throw 'Invalid Clash enhancement UID' }
    }
    if ($merge -eq $rules -or !$group.Trim() -or $group -match '[,\p{Cc}\p{Zl}\p{Zp}]') {
        throw 'Expected distinct Clash UIDs and a nonempty single proxy group'
    }
    $dir = Join-Path $roaming 'io.github.clash-verge-rev.clash-verge-rev'
    if (!(Test-Path -LiteralPath $dir -PathType Container)) {
        Write-Output 'Clash Verge data directory absent; skipping enhancements.'
        return
    }
    # Validate both targets before either write. Never serialize the subscription index.
    foreach ($path in $dir,"$dir/profiles","$dir/profiles/$merge.yaml","$dir/profiles/$rules.yaml","$dir/profiles.yaml") {
        $item = Get-Item -LiteralPath $path -Force -ErrorAction Stop
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Linked Clash paths are unsupported' }
        if ($path.EndsWith('.yaml') -and $item.PSIsContainer) { throw 'Expected regular Clash profile' }
    }
    $python = Get-Command python.exe -All -CommandType Application -ErrorAction Stop |
        Where-Object { $_.Source -notlike '*\Microsoft\WindowsApps\*' } | Select-Object -First 1
    if (!$python) { throw 'Clash mapping requires Python 3.11+ and PyYAML' }
    $check = @'
import sys
try:
    import yaml
    index, merge, rules = sys.argv[1:]
    with open(index, encoding='utf-8-sig') as stream:
        items = yaml.safe_load(stream)['items']
    for uid, kind in [(merge, 'merge'), (rules, 'rules')]:
        file = uid + '.yaml'
        matches = [i for i in items if str(i.get('uid')).lower() == uid.lower()
                   or str(i.get('file')).replace(chr(92), '/').split('/')[-1].lower() == file.lower()]
        if len(matches) != 1 or any(matches[0].get(k) != v for k, v in
                                    [('type', kind), ('uid', uid), ('file', file)]):
            sys.exit(2)
except Exception:
    sys.exit(3)
'@
    $check | & $python.Source -B -P - "$dir/profiles.yaml" $merge $rules
    if ($LASTEXITCODE) { throw 'Check PyYAML and Clash merge/rules UID, file and type mappings' }
    $source = "$Root/home/config/clash-verge"
    $mergeText = Get-Text "$source/github-merge.yaml"
    $template = Get-Text "$source/github-rules.yaml.in"
    if (!$mergeText -or !$template.Contains('__PROXY_GROUP__')) { throw 'Invalid Clash templates' }
    # Quote the complete YAML scalar so group names may contain #, quotes or colons.
    $lines = foreach ($line in ($template -split '\r?\n')) {
        if ($line -match '^  - (.+,__PROXY_GROUP__)$') {
            "  - '" + $Matches[1].Replace('__PROXY_GROUP__',$group).Replace("'","''") + "'"
        } else { $line }
    }
    Sync-File "$dir/profiles/$merge.yaml" $mergeText
    Sync-File "$dir/profiles/$rules.yaml" ($lines -join "`n")
}
