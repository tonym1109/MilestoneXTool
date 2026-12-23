function Get-SnapshotSelected {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [hashtable]$Config,
        [Parameter(Mandatory)] [scriptblock]$Log,
        [Parameter()] [scriptblock]$Cancel = { $false },
        [Parameter()] [nullable[datetime]]$SnapshotTime = $null,
        # Cameras deja choisies (lignes selectionnees de la page Cameras) ; vide = fenetre de choix
        [Parameter()] [AllowNull()] [AllowEmptyCollection()] [string[]]$CameraIds = @()
    )

    # Une ou plusieurs cameras : elles sont toutes traitees, plusieurs a la fois
    # (parametre "parallelism").
    $ids = @($CameraIds | Where-Object { $_ })
    if ($ids.Count -gt 0) {
        $cameras = @(foreach ($id in $ids) {
            try { Get-VmsCamera -Id ([guid]$id) -ErrorAction Stop }
            catch { & $Log ($script:T.SS_LogError -f $id, $_.Exception.Message) }
        })
    }
    else {
        & $Log $script:T.SS_LogOpening
        $cameras = @(Select-ToolkitCamera)
    }
    if ($cameras.Count -eq 0) {
        & $Log $script:T.SS_LogNone
        return
    }

    if (& $Cancel) { return }

    $snapshotDir = Join-Path $Config.outputDirectory 'Snapshots'
    if (-not (Test-Path $snapshotDir)) {
        New-Item -Path $snapshotDir -ItemType Directory -Force | Out-Null
    }
    Register-ActionOutput -Path $snapshotDir

    if ($SnapshotTime) { & $Log ($script:T.SS_LogHistorique -f $SnapshotTime.ToString('dd/MM/yyyy HH:mm')) }

    # Nom + Id court + horodatage : pas d'ecrasement entre homonymes ni entre captures
    $stamp = '_' + $(if ($SnapshotTime) { $SnapshotTime } else { Get-Date }).ToString('yyyy-MM-dd_HH-mm-ss')
    $snap = @{
        Behavior = if ($SnapshotTime) { 'GetNearest' } else { 'GetEnd' }
        Quality  = $Config.snapshotQuality
    }
    if ($SnapshotTime) { $snap['Timestamp'] = $SnapshotTime }
    $timeoutParams = Get-SnapshotTimeoutParameter -Parameters (Get-Command Get-Snapshot -ErrorAction SilentlyContinue).Parameters
    foreach ($k in $timeoutParams.Keys) { $snap[$k] = $timeoutParams[$k] }

    $work = foreach ($camera in $cameras) {
        if (Get-SnapshotSkipReason -Camera $camera) {
            & $Log ($script:T.SNAP_LogSkipped -f $camera.Name, $script:T.SNAP_Disabled)
            continue
        }
        & $Log ($script:T.SS_LogCapturing -f $camera.Name)
        @{ Camera = $camera; Recorder = ''; FileName = (Get-CameraFileName -Name $camera.Name -Id "$($camera.Id)" -Suffix $stamp) }
    }
    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    $onResult = {
        param($r)
        if ((Get-SnapshotResultStatus $r) -eq 'Ok') { & $Log ($script:T.SS_LogSaved -f $snapshotDir) }
        else { & $Log ($script:T.SS_LogError -f $r.Item.Camera.Name, (Get-SnapshotFailureText $r)) }
    }
    Invoke-ToolkitParallel -InputObject @($work | Where-Object { $_ }) -ScriptBlock (Get-SnapshotWorkScript) `
        -Arguments @{ Mode = 'Save'; Folder = $snapshotDir; Snap = $snap; Tracker = $null } `
        -ThrottleLimit (Get-ToolkitParallelism -Config $Config) -Modules (Get-ToolkitParallelModulePath) `
        -Cancel $Cancel -OnResult $onResult -Name 'Capture selection' | Out-Null
    Write-ToolkitPhaseDuration -Action 'Capture selection' -Phase 'total' -Stopwatch $clock -Count $cameras.Count
}
