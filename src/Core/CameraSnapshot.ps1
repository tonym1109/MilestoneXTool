<#
.SYNOPSIS
    Outils communs aux captures d'images (snapshots) et aux exports : identifiant
    de camera, nom de fichier, dossier temporaire, delai par camera.
.DESCRIPTION
    Pourquoi : sur un site multi-serveurs, deux cameras peuvent porter le MEME nom.
    Indexer par nom faisait ecraser l'image de l'une par l'autre (et la mauvaise image
    se retrouvait dans le rapport). On indexe donc par identifiant (Guid) et on ajoute
    un suffixe court de cet identifiant aux noms de fichiers.

    Toutes les fonctions sont "pures" (pas de serveur Milestone) : testees dans
    tests/CameraSnapshot.Tests.ps1.
#>

$script:SnapshotTimeoutSeconds   = 30   # delai par camera (si Get-Snapshot le permet)
$script:SnapshotRecorderMaxSlow  = 3    # cameras trop lentes d'affilee avant d'ignorer leur serveur
$script:ToolkitTempPrefix        = 'MilestoneXTool_'

function Get-CameraKey {
    <#
    .SYNOPSIS
        Cle unique d'une camera : son Id (Guid) en minuscules, sinon son nom.
        Accepte un objet Get-VmsCamera (Id) ou une ligne Get-VmsCameraReport (Id / CameraId).
    #>
    param([AllowNull()] $Camera)
    if ($null -eq $Camera) { return '' }
    foreach ($p in 'Id', 'CameraId') {
        $prop = $Camera.PSObject.Properties[$p]
        if ($prop -and -not [string]::IsNullOrWhiteSpace("$($prop.Value)")) {
            return "$($prop.Value)".Trim().ToLowerInvariant()
        }
    }
    return "$($Camera.Name)"
}

function New-CameraKeyResolver {
    <#
    .SYNOPSIS
        Prepare la correspondance entre les lignes d'un rapport (Get-VmsCameraReport) et
        les cameras (Get-VmsCamera), par Id.
    .DESCRIPTION
        Filet de securite : si une ligne de rapport n'a pas d'Id (version du module
        differente), on retombe sur le nom, mais SEULEMENT si ce nom est unique sur le site.
    #>
    param([object[]]$Cameras)
    $byId = @{}; $byName = @{}; $dupNames = @{}
    foreach ($c in @($Cameras | Where-Object { $_ })) {
        $key = Get-CameraKey $c
        $byId[$key] = $c
        $n = "$($c.Name)"
        if ($byName.ContainsKey($n)) { $dupNames[$n] = $true } else { $byName[$n] = $c }
    }
    foreach ($n in $dupNames.Keys) { $byName.Remove($n) }
    return @{ ById = $byId; ByUniqueName = $byName }
}

function Resolve-CameraKey {
    <#
    .SYNOPSIS
        Cle (Id) d'une ligne de rapport, via son Id ou, a defaut, son nom s'il est unique.
    #>
    param([Parameter(Mandatory)] [hashtable]$Resolver, [AllowNull()] $Camera)
    $key = Get-CameraKey $Camera
    if ($Resolver.ById.ContainsKey($key)) { return $key }
    $n = "$($Camera.Name)"
    if ($Resolver.ByUniqueName.ContainsKey($n)) { return (Get-CameraKey $Resolver.ByUniqueName[$n]) }
    return $key
}

function ConvertTo-SafeFileName {
    <#
    .SYNOPSIS
        Remplace les caracteres interdits dans un nom de fichier Windows et borne la longueur.
    #>
    param([AllowEmptyString()] [AllowNull()] [string]$Name, [int]$MaxLength = 80)
    $safe = "$Name" -replace '[\\/:*?"<>|\x00-\x1F]', '_'
    # Windows refuse un nom termine par un point ou un espace
    $safe = $safe.Trim().TrimEnd('.', ' ')
    if ($safe.Length -gt $MaxLength) { $safe = $safe.Substring(0, $MaxLength).TrimEnd('.', ' ') }
    if ($safe.Length -eq 0) { $safe = 'camera' }
    return $safe
}

