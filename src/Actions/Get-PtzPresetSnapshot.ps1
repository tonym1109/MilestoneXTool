function Get-PtzPresetSnapshot {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [hashtable]$Config,
        [Parameter(Mandatory)] [scriptblock]$Log,
        [Parameter()] [scriptblock]$Cancel = { $false },
        [Parameter()] [scriptblock]$ReportProgress = {},
        [Parameter()] [nullable[datetime]]$SnapshotTime = $null
    )

    $outputDir = Join-Path $Config.outputDirectory 'PTZ_Snapshots'
    if (-not (Test-Path $outputDir)) {
        New-Item -Path $outputDir -ItemType Directory -Force | Out-Null
    }
    Register-ActionOutput -Path $outputDir

    & $Log $script:T.PTZ_LogSelecting
    $ptzTotalWatch = [System.Diagnostics.Stopwatch]::StartNew()
    try {

        # Get-Camera n'est plus qu'un alias depuis 24.1.5 : Get-VmsCamera -Id (Guid[], documente)
        # relit les cameras choisies en un seul appel pour avoir leurs presets a jour.
        $selected = @(Select-ToolkitCamera -Intro $script:T.CP_IntroPtz | Where-Object { $_.Enabled })
        $cameras = $null
        if ($selected.Count -gt 0) {
            [guid[]]$selectedIds = @($selected | ForEach-Object { [guid]"$($_.Id)" })
            $cameras = @(Measure-VmsCall 'PTZ / Get-VmsCamera' { Get-VmsCamera -Id $selectedIds -ErrorAction Stop }) |
                Where-Object { $_.Enabled -and $_.PtzPresetFolder.PtzPresets.Count -gt 0 }
        }

        if (-not $cameras) {
            & $Log $script:T.PTZ_LogNone
            return
        }

        $cameraList  = @($cameras)
        $totalCams   = $cameraList.Count
        & $Log ($script:T.PTZ_LogFound -f $totalCams)

        if ($SnapshotTime) { & $Log ($script:T.PTZ_LogHistorique -f $SnapshotTime.ToString('dd/MM/yyyy HH:mm')) }

        $timeoutParams = Get-SnapshotTimeoutParameter -Parameters (Get-Command Get-Snapshot -ErrorAction SilentlyContinue).Parameters
        $totalPresets = ($cameraList | ForEach-Object { $_.PtzPresetFolder.PtzPresets.Count } | Measure-Object -Sum).Sum
        $donePresets  = 0

        foreach ($camera in $cameraList) {
            if (& $Cancel) { & $Log $script:T.PTZ_LogCancelled ; break }

            $presets = $camera.PtzPresetFolder.PtzPresets
            Write-ToolkitItemProgress ($script:T.PTZ_LogCamera -f $camera.Name, $presets.Count) -Log $Log

            foreach ($ptzPreset in $presets) {
                if (& $Cancel) { & $Log $script:T.PTZ_LogCancelled ; break }

                $donePresets++
                & $ReportProgress $donePresets $totalPresets
                & $Log ($script:T.PTZ_LogMoving -f $ptzPreset.Name)

                try { Measure-VmsCall 'PTZ / deplacement preset' { Invoke-PtzPreset -PtzPreset $ptzPreset -VerifyCoordinates } }
                catch { & $Log ($script:T.PTZ_LogPosErr -f $_) }

                & $Log $script:T.PTZ_LogCapturing
                try {
                    # Nom + Id court : deux cameras homonymes (multi-serveurs) ne s'ecrasent pas
                    $snapParams = @{
                        Quality  = $Config.snapshotQuality
                        Save     = $true
                        Path     = $outputDir
                        FileName = (Get-CameraFileName -Name $camera.Name -Id "$($camera.Id)" -Suffix " -- $($ptzPreset.Name)")
                    }
                    if ($SnapshotTime) {
                        Measure-VmsCall 'PTZ / Get-Snapshot' { $camera | Get-Snapshot @snapParams @timeoutParams -Behavior GetNearest -Time $SnapshotTime -ErrorAction Stop | Out-Null }
                    }
                    else {
                        Measure-VmsCall 'PTZ / Get-Snapshot' { $camera | Get-Snapshot @snapParams @timeoutParams -Behavior GetEnd -ErrorAction Stop | Out-Null }
                    }
                    & $Log ($script:T.PTZ_LogSaved -f $ptzPreset.Name)
                }
                catch { & $Log ($script:T.PTZ_LogError -f $ptzPreset.Name, $_) }
            }
        }

        if (-not (& $Cancel)) {
            & $Log ($script:T.PTZ_LogDone -f $outputDir)
        }
    }
    finally {
        Write-ActivityLog ("PTZ : duree totale {0:N1} s" -f $ptzTotalWatch.Elapsed.TotalSeconds) -Level 'DEBUG'
    }
}
