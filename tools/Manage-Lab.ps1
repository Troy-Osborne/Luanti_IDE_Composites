# Windows PowerShell 5.1+; no Python or network required.
[CmdletBinding()]
param(
    [ValidateSet('Install','Update','Repair','Diagnose')]
    [string]$Mode = 'Install',
    [string]$DataDir
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$source = Join-Path $repo 'games\luanti_ide_lab'
$gameId = 'luanti_ide_lab'
$build = 'LAB-010'
$logDir = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'LuantiIDE\setup-logs'
[void][IO.Directory]::CreateDirectory($logDir)
$prior = Get-ChildItem -LiteralPath $logDir -Filter '*.jsonl' -File |
    Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1
$runId = (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0,8)
$log = Join-Path $logDir ($runId + '.jsonl')
$script:phase = 'START'
$lock = $null
$stage = $null
$backup = $null
$target = $null

function Write-Event([string]$Event, [string]$Message) {
    $record = [ordered]@{ timestamp = [DateTime]::UtcNow.ToString('o')
        run = $runId; mode = $Mode; build = $build; phase = $script:phase
        event = $Event; message = $Message }
    Add-Content -LiteralPath $log -Encoding UTF8 -Value (ConvertTo-Json -InputObject $record -Compress)
}
function Set-Phase([string]$Value) {
    $script:phase = $Value
    Write-Event 'phase' $Value
}
function Explain-Prior {
    if (-not $prior) { Write-Host 'No earlier setup log found.'; return }
    Write-Host ('Previous log: ' + $prior.FullName)
    $last = $null
    foreach ($line in (Get-Content -LiteralPath $prior.FullName -Tail 200)) {
        try {
            $row = ConvertFrom-Json -InputObject $line
            if ($row.event -in @('failure','success','cancelled','diagnosis')) { $last = $row }
        } catch { }
    }
    if (-not $last) {
        Write-Host 'No terminal status found. Setup may have been interrupted. Backups may still exist.'
        return
    }
    Write-Host ('Previous outcome: ' + $last.event + ' at ' + $last.phase)
    if ($last.event -ne 'failure') { return }
    switch ($last.phase) {
        'SOURCE' { Write-Host 'Likely incomplete or wrong source bundle. Extract a fresh official ZIP.' }
        'TARGET' { Write-Host 'Check the exact User Data Directory in Luanti About.' }
        'ENGINE' { Write-Host 'Close Luanti (including servers) before changing files.' }
        'LOCK' { Write-Host 'Another setup may be running or the setup directory is inaccessible.' }
        'SCAN' { Write-Host 'Check file access, links/junctions, and the installed game directory.' }
        'STAGE' { Write-Host 'Copy failed. Check free disk space, permissions and antivirus.' }
        'VERIFY_STAGE' { Write-Host 'Staged files differ from source. Do not install; re-extract and retry.' }
        'SWAP' { Write-Host 'Replacement was interrupted. Check retained backups and current game.' }
        'VERIFY_TARGET' { Write-Host 'Installed files failed verification. Inspect backup and retry.' }
        default { Write-Host 'Inspect the previous setup log for details.' }
    }
    Write-Host 'This is a suggested cause based on the failed phase, not a confirmed diagnosis.'
}
function Assert-PlainDirectory([string]$Path) {
    $item = Get-Item -LiteralPath $Path -Force
    if (-not $item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Expected an ordinary directory (no link/junction): $Path"
    }
}
function Get-Manifest([string]$Root) {
    Assert-PlainDirectory $Root
    $rootPath = (Get-Item -LiteralPath $Root -Force).FullName.TrimEnd('\')
    $pending = New-Object 'System.Collections.Generic.Stack[string]'
    $pending.Push($rootPath)
    $result = New-Object 'System.Collections.Generic.List[string]'
    while ($pending.Count -gt 0) {
        $dir = $pending.Pop()
        foreach ($item in (Get-ChildItem -LiteralPath $dir -Force)) {
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
                throw "Links/junctions are not supported inside managed game directories: $($item.FullName)"
            }
            $relative = $item.FullName.Substring($rootPath.Length + 1)
            if ($item.PSIsContainer) {
                $result.Add("D|$relative")
                $pending.Push($item.FullName)
            } else {
                $hash = (Get-FileHash -LiteralPath $item.FullName -Algorithm SHA256).Hash
                $result.Add("F|$relative|$hash")
            }
        }
    }
    $result | Sort-Object
}
function Assert-EqualManifest($Expected, $Actual) {
    if (@(Compare-Object -ReferenceObject @($Expected) -DifferenceObject @($Actual) -CaseSensitive).Count -ne 0) {
        throw 'File inventory or SHA-256 mismatch.'
    }
}
function Assert-EngineClosed {
    $running = @(Get-Process -Name 'luanti','minetest','luantiserver','minetestserver' -ErrorAction SilentlyContinue)
    if ($running.Count -gt 0) { throw 'Luanti appears to be running. Close it and retry.' }
}
function Select-DataDir {
    if ($DataDir) { return $DataDir }
    $candidates = @(
        (Join-Path $env:APPDATA 'Luanti'),
        (Join-Path $env:APPDATA 'Minetest')
    ) | Where-Object { Test-Path -LiteralPath $_ -PathType Container } | Select-Object -Unique
    Write-Host 'Luanti: About -> Open User Data Directory gives the exact folder.'
    if (@($candidates).Count -gt 0) {
        Write-Host 'Possible directories (not guaranteed):'
        $i = 0
        foreach ($candidate in $candidates) { $i++; Write-Host ("  {0}. {1}" -f $i,$candidate) }
    }
    $choice = (Read-Host 'Enter a listed number or paste the exact existing user data directory').Trim().Trim('"')
    $number = 0
    if ([int]::TryParse($choice,[ref]$number) -and $number -ge 1 -and $number -le @($candidates).Count) {
        return @($candidates)[$number - 1]
    }
    return $choice
}

try {
    Write-Event 'start' 'Setup started.'
    Write-Host "Luanti IDE Lab $build - $Mode"
    Write-Host "Setup log: $log"
    if ($Mode -in @('Repair','Diagnose')) { Explain-Prior }

    Set-Phase 'SOURCE'
    $requiredFiles = @(
        'game.conf', 'minetest.conf',
        'mods\lab_foundation\mod.conf', 'mods\lab_foundation\init.lua',
        'mods\lab_objects\mod.conf', 'mods\lab_objects\init.lua',
        'mods\lab_interfaces\mod.conf', 'mods\lab_interfaces\init.lua', 'mods\lab_interfaces\descriptor.lua',
        'mods\lab_interfaces\interface.lua',
        'mods\lab_fabric\mod.conf', 'mods\lab_fabric\init.lua', 'mods\lab_fabric\fabric.lua',
        'mods\lab_fabric\assembly.lua',
        'mods\luanti_ide\init.lua', 'mods\luanti_ide\local_registry.lua', 'mods\luanti_ide\mod.conf',
        'mods\luanti_ide\settingtypes.txt',
        'mods\lab_desktop\mod.conf', 'mods\lab_desktop\model.lua', 'mods\lab_desktop\init.lua',
        'mods\lab_bindings\mod.conf', 'mods\lab_bindings\model.lua', 'mods\lab_bindings\init.lua',
        'mods\lab_constructor\mod.conf', 'mods\lab_constructor\model.lua', 'mods\lab_constructor\init.lua',
        'mods\lab_panels\mod.conf', 'mods\lab_panels\model.lua', 'mods\lab_panels\init.lua',
        'mods\lab_packets\mod.conf', 'mods\lab_packets\model.lua', 'mods\lab_packets\init.lua',
        'mods\lab_machines\mod.conf', 'mods\lab_machines\init.lua', 'mods\lab_machines\model.lua',
        'mods\lab_world\mod.conf', 'mods\lab_world\init.lua', 'mods\lab_world\guide.lua',
        'mods\lab_embodiment\mod.conf', 'mods\lab_embodiment\init.lua', 'mods\lab_embodiment\settingtypes.txt',
        'mods\lab_embodiment\values.lua', 'mods\lab_embodiment\rig.lua', 'mods\lab_embodiment\body.lua',
        'mods\lab_embodiment\vm.lua', 'mods\lab_embodiment\snn.lua', 'mods\lab_embodiment\world.lua',
        'mods\lab_embodiment\examples.lua', 'mods\lab_embodiment\checks.lua', 'mods\lab_embodiment\ui.lua',
        'mods\lab_embodiment\render.lua', 'mods\lab_embodiment\transport.lua'
    )
    foreach ($required in $requiredFiles) {
        if (-not (Test-Path -LiteralPath (Join-Path $source $required) -PathType Leaf)) {
            throw "Missing source game file: $required"
        }
    }
    $expected = @(Get-Manifest $source)

    Set-Phase 'TARGET'
    $selected = Select-DataDir
    if ([string]::IsNullOrWhiteSpace($selected) -or -not [IO.Path]::IsPathRooted($selected)) {
        throw 'Choose an existing absolute Luanti user data directory.'
    }
    Assert-PlainDirectory $selected
    $root = (Get-Item -LiteralPath $selected -Force).FullName
    if ($root.TrimEnd('\') -eq [IO.Path]::GetPathRoot($root).TrimEnd('\')) {
        throw 'A drive root is not a valid user data directory.'
    }
    $games = Join-Path $root 'games'
    $target = Join-Path $games $gameId
    $setup = Join-Path $root 'luanti_ide_lab_setup'
    Write-Host "Target game: $target"
    Write-Host 'Worlds, global settings, other games and engine files are not modified.'
    Write-Event 'target' $target
    if (Test-Path -LiteralPath $games) { Assert-PlainDirectory $games }
    if (Test-Path -LiteralPath $setup) { Assert-PlainDirectory $setup }

    Set-Phase 'SCAN'
    $exists = Test-Path -LiteralPath $target
    $same = $false
    if ($exists) {
        $actual = @(Get-Manifest $target)
        if ($actual.Count -gt 0) {
            $same = @(Compare-Object -ReferenceObject $expected -DifferenceObject $actual -CaseSensitive).Count -eq 0
        }
    }
    $state = if (-not $exists) { 'missing' } elseif ($same) { 'matches source' } else { 'different from source' }
    Write-Host "Installed game: $state"
    Write-Event 'diagnosis' $state
    if ($Mode -eq 'Diagnose') {
        Write-Host 'Diagnosis only. No game files changed.'
        Write-Event 'success' 'Read-only diagnosis complete.'
        exit 0
    }
    if ($same) {
        Write-Host 'Already matches this bundle. No game files changed.'
        Write-Event 'success' 'Already installed and verified.'
        exit 0
    }
    if ($Mode -eq 'Install' -and $exists) {
        throw 'A different game already exists. Use Update or Repair to review and back up replacement.'
    }
    if ($Mode -eq 'Update' -and -not $exists) {
        throw 'No installed game found. Use Install.'
    }
    if ($exists) { Write-Host 'The existing game, including local edits, will be backed up before replacement.' }
    if ($Mode -eq 'Repair') {
        Write-Host 'Repair restores this extracted bundle, not necessarily the newest release.'
    }
    if ((Read-Host 'Type YES to apply this operation') -cne 'YES') {
        Write-Event 'cancelled' 'User declined.'
        Write-Host 'Cancelled. No game files changed.'
        exit 0
    }

    Set-Phase 'ENGINE'
    Assert-EngineClosed
    Set-Phase 'LOCK'
    [void][IO.Directory]::CreateDirectory($setup)
    Assert-PlainDirectory $setup
    $lock = [IO.File]::Open((Join-Path $setup 'operation.lock'),
        [IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
    [void][IO.Directory]::CreateDirectory($games)
    Assert-PlainDirectory $games
    # Re-check state after locking, before any replacement.
    if ((Test-Path -LiteralPath $target) -ne $exists) { throw 'Target changed; retry.' }
    if ($exists) {
        $current = @(Get-Manifest $target)
        if (($current.Count -ne $actual.Count) -or
            ($current.Count -gt 0 -and @(Compare-Object -ReferenceObject $actual -DifferenceObject $current -CaseSensitive).Count -ne 0)) {
            throw 'Target contents changed; retry.'
        }
    }

    Set-Phase 'STAGE'
    $stage = Join-Path $setup ('stage-' + $runId)
    Copy-Item -LiteralPath $source -Destination $stage -Recurse -Force
    Set-Phase 'VERIFY_STAGE'
    Assert-EqualManifest $expected @(Get-Manifest $stage)
    Set-Phase 'ENGINE'
    Assert-EngineClosed
    Set-Phase 'SWAP'
    if ($exists) {
        $backup = Join-Path $setup ('backup-' + $runId)
        [IO.Directory]::Move($target,$backup)
        Write-Event 'backup' $backup
        Write-Host "Backup retained: $backup"
    }
    $placed = $false
    try {
        [IO.Directory]::Move($stage,$target)
        $placed = $true
        Set-Phase 'VERIFY_TARGET'
        Assert-EqualManifest $expected @(Get-Manifest $target)
    } catch {
        if ($placed) {
            $quarantine = Join-Path $setup ('failed-' + $runId)
            [IO.Directory]::Move($target,$quarantine)
        }
        if ($backup -and (Test-Path -LiteralPath $backup) -and -not (Test-Path -LiteralPath $target)) {
            [IO.Directory]::Move($backup,$target)
            Write-Event 'rollback' 'Previous game restored.'
        }
        throw
    }
    Write-Event 'success' 'Installed and verified against source file inventory and SHA-256 hashes.'
    Write-Host 'Success. Open Luanti and select Luanti IDE Lab.'
    Write-Host 'Open /bodies for the composite demo. See docs\EMBODIMENT.md.'
    exit 0
} catch {
    $message = $_.Exception.Message
    # A failure immediately after moving the old directory must also permit rollback.
    if ($backup -and $target -and (Test-Path -LiteralPath $backup) -and -not (Test-Path -LiteralPath $target)) {
        try {
            [IO.Directory]::Move($backup,$target)
            Write-Event 'rollback' 'Previous game restored.'
        } catch {
            Write-Host "Automatic restoration could not complete. Preserve backup: $backup"
        }
    }
    try { Write-Event 'failure' $message } catch { Write-Host 'Could not write setup failure record.' }
    Write-Host "Setup failed at $script:phase : $message"
    Write-Host "Return this setup log: $log"
    if ($stage -and (Test-Path -LiteralPath $stage)) { Write-Host "Staging folder retained: $stage" }
    if ($backup -and (Test-Path -LiteralPath $backup)) { Write-Host "Backup retained: $backup" }
    exit 1
} finally {
    if ($lock) { $lock.Dispose() }
}
