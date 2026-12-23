function Get-SnapshotAll {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [hashtable]$Config,
        [Parameter(Mandatory)] [scriptblock]$Log,
        [Parameter()] [scriptblock]$Cancel = { $false },
        [Parameter()] [scriptblock]$ReportProgress = {},
        [Parameter()] [nullable[datetime]]$SnapshotTime = $null
    )

    $snapshotDir = Join-Path $Config.outputDirectory 'Snapshots'
    if (-not (Test-Path $snapshotDir)) {
        New-Item -Path $snapshotDir -ItemType Directory -Force | Out-Null
    }
    Register-ActionOutput -Path $snapshotDir

    & $Log $script:T.SA_LogCams
    # Cameras actives seulement (comportement par defaut de Get-VmsCamera) ; une camera
    # desactivee qui passerait quand meme est ignoree plus bas.
    $cameras = @(Get-VmsCamera)
    $total   = $cameras.Count
    & $Log ($script:T.SA_LogFound -f $total)

    if ($SnapshotTime) { & $Log ($script:T.SA_LogHistorique -f $SnapshotTime.ToString('dd/MM/yyyy HH:mm')) }

    $behavior = if ($SnapshotTime) { 'GetNearest' } else { 'GetEnd' }
    $quality  = $Config.snapshotQuality

    # Image "live" : une camera hors ligne n'a pas d'image recente, inutile d'attendre
    # (etat connu en un seul appel). En mode historique, l'enregistrement reste lisible.
    $stateById = if ($SnapshotTime) { $null } else { Get-CameraStateMap }
    # Delai par camera, si la version de Get-Snapshot le permet
    $timeoutParams = Get-SnapshotTimeoutParameter -Parameters (Get-Command Get-Snapshot -ErrorAction SilentlyContinue).Parameters

    # Horodatage dans le nom : une nouvelle capture n'ecrase pas la precedente
    $stamp = '_' + $(if ($SnapshotTime) { $SnapshotTime } else { Get-Date }).ToString('yyyy-MM-dd_HH-mm-ss')

    # Compteurs dans une table : ils sont modifies depuis les rappels d'Invoke-ToolkitParallel
    $count    = @{ Received = 0; Errors = 0 }
    $skipped  = 0
    $clock    = [System.Diagnostics.Stopwatch]::StartNew()

    # 1. Tri (rapide, sans serveur) : cameras a ignorer d'un cote, captures de l'autre
    $work = [System.Collections.Generic.List[object]]::new()
    foreach ($cam in $cameras) {
        $skip = Get-SnapshotSkipReason -Camera $cam -StateById $stateById -SkipOffline
        if ($skip) {
            $skipped++
            & $Log ($script:T.SNAP_LogSkipped -f $cam.Name, $(if ($skip -eq 'Offline') { $script:T.SNAP_Offline } else { $script:T.SNAP_Disabled }))
            continue
        }
        # Nom de fichier = nom + Id court : deux cameras homonymes (sites multi-serveurs)
        # ne s'ecrasent plus l'une l'autre.
        $work.Add(@{ Camera = $cam; Recorder = ''; FileName = (Get-CameraFileName -Name $cam.Name -Id "$($cam.Id)" -Suffix $stamp) })
    }

    # 2. Captures, plusieurs cameras a la fois (parametre "parallelism")
    $snap = @{ Behavior = $behavior; Quality = $quality }
    if ($SnapshotTime) { $snap['Timestamp'] = $SnapshotTime }
    foreach ($k in $timeoutParams.Keys) { $snap[$k] = $timeoutParams[$k] }
    $shared = @{ Mode = 'Save'; Folder = $snapshotDir; Snap = $snap; Tracker = $null }

    $onResult = {
        param($r)
        $name = $r.Item.Camera.Name
        $status = Get-SnapshotResultStatus $r
        if ($status -eq 'Ok') {
            $count.Received++
            # Ligne de progression qui se met a jour : on voit l'action avancer sans noyer le journal
            Write-ToolkitItemProgress ($script:T.SA_LogOk -f $count.Received, $total, $name) -Log $Log
        }
        else {
            $count.Errors++
            & $Log ($script:T.SA_LogError -f $name, (Get-SnapshotFailureText $r))
        }
        if ($r.Seconds -ge $script:SnapshotTimeoutSeconds) {
            Write-ActivityLog ("Capture lente : '{0}' ({1:N0} s)" -f $name, $r.Seconds) -Level 'WARN'
        }
    }
    $workTotal = $work.Count
    $onProgress = {
        param($done, $count)
        & $ReportProgress ($skipped + $done) $total
        if (Test-ToolkitProgressStep -Done $done -Total $count) {
            Write-ToolkitItemProgress ($script:T.PAR_LogProgress -f $done, $count, [int](100 * $done / [Math]::Max(1, $count))) -Log $Log
        }
    }
    & $ReportProgress $skipped $total
    $results = @(Invoke-ToolkitParallel -InputObject $work.ToArray() -ScriptBlock (Get-SnapshotWorkScript) -Arguments $shared `
        -ThrottleLimit (Get-ToolkitParallelism -Config $Config) -Modules (Get-ToolkitParallelModulePath) `
        -Cancel $Cancel -OnResult $onResult -OnProgress $onProgress -Name 'Captures')
    if ((& $Cancel) -and $results.Count -lt $workTotal) { & $Log $script:T.SA_LogCancelled }
    Write-ToolkitPhaseDuration -Action 'Captures' -Phase 'total' -Stopwatch $clock -Count $results.Count

    if ($skipped -gt 0) { & $Log ($script:T.SNAP_LogSkippedTotal -f $skipped) }

    $msg = if ($count.Errors -gt 0) { $script:T.SA_LogDoneErr -f $count.Received, $count.Errors, $snapshotDir }
           else                      { $script:T.SA_LogDone    -f $count.Received, $snapshotDir }
    & $Log $msg
}
