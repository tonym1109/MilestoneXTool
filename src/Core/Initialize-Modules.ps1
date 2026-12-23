<#
.SYNOPSIS
    Charge les modules requis depuis le PROJET (paquets embarques dans Dependencies/).
.DESCRIPTION
    Plus de mode "en ligne" / "hors ligne" : l'outil charge toujours la version du
    manifeste Dependencies/packages/manifest.json, par chemin complet, pour que le
    code tourne avec la version pour laquelle il a ete ecrit et teste, quel que soit
    le PC du client (avec ou sans Internet, avec ou sans autre version installee).

    Dependencies/ est place EN TETE de $env:PSModulePath pour ce processus seulement :
    le chargement automatique de PowerShell (et les runspaces d'arriere-plan, qui
    heritent de cette variable) trouvent d'abord la version du projet.

    Secours unique : si le paquet embarque est absent ou abime, message clair
    ("re-telecharger l'outil") puis tentative avec la version installee sur le PC,
    avec un avertissement visible. Jamais de telechargement depuis PowerShell Gallery.
#>

function Get-PrefixedModulePath {
    <#
    .SYNOPSIS
        Pure : $Current (PSModulePath) avec $Prefix en premiere position, sans doublon.
    #>
    param([AllowEmptyString()] [string]$Current, [Parameter(Mandatory)] [string]$Prefix)
    $sep = [System.IO.Path]::PathSeparator
    $norm = { param($p) "$p".TrimEnd('\', '/') }
    $others = @("$Current" -split [regex]::Escape("$sep") | Where-Object {
        $_ -and ((& $norm $_) -ne (& $norm $Prefix)) })
    return ((@($Prefix) + $others) -join $sep)
}

function Add-BundledModulePath {
    # Dependencies/ en tete de PSModulePath (processus courant uniquement)
    param([Parameter(Mandatory)] [string]$DependenciesPath)
    $env:PSModulePath = Get-PrefixedModulePath -Current $env:PSModulePath -Prefix $DependenciesPath
}

function Disable-ModuleTelemetry {
    <#
    .SYNOPSIS
        Coupe les statistiques d'usage que MilestonePSTools envoie par defaut (Azure).
        A appeler AVANT le chargement du module.
    .DESCRIPTION
        Le module lit ses reglages dans les variables d'environnement prefixees VMS_, qui
        priment sur ses fichiers. La variable ne vaut que pour cette application : le
        reglage du PC et des autres scripts PowerShell n'est pas touche.
    #>
    $env:VMS_ApplicationInsights__Enabled = 'false'
}

function Import-BundledModule {
    <#
    .SYNOPSIS
        Charge UN module depuis le projet, sinon (paquet absent/abime) la version du PC.
    .OUTPUTS
        @{ Name; Expected; Version; Source = 'bundled' | 'system' | 'none'; Path; PackageError; Error }
    .PARAMETER NoExtract
        Ne decompresse pas ici (la fenetre de demarrage le fait en arriere-plan avant).
    .PARAMETER KnownPackageError
        Erreur deja constatee sur le paquet (decompression en arriere-plan ratee).
    #>
    param(
        [Parameter(Mandatory)] [string]$Name,
        [AllowEmptyString()] [string]$Version,
        [Parameter(Mandatory)] [string]$DependenciesPath,
        [scriptblock]$Log = { param($Message, $Level) Write-Verbose "[$Level] $Message" },
        [switch]$NoExtract,
        [string]$KnownPackageError
    )
    Disable-ModuleTelemetry
    $result = [pscustomobject]@{ Name = $Name; Expected = "$Version"; Version = ''; Source = 'none'
                                 Path = ''; PackageError = ''; Error = '' }
    # Une "erreur" vide ou faite d'espaces n'en est pas une (v5.4.2)
    $packageError = "$KnownPackageError".Trim()
    # Erreur signalee par la decompression, mais la bonne version est bien sur le disque
    # (ex. echec au prechauffage) : on essaie quand meme le module du projet.
    if ($packageError -and $Version) {
        $knownPsd1 = Get-BundledModuleManifestPath -DependenciesPath $DependenciesPath -Name $Name -Version $Version
        if (-not (Test-BundledExtractionNeeded -ExtractedVersion (Get-ModuleManifestVersion -Path $knownPsd1) -PackageVersion $Version)) {
            & $Log "Module $Name : erreur signalee a la decompression ($packageError), mais la version $Version est presente : chargement depuis le projet" 'WARN'
            $packageError = ''
        }
    }

    if (-not $packageError -and -not $Version) {
        $packageError = 'manifeste des paquets absent ou illisible (Dependencies/packages/manifest.json)'
    }
    if (-not $packageError) {
        $psd1 = Get-BundledModuleManifestPath -DependenciesPath $DependenciesPath -Name $Name -Version $Version
        if (Test-BundledExtractionNeeded -ExtractedVersion (Get-ModuleManifestVersion -Path $psd1) -PackageVersion $Version) {
            if ($NoExtract) { $packageError = "version $Version non decompressee" }
            else {
                try { $psd1 = Install-BundledPackage -DependenciesPath $DependenciesPath -Name $Name -Log $Log }
                catch { $packageError = $_.Exception.Message }
            }
        }
    }
    if (-not $packageError) {
        try {
            # Une autre version deja chargee (chargement automatique) serait prioritaire : on la retire
            Get-Module -Name $Name | Where-Object { $_.Path -ne $psd1 -and $_.ModuleBase -ne (Split-Path -Parent $psd1) } |
                Remove-Module -Force -ErrorAction SilentlyContinue
            $mod = @(Import-Module -Name $psd1 -Force -PassThru -ErrorAction Stop -WarningAction SilentlyContinue) |
                Where-Object { $_.Name -eq $Name } | Select-Object -First 1
            $loaded = if ($mod) { "$($mod.Version)" } else { '' }
            $result.Version = $loaded; $result.Source = 'bundled'; $result.Path = $psd1
            # Controle : la version chargee doit etre celle du manifeste
            if ($loaded -ne $Version) {
                & $Log "Module $Name : version chargee $loaded differente de la version embarquee $Version ($psd1)" 'WARN'
            }
            else { & $Log "Module $Name $loaded charge depuis le projet ($psd1)" 'INFO' }
            return $result
        }
        catch { $packageError = "import impossible : $($_.Exception.Message)" }
    }

    # --- Secours : version installee sur le PC (avertissement visible)
    $result.PackageError = $packageError
    & $Log ("Paquet du module $Name endommage ou absent, re-telechargez l'outil. Detail : $packageError") 'ERROR'
    $root = [System.IO.Path]::GetFullPath($DependenciesPath).TrimEnd('\', '/')
    $sys = Get-Module -ListAvailable -Name $Name -ErrorAction SilentlyContinue |
        Where-Object { -not "$($_.ModuleBase)".StartsWith($root, [System.StringComparison]::OrdinalIgnoreCase) } |
        Sort-Object Version -Descending | Select-Object -First 1
    if (-not $sys) {
        $result.Error = "Module '$Name' introuvable : paquet embarque inutilisable ($packageError) et aucune version installee sur ce PC. Re-telechargez l'outil."
        & $Log $result.Error 'ERROR'
        return $result
    }
    try {
        $mod = @(Import-Module -Name $sys.Path -Force -PassThru -ErrorAction Stop -WarningAction SilentlyContinue) |
            Where-Object { $_.Name -eq $Name } | Select-Object -First 1
        $result.Version = if ($mod) { "$($mod.Version)" } else { "$($sys.Version)" }
        $result.Source = 'system'; $result.Path = "$($sys.Path)"
        & $Log "AVERTISSEMENT: module $Name $($result.Version) charge depuis le PC ($($sys.Path)) au lieu de la version embarquee $Version" 'WARN'
    }
    catch {
        $result.Error = "Module '$Name' : import de la version du PC impossible : $($_.Exception.Message)"
        & $Log $result.Error 'ERROR'
    }
    return $result
}

function Import-BundledModules {
    <#
    .SYNOPSIS
        Charge tous les modules requis (voir Import-BundledModule). Leve une exception si
        un module n'a pu etre charge ni depuis le projet ni depuis le PC.
        Utilise sans fenetre de demarrage (App.ps1 sans -Preconnected).
    #>
    param(
        [Parameter(Mandatory)] [string]$DependenciesPath,
        [scriptblock]$Log = { param($Message, $Level) Write-Verbose "[$Level] $Message" }
    )
    Add-BundledModulePath -DependenciesPath $DependenciesPath
    $results = foreach ($mod in @(Get-RequiredModules -DependenciesPath $DependenciesPath)) {
        Import-BundledModule -Name $mod.Name -Version $mod.Version -DependenciesPath $DependenciesPath -Log $Log
    }
    $failed = @($results | Where-Object { $_.Source -eq 'none' })
    if ($failed.Count -gt 0) { throw (($failed | ForEach-Object { $_.Error }) -join "`n") }
    return @($results)
}