function Get-ShortCameraId {
    <#
    .SYNOPSIS
        8 premiers caracteres de l'Id (sans tirets) : assez pour distinguer deux homonymes,
        assez court pour rester lisible.
    #>
    param([AllowEmptyString()] [AllowNull()] [string]$Id)
    $hex = ("$Id" -replace '[^0-9A-Za-z]', '').ToLowerInvariant()
    if ($hex.Length -gt 8) { $hex = $hex.Substring(0, 8) }
    return $hex
}

function Get-CameraFileName {
    <#
    .SYNOPSIS
        Nom de fichier d'une camera : "<nom nettoye>_<id court><suffixe><extension>".
        Sans Id connu : "<nom nettoye><suffixe><extension>".
    .EXAMPLE
        Get-CameraFileName -Name 'Entree / Nord' -Id '3f2a9c1e-...' -> 'Entree _ Nord_3f2a9c1e.jpg'
    #>
    param(
        [AllowEmptyString()] [AllowNull()] [string]$Name,
        [AllowEmptyString()] [AllowNull()] [string]$Id,
        [string]$Suffix = '',
        [string]$Extension = '.jpg'
    )
    $base  = ConvertTo-SafeFileName $Name
    $short = Get-ShortCameraId $Id
    if ($short) { $base = "${base}_$short" }
    # Le suffixe garde son separateur (" -- preset", "_2026-01-31_08-00-00"...)
    if ($Suffix) { $base += ("$Suffix" -replace '[\\/:*?"<>|\x00-\x1F]', '_').TrimEnd('.', ' ') }
    return "$base$Extension"
}

function New-ToolkitTempFolder {
    <#
    .SYNOPSIS
        Cree un dossier temporaire DEDIE (nom unique) et retourne son chemin.
    .DESCRIPTION
        Un seul dossier par export : il peut contenir des donnees sensibles (mots de
        passe des cameras dans le fichier transmis au sous-processus Excel). Il doit
        etre supprime dans un bloc finally avec Remove-ToolkitTempFolder.
    #>
    param([string]$Root)
    if (-not $Root) { $Root = if ($env:TEMP) { $env:TEMP } else { [System.IO.Path]::GetTempPath() } }
    $path = Join-Path $Root ($script:ToolkitTempPrefix + [guid]::NewGuid())
    New-Item -Path $path -ItemType Directory -Force | Out-Null
    return $path
}

function Remove-ToolkitTempFolder {
    <#
    .SYNOPSIS
        Supprime un dossier cree par New-ToolkitTempFolder. Retourne $true si le dossier
        n'existe plus. Par securite, refuse tout dossier dont le nom ne commence pas
        par le prefixe de l'application (jamais de suppression d'un mauvais dossier).
    #>
    param([AllowEmptyString()] [AllowNull()] [string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $true }
    $leaf = Split-Path -Path $Path -Leaf
    if (-not $leaf.StartsWith($script:ToolkitTempPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
        if (Get-Command Write-ActivityLog -ErrorAction SilentlyContinue) {
            Write-ActivityLog "Dossier temporaire refuse (nom inattendu) : $Path" -Level 'WARN'
        }
        return $false
    }
    if (-not (Test-Path -LiteralPath $Path)) { return $true }
    try { Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction Stop }
    catch {
        if (Get-Command Write-ActivityLog -ErrorAction SilentlyContinue) {
            Write-ActivityLog "Suppression du dossier temporaire impossible ($Path) : $_" -Level 'WARN'
        }
    }
    return -not (Test-Path -LiteralPath $Path)
}

function Get-SnapshotTimeoutParameter {
    <#
    .SYNOPSIS
        Parametres de delai a ajouter a Get-Snapshot, selon ce que la version
        installee de Get-Snapshot accepte (les versions du module different).
    .PARAMETER Parameters
        (Get-Command Get-Snapshot).Parameters : nom -> objet avec ParameterType.
    .OUTPUTS
        Hashtable a passer en "splatting" (@params) ; vide si aucun delai n'est possible.
    #>
    param(
        [System.Collections.IDictionary]$Parameters,
        [int]$TimeoutSeconds = $script:SnapshotTimeoutSeconds,
        [switch]$Live
    )
    $splat = @{}
    if (-not $Parameters -or $TimeoutSeconds -le 0) { return $splat }
    # .Keys plutot que .Contains() : le dictionnaire de Get-Command ne l'expose pas a PowerShell
    $names = @($Parameters.Keys)
    if ($names -contains 'Timeout') {
        $type = $Parameters['Timeout'].ParameterType
        if ($type -eq [timespan]) { $splat['Timeout'] = [timespan]::FromSeconds($TimeoutSeconds) }
    }
    if ($Live -and $names -contains 'LiveTimeoutMS') { $splat['LiveTimeoutMS'] = $TimeoutSeconds * 1000 }
    return $splat
}

function Get-SnapshotSkipReason {
    <#
    .SYNOPSIS
        Indique si une camera doit etre ignoree pour une capture.
    .PARAMETER StateById
        Etat temps reel par Id de camera (cle en minuscules), $null si inconnu.
    .PARAMETER SkipOffline
        Ignorer les cameras hors ligne : utile pour une image "live" seulement (une
        image enregistree a J-7 reste disponible meme si la camera est hors ligne).
    .OUTPUTS
        '' (a capturer), 'Disabled' ou 'Offline'.
    #>
    param(
        [AllowNull()] $Camera,
        [hashtable]$StateById,
        [switch]$SkipOffline
    )
    if ($null -eq $Camera) { return 'Disabled' }
    $enabled = $Camera.PSObject.Properties['Enabled']
    if ($enabled -and $null -ne $enabled.Value -and -not [bool]$enabled.Value) { return 'Disabled' }
    if ($SkipOffline -and $StateById) {
        $key = Get-CameraKey $Camera
        if ($StateById.ContainsKey($key) -and "$($StateById[$key])" -ne 'Responding') { return 'Offline' }
    }
    return ''
}

function Get-CameraStateMap {
    <#
    .SYNOPSIS
        Etat temps reel de toutes les cameras en UN appel (Event Server). Retourne
        $null en cas d'echec : on ne sait pas, donc on n'ignore aucune camera.
    #>
    try {
        $map = @{}
        foreach ($s in @(Get-ItemState -CamerasOnly -ErrorAction Stop)) {
            $map["$($s.FQID.ObjectId)".ToLowerInvariant()] = "$($s.State)"
        }
        return $map
    }
    catch {
        if (Get-Command Write-ActivityLog -ErrorAction SilentlyContinue) {
            Write-ActivityLog "Etat des cameras indisponible (aucune camera ignoree) : $($_.Exception.Message)" -Level 'DEBUG'
        }
        return $null
    }
}

function New-SnapshotRecorderTracker {
    <#
    .SYNOPSIS
        Suivi des serveurs d'enregistrement trop lents : si plusieurs cameras d'un meme
        serveur depassent le delai d'affilee, le serveur ne repond probablement plus et
        on ignore ses autres cameras (au lieu d'attendre le delai pour chacune).
    #>
    param([int]$MaxSlow = $script:SnapshotRecorderMaxSlow, [int]$TimeoutSeconds = $script:SnapshotTimeoutSeconds)
    @{ MaxSlow = $MaxSlow; TimeoutSeconds = $TimeoutSeconds; Slow = @{}; Blocked = @{} }
}

function Add-SnapshotRecorderResult {
    <#
    .SYNOPSIS
        Enregistre le resultat d'une capture. Retourne $true si le serveur vient d'etre
        bloque par cet appel (pour le signaler une seule fois dans le journal).
    #>
    param(
        [Parameter(Mandatory)] [hashtable]$Tracker,
        [AllowEmptyString()] [string]$Recorder,
        [double]$ElapsedSeconds,
        [bool]$Success
    )
    if ([string]::IsNullOrEmpty($Recorder) -or $Tracker.Blocked.ContainsKey($Recorder)) { return $false }
    $slow = (-not $Success) -and $ElapsedSeconds -ge $Tracker.TimeoutSeconds
    if (-not $slow) { $Tracker.Slow[$Recorder] = 0; return $false }
    $Tracker.Slow[$Recorder] = 1 + [int]$Tracker.Slow[$Recorder]
    if ($Tracker.Slow[$Recorder] -ge $Tracker.MaxSlow) { $Tracker.Blocked[$Recorder] = $true; return $true }
    return $false
}

function Test-SnapshotRecorderBlocked {
    param([Parameter(Mandatory)] [hashtable]$Tracker, [AllowEmptyString()] [string]$Recorder)
    return (-not [string]::IsNullOrEmpty($Recorder)) -and $Tracker.Blocked.ContainsKey($Recorder)
}

function Get-SnapshotWorkScript {
    <#
    .SYNOPSIS
        Bloc de capture d'UNE camera, pour Invoke-ToolkitParallel (src/Core/ParallelRunner.ps1).
    .DESCRIPTION
        Bloc AUTONOME : il tourne dans un runspace du pool, ou seules les commandes de
        MilestonePSTools existent (aucune fonction de l'outil, pas de $script:T).
        Element ($Item) : @{ Camera; Recorder; FileName (mode Save) ou FilePath (mode Bytes) }
        Partage ($Shared) : @{ Mode = 'Save'|'Bytes'; Folder; Snap = parametres de
        Get-Snapshot (Behavior, Quality, Timestamp...) ; Tracker = suivi des serveurs lents }
        Retourne @{ Status = 'Ok' | 'Empty' | 'Recorder'; Path ; Detail = avertissement du module }.
        Mode Save : Get-Snapshot ne leve pas d'erreur quand il n'y a pas d'image ou que le
        serveur est injoignable (simple avertissement). On verifie donc que le fichier existe.
    #>
    return {
        param($Item, $Shared)
        # Serveur declare "ne repond plus" pendant que cette camera attendait son tour :
        # lecture seule de la table (ecrite par un seul fil, le fil de l'action).
        if ($Shared.Tracker -and $Item.Recorder -and $Shared.Tracker.Blocked.ContainsKey($Item.Recorder)) {
            return [pscustomobject]@{ Status = 'Recorder'; Path = $null }
        }
        $p = @{}
        foreach ($k in $Shared.Snap.Keys) { $p[$k] = $Shared.Snap[$k] }
        if ($Shared.Mode -eq 'Save') {
            $p['Save'] = $true; $p['Path'] = $Shared.Folder; $p['FileName'] = $Item.FileName
            $snapWarnings = $null
            $Item.Camera | Get-Snapshot @p -ErrorAction Stop -WarningAction SilentlyContinue -WarningVariable snapWarnings | Out-Null
            $file = Join-Path $Shared.Folder $Item.FileName
            if ((Test-Path -LiteralPath $file) -and (Get-Item -LiteralPath $file).Length -gt 0) {
                return [pscustomobject]@{ Status = 'Ok'; Path = $file }
            }
            return [pscustomobject]@{ Status = 'Empty'; Path = $null; Detail = (@($snapWarnings) -join ' ') }
        }
        $snap = $Item.Camera | Get-Snapshot @p -ErrorAction Stop
        if ($snap -and $snap.Bytes -and $snap.Bytes.Length -gt 0) {
            [System.IO.File]::WriteAllBytes($Item.FilePath, $snap.Bytes)
            return [pscustomobject]@{ Status = 'Ok'; Path = $Item.FilePath }
        }
        return [pscustomobject]@{ Status = 'Empty'; Path = $null }
    }
}

function Get-SnapshotResultStatus {
    <#
    .SYNOPSIS
        Statut d'un resultat d'Invoke-ToolkitParallel pour une capture :
        'Error' (avec l'erreur), sinon le Status retourne par le bloc ('Ok', 'Empty', 'Recorder').
    #>
    param([AllowNull()] $Result)
    if ($null -eq $Result) { return 'Error' }
    if ($Result.Error) { return 'Error' }
    $r = @($Result.Result) | Select-Object -Last 1
    if ($r -and $r.PSObject.Properties['Status']) { return "$($r.Status)" }
    return 'Empty'
}

function Get-SnapshotFailureText {
    <#
    .SYNOPSIS
        Pourquoi une capture n'a pas donne d'image : l'erreur, sinon l'avertissement du
        module Milestone, sinon "aucune image enregistree".
    #>
    param([AllowNull()] $Result)
    if ($Result -and $Result.Error) { return "$($Result.Error)" }
    $r = if ($Result) { @($Result.Result) | Select-Object -Last 1 }
    if ($r -and $r.PSObject.Properties['Detail'] -and $r.Detail) { return "$($r.Detail)" }
    return $script:T.SNAP_NoImage
}
