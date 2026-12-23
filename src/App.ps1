<#
.SYNOPSIS
    Point d'entree principal de l'application Milestone XTool (fenetre principale).
.DESCRIPTION
    Appele par Bootstrap.ps1 une fois la langue choisie et les dependances verifiees.

    Organisation du fichier :
      1. Chargement des scripts (Core = services, Actions = fonctionnalites)
      2. Parametres utilisateur  -> $script:Settings (persistants) / $script:Config (execution)
      3. Modules et connexion au serveur Milestone
      4. Fenetre : textes traduits, aide contextuelle
      5. Journal, file d'attente et execution des actions (Submit-ToolkitTask)
      6. Accueil (sante du parc) et page Cameras
      7. Evenements des boutons, mise a jour
#>

param(
    [Parameter()] [string]$RootPath,
    [Parameter()] [string]$Lang = 'fr',
    # Lance par Bootstrap apres Show-Launcher : modules deja charges et serveur deja connecte
    [Parameter()] [switch]$Preconnected,
    # Mise a jour detectee en arriere-plan par le Launcher (proposee apres la connexion)
    [Parameter()] $PendingUpdate
)

$script:AppRoot = $RootPath
$script:SrcPath = Join-Path $AppRoot 'src'
$script:Lang    = $Lang
$script:PendingUpdate = $PendingUpdate

# ============================================================
# 1. CHARGEMENT DES SCRIPTS
# ============================================================

. (Join-Path $script:SrcPath 'Version.ps1')
. (Join-Path $script:SrcPath "Lang/$Lang.ps1")

# Scripts Core necessaires aux actions : charges ici ET dans le runspace d'arriere-plan
$script:TaskCoreFiles = @(
    'RequiredModules', 'Initialize-Modules', 'Write-ActivityLog', 'Diagnostics', 'Invoke-PtzPreset',
    'Settings', 'ExportPresets', 'HealthSummary', 'UiHelpers', 'BackgroundTask', 'CameraSnapshot', 'CameraPicker', 'VmsCompat', 'ParallelRunner', 'TableExport', 'HtmlReport', 'StreamCopy'
)
$script:ActionFiles = @(
    'Get-SnapshotSelected', 'Get-SnapshotAll', 'Get-PtzPresetSnapshot', 'Export-HardwareReport',
    'Set-CameraGroupByModel', 'New-BulkAlarm', 'Get-RecordingStats', 'Get-LicenseInfo',
    'Get-PlaybackReport', 'Get-DashboardData',
    'Get-CameraGroupContent', 'Get-CameraDetailedStatus', 'Test-RetentionCompliance', 'Copy-CameraStreamSettings'
)

# ServerConnection / UpdateCheck : utiles a la fenetre principale seulement (changer de serveur, mise a jour)
foreach ($core in @('ConsoleWindow') + $script:TaskCoreFiles + @('CameraView', 'Show-SettingsWindow', 'ServerConnection', 'UpdateCheck', 'Shortcut')) {
    . (Join-Path $script:SrcPath "Core/$core.ps1")
}
foreach ($action in $script:ActionFiles) { . (Join-Path $script:SrcPath "Actions/$action.ps1") }

# ============================================================
# 2. PARAMETRES
# ============================================================

# Parametres persistants (UserData/settings.json), modifiables dans la fenetre Parametres
$script:Settings = Read-ToolkitSettings -AppRoot $script:AppRoot

# Journaux : dossier Logs/ (utilise par Write-ActivityLog et le pack diagnostic)
$script:ToolkitLogDirectory = Join-Path $script:AppRoot 'Logs'

function Set-DebugLogging {
    <#
    .SYNOPSIS
        Active ou desactive le journal detaille. Quand il est actif :
          - les lignes DEBUG (durees, etapes internes) sont ecrites dans le journal ;
          - une transcription PowerShell complete (Logs/Transcript_*.txt) enregistre
            aussi les messages "Verbose" des modules Milestone.
    #>
    param([bool]$Enabled)
    $script:LogDebugEnabled = $Enabled
    if ($Enabled -and -not $script:TranscriptActive) {
        $path = Join-Path $script:ToolkitLogDirectory ("Transcript_{0}_{1}.txt" -f (Get-Date -Format 'yyyy-MM-dd'), $script:LogSessionId)
        try {
            if (-not (Test-Path -LiteralPath $script:ToolkitLogDirectory)) {
                New-Item -Path $script:ToolkitLogDirectory -ItemType Directory -Force | Out-Null
            }
            Start-Transcript -Path $path -Append -ErrorAction Stop | Out-Null
            $script:TranscriptActive = $true
            $script:VerbosePreference = 'Continue'
            Write-ActivityLog "Journal detaille active (transcription : $(Split-Path -Leaf $path))" -Level 'INFO'
        }
        catch { Write-ToolkitErrorLog $_ -Context 'Demarrage de la transcription' -Level 'WARN' }
    }
    elseif (-not $Enabled -and $script:TranscriptActive) {
        try { Stop-Transcript -ErrorAction Stop | Out-Null } catch { Write-Verbose $_ }
        $script:TranscriptActive = $false
        $script:VerbosePreference = 'SilentlyContinue'
        Write-ActivityLog 'Journal detaille desactive' -Level 'INFO'
    }
}

# Configuration d'execution transmise aux actions (derivee des parametres)
function Update-RuntimeConfig {
    $s = $script:Settings
    $script:Config = @{
        appRoot          = $script:AppRoot
        outputDirectory  = Resolve-OutputDirectory -AppRoot $script:AppRoot -Path $s.outputDirectory
        snapshotQuality  = [int]$s.snapshotQuality
        csvDelimiter     = $s.csvDelimiter
        csvEncoding      = $s.csvEncoding
        parallelism      = [int]$s.parallelism    # lu par Get-ToolkitParallelism
        # Formats des rapports (HTML par defaut) et en-tete des rapports HTML
        reportHtml       = [bool]$s.reports.html
        reportXlsx       = [bool]$s.reports.xlsx
        reportCsv        = [bool]$s.reports.csv
        companyName      = "$($s.branding.companyName)"
        appVersion       = "$script:AppVersion"
        timestampFiles   = [bool]$s.timestampFiles
        simulationMode   = [bool]$s.simulationMode
        retentionRequiredDays = [int]$s.retentionRequiredDays   # 0 = retention configuree
        lastExportPreset = $s.lastExportPreset
        logDirectory     = $script:ToolkitLogDirectory
        # Appele par l'export Hardware pour memoriser le prereglage utilise
        onPresetUsed     = {
            param([string]$PresetId)
            $script:Settings.lastExportPreset = $PresetId
            try { $script:Settings = Save-ToolkitSettings -AppRoot $script:AppRoot -Settings $script:Settings }
            catch { Write-Verbose "Prereglage non memorise : $_" }
            $script:Config.lastExportPreset = $PresetId
        }
    }
}
Update-RuntimeConfig

Remove-OldLogs -LogDirectory $script:Config.logDirectory -RetentionDays 30
Write-LogSessionHeader -Info (Get-ToolkitEnvironmentInfo -Lang $script:Lang) -Settings $script:Settings
Set-DebugLogging -Enabled ([bool]$script:Settings.debugLogging)

# ============================================================
# 3. MODULES ET CONNEXION
# ============================================================

$script:DependenciesPath = Join-Path $script:AppRoot 'Dependencies'
# Avec -Preconnected, le Launcher a deja decompresse et charge les modules embarques
if (-not $Preconnected) {
    Import-BundledModules -DependenciesPath $script:DependenciesPath `
        -Log { param($Message, $Level) Write-ActivityLog "Modules : $Message" -Level $(if ($Level) { $Level } else { 'INFO' }) } | Out-Null
}
else {
    # Meme processus que le Launcher : PSModulePath deja prefixe ; on le garantit quand meme
    Add-BundledModulePath -DependenciesPath $script:DependenciesPath
}

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms

$script:ServerName  = ''
$script:IsConnected = $false

function Connect-Toolkit {
    <#
    .SYNOPSIS
        Ouvre le dialogue de connexion Milestone. Retourne $true si connecte.
    #>
    $params = @{ ShowDialog = $true; AcceptEula = $true; Force = $true }
    # Auto-login desactive par defaut : un ancien serveur memorise et injoignable
    # bloquerait le demarrage sans laisser choisir un autre serveur.
    if (-not $script:Settings.autoConnect) { $params.DisableAutoLogin = $true }
    try {
        Connect-ManagementServer @params -ErrorAction Stop
        $script:IsConnected = $true
        $script:ServerName  = ''
        $version = ''
        try {
            $ms = Get-VmsManagementServer -ErrorAction Stop
            $script:ServerName = "$($ms.Name)"
            $version = "$($ms.Version)"
        }
        catch { Write-ToolkitErrorLog $_ -Context 'Lecture du serveur de gestion' -Level 'WARN' }
        Write-ActivityLog "Connecte au serveur Milestone '$($script:ServerName)' (version $version)" -Level 'INFO'
        return $true
    }
    catch {
        $script:IsConnected = $false
        Write-ToolkitErrorLog $_ -Context 'Connexion au serveur Milestone'
        # Phrase simple pour l'utilisateur ; le message technique reste accessible sous "Voir les details"
        $answer = Show-ToolkitMessage -Text ($script:T.App_ConnectFailedSimple + "`n`n" + $script:T.App_ConnectRetry) `
            -Title $script:T.App_ConnectFailedTitle -Buttons YesNo -Icon Error -Details $_.Exception.Message `
            -ConfirmLabel $script:T.App_BtnRetry -CancelLabel $script:T.UI_Cancel
        if ("$answer" -eq 'Yes') { return Connect-Toolkit }
        return $false
    }
}

# Premiere connexion : sans serveur, l'application n'a pas d'utilite.
# exit 0 (et non 1) : l'utilisateur a choisi de ne pas reessayer, ce n'est pas une
# erreur. Un code d'erreur ferait attendre le .bat sur une console masquee (invisible).
if ($Preconnected) {
    # Connexion deja faite dans le Launcher : on relit seulement le nom et la version du serveur
    $script:IsConnected = $true
    try {
        $ms = Get-VmsManagementServer -ErrorAction Stop
        $script:ServerName = "$($ms.Name)"
    }
    catch { Write-ToolkitErrorLog $_ -Context 'Lecture du serveur de gestion' -Level 'WARN' }
}
elseif (-not (Connect-Toolkit)) { exit 0 }

Hide-Console

# ============================================================
# 4. FENETRE
# ============================================================

$ui = Import-ToolkitWindow -Name 'MainWindow'
$script:Window = $ui.Window
$script:C      = $ui.Controls       # tous les controles nommes : $C.BtnSettings, $C.LogOutput...
$C = $script:C

# --- Textes traduits
# Controles dont le texte vient de la langue : nom du controle -> cle de traduction
$textKeys = [ordered]@{
    TxtNavHome = 'NV_Home'; TxtNavCameras = 'NV_Cameras'; TxtNavExports = 'NV_Exports'
    TxtNavChanges = 'NV_Changes'; TxtNavJournal = 'NV_Journal'; TxtBtnSettings = 'MW_BtnSettings'
    LblVersion = 'MW_Version'; SimulationText = 'MW_ModeEssai'
    UpdateSub = 'HM_UpdateSub'
    TxtNotAnalysedTitle = 'HM_NotAnalysedTitle'; TxtNotAnalysedBody = 'HM_NotAnalysedBody'
    TxtTasksTitle = 'HM_TasksTitle'; TxtTasksHint = 'HM_TasksHint'
    DbTitle = 'DB_Title'; DbIssuesTitle = 'HS_IssuesTitle'; DbPlaceholder = 'HS_NoIssues'; RingSub = 'HM_RingOnline'
    Kpi1Title = 'HS_CardCameras'; Kpi2Title = 'HS_CardOffline'; Kpi3Title = 'HM_KpiLicense'
    Kpi4Title = 'HS_CardServers'; Kpi5Title = 'HS_CardRetention'; Kpi6Title = 'HS_CardHardware'
    Kpi3Hint = 'DB_DetailHint'; Kpi4Hint = 'DB_DetailHint'; Kpi6Hint = 'DB_DetailHint'; DbLicProductsTitle = 'DB_LicProducts'
    DbHwColModel = 'HS_ColModel'; DbHwColHardware = 'HS_ColHardware'; DbHwColCameras = 'HS_ColCameras'; DbHwColOffline = 'HS_ColOffline'
    LblDetMac = 'CV_Mac'; LblDetHardware = 'CV_Hardware'
    LblDevModel = 'CV_ColModel'; LblDevServer = 'CV_ColServer'; LblDevAddress = 'CV_Address'; LblDevMac = 'CV_Mac'; LblDevCameras = 'DV_ColCameras'
    TxtCamTitle = 'CV_Title'; TxtCamEmptyTitle = 'CV_EmptyTitle'; TxtCamEmptyBody = 'CV_EmptyBody'
    TxtCamNoRows = 'CV_NoRows'; TxtDetTitle = 'CV_DetailTitle'; DetEmpty = 'CV_DetailNone'
    LblDetModel = 'CV_ColModel'; LblDetServer = 'CV_ColServer'; LblDetAddress = 'CV_Address'
    LblDetRetention = 'CV_ColRetention'; LblDetFirst = 'CV_FirstRec'; LblDetLast = 'CV_LastRec'
    TxtExTitle = 'EX_Title'; TxtExSub = 'EX_Sub'; TxtExGroupReports = 'EX_GroupReports'; TxtExGroupSnaps = 'EX_GroupSnaps'
    LblModeCapture = 'EX_CaptureMode'; LblOutputDirHeader = 'MW_LblOutputDir'; LblReportFmtHeader = 'RF_Header'; LblDate = 'MW_LblDate'; LblHeure = 'MW_LblHeure'
    TxtChTitle = 'CH_Title'; TxtChSub = 'CH_Sub'; TxtChWarn = 'CH_Warn'
    TagTextGroupByModel = 'HM_TagWrite'; TagTextAlarms = 'HM_TagWrite'; TagTextStreamCopy = 'HM_TagWrite'
    TxtJnTitle = 'MW_LblJournal'; TxtJournalHint = 'MW_JournalHint'
    TxtTaskPanelTitle = 'TK_PanelTitle'; TxtTaskPanelHint = 'TK_PanelHint'
    TxtHomeHelp = 'HM_PageHelp'; TxtCamHelp = 'CV_PageHelp'; TxtJnHelp = 'MW_JournalHelp'
}
foreach ($name in $textKeys.Keys) { $C[$name].Text = $script:T[$textKeys[$name]] }

# Boutons et cases : meme principe pour la propriete Content
$contentKeys = [ordered]@{
    BtnChangeServer = 'MW_BtnChangeServer'; BtnUpdateNotes = 'HM_UpdateNotes'; BtnUpdateDownload = 'HM_UpdateDownload'
    BtnAnalyse = 'HM_BtnAnalyse'; BtnCamAnalyse = 'HM_BtnAnalyse'; BtnDbRefresh = 'HM_BtnRerun'; BtnDbReport = 'HM_BtnClientReport'
    ChkDbRetention = 'DB_ChkRetention'; ChkDbRetention2 = 'DB_ChkRetention'; ChkDbMac = 'DB_ChkMac'; ChkDbMac2 = 'DB_ChkMac'
    BtnCamExport = 'CV_BtnExport'; BtnCamSnapshot = 'CV_BtnSnap'; BtnCamRefresh = 'CV_BtnRefresh'
    BtnCamCsv = 'CV_BtnCsv'
    BtnDetStreamSource = 'SC_BtnSource'; BtnStreamCancel = 'SC_BtnStop'; ChkStreamSettings = 'SC_ChkSettings'; ChkStreamLayout = 'SC_ChkLayout'
    ViewCameras = 'DV_ViewCameras'; ViewDevices = 'DV_ViewDevices'
    BtnOutputDir = 'MW_BtnOutputDir'; BtnOpenOutput = 'MW_BtnOpenOutput'
    ChkFmtHtml = 'RF_Html'; ChkFmtXlsx = 'RF_Xlsx'; ChkFmtCsv = 'RF_Csv'
    BtnClearLog = 'MW_BtnClearLog'; BtnLogFolder = 'MW_BtnLogFolder'; BtnDiagnostic = 'MW_BtnDiagnostic'
}
foreach ($name in $contentKeys.Keys) { $C[$name].Content = $script:T[$contentKeys[$name]] }
$C.BtnLogFolder.ToolTip  = $script:T.TT_LogFolder
$C.BtnDiagnostic.ToolTip = $script:T.TT_Diagnostic
$C.CamFilter.ToolTip     = $script:T.MW_TipSearch
# Raccourcis clavier rappeles dans les infobulles (voir PreviewKeyDown plus bas)
foreach ($btn in @($C.BtnAnalyse, $C.BtnDbRefresh, $C.BtnCamAnalyse, $C.BtnCamRefresh)) { $btn.ToolTip = $script:T.MW_TipAnalyse }
$C.BtnSettings.ToolTip   = $script:T.MW_TipSettings
$C.SnapshotMode.Items[0].Content = $script:T.MW_CbiLive
$C.SnapshotMode.Items[1].Content = $script:T.MW_CbiHistorique
$C.SimulationBanner.ToolTip = $script:T.MW_SimulationBanner
$C.NavChangesBadge.ToolTip  = $script:T.HM_TagWrite
$C.CamGrid.Columns[0].Header = $script:T.CV_ColName
$C.CamGrid.Columns[1].Header = $script:T.CV_ColState
$C.CamGrid.Columns[2].Header = $script:T.CV_ColModel
$C.CamGrid.Columns[3].Header = $script:T.CV_Address
$C.CamGrid.Columns[4].Header = $script:T.CV_ColServer
$C.CamGrid.Columns[5].Header = $script:T.CV_ColRetention
$C.DevGrid.Columns[0].Header = $script:T.DV_ColName
$C.DevGrid.Columns[1].Header = $script:T.CV_ColState
$C.DevGrid.Columns[2].Header = $script:T.CV_ColModel
$C.DevGrid.Columns[3].Header = $script:T.CV_Address
$C.DevGrid.Columns[4].Header = $script:T.DV_ColCameras
$C.DevGrid.Columns[5].Header = $script:T.CV_ColServer
$C.ViewDevices.ToolTip = $script:T.DV_ViewDevicesTip
foreach ($chk in @($C.ChkDbMac, $C.ChkDbMac2)) { $chk.ToolTip = $script:T.DB_ChkMacTip }
$C.BtnCamCsv.ToolTip = $script:T.CV_BtnCsvTip

# Accessibilite : boutons sans texte et elements de navigation (lus par les lecteurs d'ecran).
# Noms et aides viennent des fichiers de langue (jamais ecrits en dur dans le XAML).
function Set-AutomationName {
    param($Control, [string]$Name, [string]$HelpText)
    [System.Windows.Automation.AutomationProperties]::SetName($Control, $Name)
    if ($HelpText) { [System.Windows.Automation.AutomationProperties]::SetHelpText($Control, $HelpText) }
}
Set-AutomationName $C.BtnUpdateClose $script:T.HM_Dismiss
Set-AutomationName $C.BtnTasksHide   $script:T.TK_BtnHide
Set-AutomationName $C.BtnDbDetailClose $script:T.DB_DetailClose
Set-AutomationName $C.BtnKpiServers  $script:T.HS_CardServers $script:T.DB_DetailServersTitle
Set-AutomationName $C.BtnKpiHardware $script:T.HS_CardHardware $script:T.DB_DetailHardwareTitle
Set-AutomationName $C.BtnKpiLicenses $script:T.HM_KpiLicense $script:T.DB_DetailLicensesTitle
$C.BtnDbDetailClose.ToolTip = $script:T.DB_DetailClose
Set-AutomationName $C.CamFilter      $script:T.CV_FilterHint $script:T.MW_TipSearch
Set-AutomationName $C.SnapshotHour   $script:T.MW_AutoHour
Set-AutomationName $C.SnapshotMinute $script:T.MW_AutoMinute
Set-AutomationName $C.OutputDirText  $script:T.MW_AutoOutputDir
Set-AutomationName $C.BtnAnalyse     $script:T.HM_BtnAnalyse $script:T.MW_TipAnalyse
Set-AutomationName $C.CamGrid        $script:T.CV_Title
Set-AutomationName $C.BtnSettings    $script:T.MW_BtnSettings $script:T.MW_TipSettings
foreach ($pair in @(@('NavHome', 'NV_Home'), @('NavCameras', 'NV_Cameras'), @('NavExports', 'NV_Exports'),
                    @('NavChanges', 'NV_Changes'), @('NavJournal', 'NV_Journal'))) {
    Set-AutomationName $C[$pair[0]] $script:T[$pair[1]]
}

# --- Boutons d'action : titre + description + aide contextuelle (infobulle).
# Les memes actions sont proposees sur la page Exports/Modifications (cartes) ; les
# tuiles de l'accueil (TileDefs) et de la page Cameras reutilisent les memes fonctions.
$script:ActionDefs = @(
    @{ Btn = 'BtnSnapshotSelected'; Txt = 'TxtSnapshotSelected'; Desc = 'DescSnapshotSelected'; Label = 'MW_BtnSnapshotSel';    Tip = 'TT_SnapshotSel' }
    @{ Btn = 'BtnSnapshotAll';      Txt = 'TxtSnapshotAll';      Desc = 'DescSnapshotAll';      Label = 'MW_BtnSnapshotAll';    Tip = 'TT_SnapshotAll' }
    @{ Btn = 'BtnPtzSnapshot';      Txt = 'TxtPtzSnapshot';      Desc = 'DescPtzSnapshot';      Label = 'MW_BtnPtz';            Tip = 'TT_Ptz' }
    @{ Btn = 'BtnExportHardware';   Txt = 'TxtExportHardware';   Desc = 'DescExportHardware';   Label = 'MW_BtnExportHardware'; Tip = 'TT_ExportHW' }
    @{ Btn = 'BtnGroupByModel';     Txt = 'TxtGroupByModel';     Desc = 'DescGroupByModel';     Label = 'MW_BtnGroupByModel';   Tip = 'TT_GroupModel' }
    @{ Btn = 'BtnAlarms';           Txt = 'TxtAlarms';           Desc = 'DescAlarms';           Label = 'MW_BtnAlarms';         Tip = 'TT_Alarms' }
    @{ Btn = 'BtnStreamCopy';       Txt = 'TxtStreamCopy';       Desc = 'DescStreamCopy';       Label = 'MW_BtnStreamCopy';     Tip = 'TT_StreamCopy' }
    @{ Btn = 'BtnPlaybackReport';   Txt = 'TxtPlaybackReport';   Desc = 'DescPlaybackReport';   Label = 'MW_BtnPlaybackReport'; Tip = 'TT_Playback' }
    @{ Btn = 'BtnRecordingStats';   Txt = 'TxtRecordingStats';   Desc = 'DescRecordingStats';   Label = 'MW_BtnRecordingStats'; Tip = 'TT_RecStats' }
    @{ Btn = 'BtnLicenseInfo';      Txt = 'TxtLicenseInfo';      Desc = 'DescLicenseInfo';      Label = 'MW_BtnLicenseInfo';    Tip = 'TT_License' }
    @{ Btn = 'BtnGroupContent';     Txt = 'TxtGroupContent';     Desc = 'DescGroupContent';     Label = 'MW_BtnGroupContent';   Tip = 'TT_GroupContent' }
    # --- Sante (lecture seule)
    @{ Btn = 'BtnDetailedStatus';   Txt = 'TxtDetailedStatus';   Desc = 'DescDetailedStatus';   Label = 'MW_BtnDetailedStatus'; Tip = 'TT_DetailedStatus' }
    @{ Btn = 'BtnRetention';        Txt = 'TxtRetention';        Desc = 'DescRetention';        Label = 'MW_BtnRetention';      Tip = 'TT_Retention' }
)
foreach ($def in $script:ActionDefs) {
    $C[$def.Txt].Text    = $script:T[$def.Label]
    $C[$def.Desc].Text   = $script:T[$def.Tip]
    $C[$def.Btn].Content = $script:T.MW_BtnLaunch
    $C[$def.Btn].ToolTip = $script:T[$def.Tip]
    Set-AutomationName $C[$def.Btn] ("{0} - {1}" -f $script:T.MW_BtnLaunch, $script:T[$def.Label]) $script:T[$def.Tip]
}

# Tuiles "Taches courantes" de l'accueil
$script:TileDefs = @(
    @{ Tile = 'TileExportHW';      Title = 'MW_BtnExportHardware'; Desc = 'HM_TileExportDesc'; Tip = 'TT_ExportHW';   Write = $false }
    @{ Tile = 'TileSnapshots';     Title = 'HM_TileSnap';          Desc = 'HM_TileSnapDesc';   Tip = 'TT_SnapshotAll'; Write = $false }
    @{ Tile = 'TileReport';        Title = 'HM_BtnClientReport';   Desc = 'HM_TileReportDesc'; Tip = 'DB_NoData';      Write = $false }
    @{ Tile = 'TileGroupByModel';  Title = 'MW_BtnGroupByModel';   Desc = 'HM_TileGroupDesc';  Tip = 'TT_GroupModel';  Write = $true }
    @{ Tile = 'TileAlarms';        Title = 'MW_BtnAlarms';         Desc = 'HM_TileAlarmDesc';  Tip = 'TT_Alarms';      Write = $true }
    @{ Tile = 'TileGroupContent';  Title = 'MW_BtnGroupContent';   Desc = 'HM_TileGroupContentDesc'; Tip = 'TT_GroupContent'; Write = $false }
    # --- Sante (lecture seule)
    @{ Tile = 'TileDetailedStatus'; Title = 'MW_BtnDetailedStatus'; Desc = 'HM_TileDetailedStatusDesc'; Tip = 'TT_DetailedStatus'; Write = $false }
    @{ Tile = 'TileRetention';      Title = 'MW_BtnRetention';      Desc = 'HM_TileRetentionDesc';      Tip = 'TT_Retention';      Write = $false }
)
foreach ($def in $script:TileDefs) {
    $C["Txt$($def.Tile)"].Text  = $script:T[$def.Title]
    $C["Desc$($def.Tile)"].Text = $script:T[$def.Desc]
    $C["Tag$($def.Tile)"].Text  = if ($def.Write) { $script:T.HM_TagWrite } else { $script:T.HM_TagRead }
    $C[$def.Tile].ToolTip       = $script:T[$def.Tip]
    Set-AutomationName $C[$def.Tile] ("{0} - {1}" -f $script:T[$def.Title], $script:T[$def.Desc]) $script:T[$def.Tip]
}
# Le rapport client n'a pas encore de donnees au demarrage : son aide devient utile apres l'analyse
$C.TileReport.ToolTip = $script:T.HM_TileReportDesc

# Boutons actifs seulement si le serveur est connecte (actions) ; boutons d'analyse
$script:ActionButtons  = @($script:ActionDefs | ForEach-Object { $C[$_.Btn] }) +
    @($script:TileDefs | Where-Object { $_.Tile -ne 'TileReport' } | ForEach-Object { $C[$_.Tile] }) +
    @($C.BtnCamExport, $C.BtnCamSnapshot)
$script:AnalyseButtons = @($C.BtnAnalyse, $C.BtnDbRefresh, $C.BtnCamRefresh, $C.BtnCamAnalyse)

# Tous les boutons desactives pendant une action (mode classique) ou sans connexion
$script:BusyButtons = $script:ActionButtons + $script:AnalyseButtons +
    @($C.BtnDbReport, $C.TileReport, $C.BtnChangeServer, $C.BtnSettings)

$C.LogOutput.Document.Blocks.Clear()
$C.LogOutput.Document.PagePadding = [System.Windows.Thickness]::new(16, 12, 16, 12)
$C.SnapshotDate.SelectedDate = [datetime]::Today.AddDays(-1)

# --- Navigation : une page visible a la fois (les pages sont des panneaux superposes)
$script:Pages    = [ordered]@{ Home = 'PageHome'; Cameras = 'PageCameras'; Exports = 'PageExports'; Changes = 'PageChanges'; Journal = 'PageJournal' }
$script:NavItems = [ordered]@{ Home = 'NavHome';  Cameras = 'NavCameras';  Exports = 'NavExports';  Changes = 'NavChanges';  Journal = 'NavJournal' }
foreach ($key in $script:NavItems.Keys) { $C[$script:NavItems[$key]].Tag = $key }

function Show-Page {
    param([Parameter(Mandatory)] [string]$Name)
    foreach ($key in $script:Pages.Keys) {
        $C[$script:Pages[$key]].Visibility = if ($key -eq $Name) { 'Visible' } else { 'Collapsed' }
    }
    $nav = $C[$script:NavItems[$Name]]
    if (-not $nav.IsChecked) { $nav.IsChecked = $true }
    $script:CurrentPage = $Name    # memorise a la fermeture (parametre window.lastPage)
    if ($Name -eq 'Journal') { $script:LogScrollPending = $true }   # defilement en bas au prochain tick (apres mise en page)
}

# --- Elements qui dependent des parametres (rappele apres la fenetre Parametres)
function Update-SettingsView {
    $company = $script:Settings.branding.companyName
    $script:Window.Title = if ($company) { "$($script:T.MW_AppTitle)  -  $company" } else { $script:T.MW_AppTitle }
    $C.CompanyText.Text       = if ($company) { "- $company" } else { '' }
    $C.CompanyText.Visibility = if ($company) { 'Visible' } else { 'Collapsed' }
    $C.OutputDirText.Text     = $script:Config.outputDirectory
    $C.OutputDirText.ToolTip  = $script:Config.outputDirectory
    # Cases du format des rapports (page Exports) : reflet des parametres
    $script:SyncingFormats = $true
    try {
        $C.ChkFmtHtml.IsChecked = [bool]$script:Settings.reports.html
        $C.ChkFmtXlsx.IsChecked = [bool]$script:Settings.reports.xlsx
        $C.ChkFmtCsv.IsChecked  = [bool]$script:Settings.reports.csv
    }
    finally { $script:SyncingFormats = $false }
    $C.SimulationBanner.Visibility = if ($script:Settings.simulationMode) { 'Visible' } else { 'Collapsed' }
    $C.TxtChSim.Text = if ($script:Settings.simulationMode) { $script:T.CH_SimOn } else { $script:T.CH_SimOff }
    $retention = [bool]$script:Settings.dashboard.includeRetention
    $C.ChkDbRetention.IsChecked  = $retention
    $C.ChkDbRetention2.IsChecked = $retention
    $mac = [bool]$script:Settings.dashboard.includeMac
    $C.ChkDbMac.IsChecked  = $mac
    $C.ChkDbMac2.IsChecked = $mac
}

function Update-ConnectionView {
    if ($script:IsConnected) {
        $C.StatusIndicator.Fill = New-SolidBrush '#0F7B0F'
        $C.StatusText.Text = if ($script:ServerName) { $script:T.CN_Connected -f $script:ServerName } else { $script:T.MW_StatusConnected }
    }
    else {
        $C.StatusIndicator.Fill = New-SolidBrush '#B3261E'
        $C.StatusText.Text = $script:T.MW_StatusDisconnected
    }
    $C.StatusText.ToolTip = $C.StatusText.Text
    foreach ($btn in $script:ActionButtons) { $btn.IsEnabled = $script:IsConnected }
    foreach ($btn in $script:AnalyseButtons) { $btn.IsEnabled = $script:IsConnected }
    Update-HomeHeader
}

function Update-HomeHeader {
    # Titre de l'accueil : nom du serveur ; sous-titre : taille du parc si deja analyse
    $C.TxtSiteTitle.Text = if ($script:ServerName) { $script:ServerName } else { $script:T.MW_AppTitle }
    $sum = $script:DashboardSummary
    $C.TxtSiteSub.Text = if ($sum) { $script:T.HM_SiteSub -f $sum.Cameras.Enabled, $sum.RecordingServers }
                         elseif ($script:IsConnected -and $script:ServerName) { $script:T.HM_SiteSubNone -f $script:ServerName }
                         else { '' }
}

$script:DashboardSummary = $null
$script:DashboardData    = $null
$script:CameraRows       = @()
$script:DeviceRows       = @()
$script:PrevAnalysis     = $null    # derniere analyse d'un serveur precedent (affichee en gris)

Update-SettingsView
Update-ConnectionView
# Derniere page ouverte (valeur deja validee par Test-ToolkitSettings)
Show-Page $(if ($script:Settings.window.lastPage) { $script:Settings.window.lastPage } else { 'Home' })

# --- Taille et position de la fenetre : restaurees si l'ecran le permet
function Restore-MainWindowPlacement {
    try {
        $areas = @(Get-ToolkitScreenWorkAreas)
        $p = Get-SafeWindowPlacement -Saved $script:Settings.window -WorkAreas $areas
        if ($p) {
            $script:Window.WindowStartupLocation = 'Manual'
            $script:Window.Left   = $p.Left
            $script:Window.Top    = $p.Top
            $script:Window.Width  = $p.Width
            $script:Window.Height = $p.Height
            if ($p.Maximized) { $script:Window.WindowState = 'Maximized' }
        }
        elseif ($areas.Count -gt 0) {
            # Premier lancement : la taille par defaut (1280 x 800) ne doit pas depasser l'ecran
            $script:Window.Width  = [Math]::Min($script:Window.Width, $areas[0].Width)
            $script:Window.Height = [Math]::Min($script:Window.Height, $areas[0].Height)
        }
    }
    catch { Write-ToolkitErrorLog $_ -Context 'Restauration de la position de la fenetre' -Level 'WARN' }
}

function Save-MainWindowPlacement {
    try {
        $w = $script:Window
        # En plein ecran ou reduite, RestoreBounds donne la taille "normale" a restaurer
        $b = if ($w.WindowState -eq 'Normal') { [System.Windows.Rect]::new($w.Left, $w.Top, $w.ActualWidth, $w.ActualHeight) } else { $w.RestoreBounds }
        if ($b.IsEmpty -or $b.Width -le 0) { return }
        $script:Settings.window.left      = [int]$b.Left
        $script:Settings.window.top       = [int]$b.Top
        $script:Settings.window.width     = [int]$b.Width
        $script:Settings.window.height    = [int]$b.Height
        $script:Settings.window.maximized = ($w.WindowState -eq 'Maximized')
        $script:Settings.window.lastPage  = if ($script:CurrentPage) { $script:CurrentPage } else { 'Home' }
        $script:Settings = Save-ToolkitSettings -AppRoot $script:AppRoot -Settings $script:Settings
    }
    catch { Write-ToolkitErrorLog $_ -Context 'Memorisation de la position de la fenetre' -Level 'WARN' }
}
Restore-MainWindowPlacement

# ============================================================
# 5. JOURNAL ET EXECUTION DES ACTIONS
# ============================================================
# Deux modes d'execution (voir src/Core/BackgroundTask.ps1) :
#   - arriere-plan (par defaut) : l'action tourne dans un second runspace, la fenetre
#     reste utilisable ; une minuterie relit les messages et la progression ;
#   - classique (parametre "backgroundTasks" decoche, ou moteur indisponible) :
#     l'action tourne sur le fil de la fenetre, comme avant la v5.1.
# Les actions sont mises en file d'attente : une seule tourne a la fois.

$script:CancelRequested     = $false
$script:ClassicTimedOut     = $false
# Mode classique : l'action consulte ce bloc entre deux elements. C'est aussi la qu'on
# applique le delai maximal (aucun arret force possible sur le fil de la fenetre).
$script:IsCancelled         = {
    if (-not $script:CancelRequested -and $script:UiThreadTaskRunning -and $script:TaskChrono -and
        (Get-ToolkitTaskWatchdogAction -ElapsedSeconds $script:TaskChrono.Elapsed.TotalSeconds `
            -TimeoutMinutes ([int]$script:Settings.taskTimeoutMinutes) -CancelElapsedSeconds $null) -eq 'Timeout') {
        $script:CancelRequested = $true
        $script:ClassicTimedOut = $true
        Write-UILog ($script:T.TK_TimeoutCancel -f [int]$script:Settings.taskTimeoutMinutes) 'WARN'
    }
    $script:CancelRequested
}
$script:LastUIPump          = 0
$script:LastActionOutput    = $null
$script:UiThreadTaskRunning = $false   # vrai pendant une action en mode classique

# Couleurs du journal : lisibles sur le fond clair de la page Journal
$script:LogBrushes = @{
    ERROR   = New-SolidBrush '#B3261E'
    WARN    = New-SolidBrush '#9A5B00'
    SUCCESS = New-SolidBrush '#0F7B0F'
    ACTION  = New-SolidBrush '#005FB8'
    INFO    = New-SolidBrush '#1B1F24'
    PROGRESS = New-SolidBrush '#5F6368'
}
# Ligne "vivante" du journal : reecrite par chaque message PROGRESS, figee des qu'une
# ligne normale arrive (la suivante repart en dessous)
$script:LogLiveRun = $null

$script:LogScrollPending = $false
function Invoke-LogAutoScroll {
    # Fait defiler le journal en bas s'il y a des lignes nouvelles et que la page est visible
    if (-not $script:LogScrollPending -or $C.PageJournal.Visibility -ne 'Visible') { return }
    $script:LogScrollPending = $false
    $C.LogOutput.ScrollToEnd()
}

function Write-UILog {
    <#
    .PARAMETER NoFile
        Message deja ecrit dans le fichier journal (par le fil d'arriere-plan).
    .PARAMETER NoErrorDetail
        Ne pas ajouter le detail de la derniere erreur PowerShell de CE fil
        (l'erreur a eu lieu dans l'autre fil et y a deja ete journalisee).
    .PARAMETER ErrorRecord
        Erreur a detailler dans le fichier (prioritaire sur la detection automatique).
    #>
    param([string]$Message, [string]$Level = 'INFO', [switch]$NoFile, [switch]$NoErrorDetail, $ErrorRecord)

    if ($Level -eq 'PROGRESS') {
        $text = "[$(Get-Date -Format 'HH:mm:ss')] $([char]0x27F3) $Message"
        if ($script:LogLiveRun) { $script:LogLiveRun.Text = $text }
        else {
            $script:LogLiveRun = [System.Windows.Documents.Run]::new($text)
            $script:LogLiveRun.Foreground = $script:LogBrushes.PROGRESS
            $livePara = [System.Windows.Documents.Paragraph]::new($script:LogLiveRun)
            $livePara.Margin     = [System.Windows.Thickness]::new(0)
            $livePara.LineHeight = 20
            $C.LogOutput.Document.Blocks.Add($livePara)
        }
        $script:LogScrollPending = $true
        if ($script:UiThreadTaskRunning) {
            $now = [Environment]::TickCount
            if (($now - $script:LastUIPump) -ge 50) {
                $script:LastUIPump = $now
                Invoke-LogAutoScroll
                [System.Windows.Threading.Dispatcher]::CurrentDispatcher.Invoke(
                    [System.Windows.Threading.DispatcherPriority]::Render, [Action]{})
            }
        }
        if (-not $NoFile) { Write-ActivityLog -Message $Message -Level 'DEBUG' -LogDirectory $script:Config.logDirectory }
        return
    }
    # Une ligne normale fige la ligne vivante a sa place
    $script:LogLiveRun = $null

    $run = [System.Windows.Documents.Run]::new("[$(Get-Date -Format 'HH:mm:ss')] $Message")
    $run.Foreground = if ($script:LogBrushes.ContainsKey($Level)) { $script:LogBrushes[$Level] } else { $script:LogBrushes.INFO }
    $para = [System.Windows.Documents.Paragraph]::new($run)
    $para.Margin     = [System.Windows.Thickness]::new(0)
    $para.LineHeight = 20
    $blocks = $C.LogOutput.Document.Blocks
    $blocks.Add($para)
    if ($blocks.Count -gt 2000) { $blocks.Remove($blocks.FirstBlock) }
    # Defilement : une seule fois par lot de lignes (minuterie), seulement si le Journal est
    # affiche ; en mode classique, a chaque rafraichissement force ci-dessous.
    $script:LogScrollPending = $true

    # Mode classique uniquement : l'action occupe le fil de la fenetre, on laisse
    # WPF redessiner (~20 fois/seconde). Inutile en arriere-plan.
    if ($script:UiThreadTaskRunning) {
        $now = [Environment]::TickCount
        if (($now - $script:LastUIPump) -ge 50) {
            $script:LastUIPump = $now
            Invoke-LogAutoScroll
            [System.Windows.Threading.Dispatcher]::CurrentDispatcher.Invoke(
                [System.Windows.Threading.DispatcherPriority]::Render, [Action]{})
        }
    }

    # Erreur la plus recente a l'instant de CETTE ligne, memorisee en fin de fonction :
    # seule une erreur apparue DEPUIS la ligne precedente peut etre rattachee a un message.
    $latestError = if ($global:Error.Count -gt 0) { $global:Error[0] } else { $null }
    $errorMark = $script:UILogErrorMark
    $script:UILogErrorMark = $latestError

    if ($NoFile) { return }
    $fileLevel = if ($Level -in 'ACTION', 'INFO') { 'INFO' } else { $Level }
    Write-ActivityLog -Message $Message -Level $fileLevel -LogDirectory $script:Config.logDirectory

    # Les actions signalent leurs erreurs par un simple message ("ERREUR : ...").
    # Pour le diagnostic, on ajoute dans le fichier le detail technique de l'erreur
    # PowerShell correspondante (type, ligne, pile d'appels). Sans -ErrorRecord, on ne
    # prend $Error[0] que s'il est NOUVEAU : une vieille erreur deja traitee (ou sans
    # rapport) serait trompeuse dans le journal.
    if ($Level -ne 'ERROR' -or $NoErrorDetail) { return }
    if ($ErrorRecord) {
        if (-not [object]::ReferenceEquals($ErrorRecord, $script:LastLoggedError)) {
            Write-ToolkitErrorLog $ErrorRecord -Context 'Detail de l erreur'
        }
        return
    }
    if ($latestError -and -not [object]::ReferenceEquals($latestError, $errorMark) -and
        -not [object]::ReferenceEquals($latestError, $script:LastLoggedError)) {
        Write-ToolkitErrorLog $latestError -Context 'Derniere erreur PowerShell enregistree'
    }
}
# Les erreurs deja presentes au demarrage ne seront jamais rattachees a un message
$script:UILogErrorMark = if ($global:Error.Count -gt 0) { $global:Error[0] } else { $null }

# Callback transmis aux actions en mode classique : la couleur depend du prefixe.
# (En arriere-plan, le runspace definit son propre $logCallback.)
$logCallback = {
    param([string]$Message)
    Write-UILog -Message $Message -Level (Get-ToolkitMessageLevel $Message)
    $running = Get-RunningToolkitTask -Queue $script:TaskQueue
    if ($running) { Set-ToolkitTaskActivity -Target $running -Message $Message }
}

function Set-UIProgress {
    # La progression s'affiche dans le panneau "Taches en cours" : on la memorise sur la
    # tache en cours (en arriere-plan la minuterie l'a deja fait, en mode classique c'est ici).
    param([int]$Current, [int]$Total)
    $running = Get-RunningToolkitTask -Queue $script:TaskQueue
    if ($running -and $Total -gt 0) { $running.Progress = $Current; $running.Total = $Total }
    Update-TaskPanel
}

$script:ReportProgress = {
    param([int]$Current, [int]$Total)
    $running = Get-RunningToolkitTask -Queue $script:TaskQueue
    if ($running) { $running.LastActivityAt = Get-Date }
    Set-UIProgress -Current $Current -Total $Total
    Update-UiNow
}

# Element en cours (mode classique) : ligne vivante du journal
$script:ReportItem = {
    param([string]$Text)
    $running = Get-RunningToolkitTask -Queue $script:TaskQueue
    if ($running) { Set-ToolkitTaskActivity -Target $running -Message $Text }
    Write-UILog -Message $Text -Level 'PROGRESS'
}

# Etape en cours (mode classique ; en arriere-plan, le runspace a la sienne) : $null = effacer
$script:ReportStep = {
    param([string]$Text)
    $running = Get-RunningToolkitTask -Queue $script:TaskQueue
    if (-not $running) { return }
    if ($Text) { Set-ToolkitTaskActivity -Target $running -Step $Text }
    else { Set-ToolkitTaskActivity -Target $running -ClearStep }
    if ($script:UiThreadTaskRunning) { Update-TaskPanel; Update-UiNow }
}

# --- File d'attente et moteur d'arriere-plan
$script:TaskQueue       = New-ToolkitTaskQueue
$script:TaskEngine      = $null     # moteur (runspace) ; $null tant qu'il n'est pas demarre
$script:BgFallback      = $false    # $true : moteur inutilisable, memorise pour la session
$script:TaskDispatching = $false
$script:InTaskTick      = $false

function Test-BackgroundMode {
    [bool]$script:Settings.backgroundTasks -and -not $script:BgFallback
}

function Copy-SettingsForTask {
    # Copie profonde : le fil d'arriere-plan ne doit pas lire un objet modifie en meme temps
    Merge-Settings -Base (Get-DefaultSettings) -Override $script:Settings
}

function Switch-ToClassicMode {
    param([string]$Reason)
    $script:BgFallback = $true
    if ($script:TaskEngine) { Stop-ToolkitTaskEngine -Engine $script:TaskEngine; $script:TaskEngine = $null }
    Write-UILog ($script:T.TK_FallbackWarn -f $Reason) 'WARN'
    # La sonde a pu echouer parce que la connexion elle-meme est tombee : on verifie
    # depuis la fenetre pour donner la bonne consigne a l'utilisateur.
    try { Get-VmsManagementServer -ErrorAction Stop | Out-Null }
    catch {
        Write-ToolkitErrorLog $_ -Context 'Verification de la connexion apres echec du moteur' -Level 'WARN'
        Write-UILog $script:T.TK_ConnectionLost 'WARN'
    }
}

function Start-BackgroundEngine {
    <#
    .SYNOPSIS
        Demarre le runspace d'arriere-plan s'il n'existe pas (chargement des scripts,
        des modules et sonde de connexion : quelques secondes, sans figer la fenetre).
    #>
    if ($script:TaskEngine -and $script:TaskEngine.Phase -in 'Init', 'Ready', 'Running') { return }
    try {
        $modules = Get-ToolkitModuleImportPath -Name @((Get-RequiredModules).Name)
        $vars = @{
            AppRoot             = $script:AppRoot
            SrcPath             = $script:SrcPath
            Lang                = $script:Lang
            ToolkitLogDirectory = $script:ToolkitLogDirectory
            LogSessionId        = $script:LogSessionId
            LogDebugEnabled     = [bool]$script:LogDebugEnabled
            DependenciesPath    = $script:DependenciesPath
            ServerName          = $script:ServerName
            # Handle de la fenetre principale : les boites de dialogue du fil d'arriere-plan
            # s'y rattachent (jamais cachees derriere la fenetre)
            ToolkitOwnerHandle  = [long]$script:ToolkitOwnerHandle
            Settings            = (Copy-SettingsForTask)
            Config              = (ConvertTo-ToolkitTaskConfig -Config $script:Config)
        }
        $params = @{
            SrcPath          = $script:SrcPath
            LangName         = $script:Lang
            CoreFiles        = $script:TaskCoreFiles
            ActionFiles      = $script:ActionFiles
            ModulePaths      = $modules
            DependenciesPath = $script:DependenciesPath
            Probe            = $true
        }
        Write-ActivityLog ("Moteur d'arriere-plan : demarrage (modules : {0})" -f ($modules -join ', ')) -Level 'DEBUG'
        $script:EngineStartClock = [System.Diagnostics.Stopwatch]::StartNew()
        $script:TaskEngine = Start-ToolkitTaskEngine -InitScript (Get-ToolkitTaskInitScript) -InitParameters $params -Variables $vars
    }
    catch {
        Write-ToolkitErrorLog $_ -Context "Demarrage du moteur d'arriere-plan" -Level 'WARN'
        Switch-ToClassicMode -Reason $_.Exception.Message
    }
}

function Update-TaskEngineMode {
    # Applique le parametre backgroundTasks (il peut changer dans la fenetre Parametres)
    if (Test-BackgroundMode) { Start-BackgroundEngine }
    elseif ($script:TaskEngine -and $script:TaskEngine.Phase -ne 'Running') {
        Stop-ToolkitTaskEngine -Engine $script:TaskEngine
        $script:TaskEngine = $null
    }
}

function Update-TaskView {
    <#
    .SYNOPSIS
        Etat des boutons et panneau "Taches en cours" selon la file d'attente.
        En arriere-plan, les boutons d'action restent actifs (nouvelle action = file
        d'attente). Seuls sont grises : "Changer de serveur" pendant une tache et
        l'analyse si une analyse est deja prevue.
    #>
    if ($script:UiThreadTaskRunning) { Update-TaskPanel; return }   # mode classique : Set-UIBusy a tout grise
    $pending = Test-ToolkitTaskPending -Queue $script:TaskQueue
    foreach ($btn in $script:ActionButtons) { $btn.IsEnabled = $script:IsConnected }
    $analysePending = Test-ToolkitTaskPending -Queue $script:TaskQueue -Kind 'Dashboard'
    foreach ($btn in $script:AnalyseButtons) { $btn.IsEnabled = $script:IsConnected -and -not $analysePending }
    $C.BtnChangeServer.IsEnabled = -not $pending
    $C.BtnDbReport.IsEnabled     = $true
    $C.TileReport.IsEnabled      = $true
    $C.BtnSettings.IsEnabled     = $true
    Update-TaskPanel
}

# ------------------------------------------------------------------
# Panneau flottant "Taches en cours" (en bas a droite du contenu)
# ------------------------------------------------------------------
$script:TaskViews     = @{}                                       # Id de tache -> vue (controles)
$script:HiddenTaskIds = [System.Collections.Generic.HashSet[int]]::new()   # taches terminees masquees
$script:TaskItemXaml  = @'
<Border xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        BorderBrush="{DynamicResource LBg}" BorderThickness="0,1,0,0" Margin="0,10,0,0" Padding="0,8,0,0">
    <StackPanel>
        <DockPanel>
            <TextBlock x:Name="DetailText" DockPanel.Dock="Right" FontSize="12" Foreground="{DynamicResource LTextMuted}"
                       VerticalAlignment="Center" Margin="8,0,0,0"/>
            <Path x:Name="IcoDone" Data="M3,8 L7,12 L13,4" Stroke="{DynamicResource LOk}" StrokeThickness="2" Width="14" Height="14"
                  Stretch="Uniform" Margin="0,0,8,0" VerticalAlignment="Center" Visibility="Collapsed"/>
            <Path x:Name="IcoFail" Data="M4,4 L12,12 M12,4 L4,12" Stroke="{DynamicResource LError}" StrokeThickness="2" Width="12" Height="12"
                  Stretch="Uniform" Margin="0,0,8,0" VerticalAlignment="Center" Visibility="Collapsed"/>
            <TextBlock x:Name="NameText" TextTrimming="CharacterEllipsis"/>
        </DockPanel>
        <ProgressBar x:Name="Bar" Height="4" Margin="0,6,0,6" BorderThickness="0" Minimum="0" Maximum="100"
                     Background="{DynamicResource LBorder}" Foreground="{DynamicResource LAccent}"/>
        <TextBlock x:Name="LiveText" FontSize="12" Foreground="{DynamicResource LTextSoft}" TextWrapping="Wrap"
                   MaxHeight="48" TextTrimming="CharacterEllipsis" Margin="0,0,0,4" Visibility="Collapsed"/>
        <DockPanel>
            <Button x:Name="ActBtn" DockPanel.Dock="Right" Style="{DynamicResource LLinkButton}" Visibility="Collapsed" Margin="8,0,0,0"/>
            <TextBlock x:Name="StateText" FontSize="13" Foreground="{DynamicResource LTextMuted}" TextTrimming="CharacterEllipsis"/>
        </DockPanel>
    </StackPanel>
</Border>
'@

function New-TaskPanelItem {
    $root = [System.Windows.Markup.XamlReader]::Parse($script:TaskItemXaml)
    $view = @{
        Root = $root; Status = ''; Cancelling = $false; HasOutput = $false
        NameText = $root.FindName('NameText'); DetailText = $root.FindName('DetailText')
        IcoDone = $root.FindName('IcoDone'); IcoFail = $root.FindName('IcoFail')
        Bar = $root.FindName('Bar'); ActBtn = $root.FindName('ActBtn'); StateText = $root.FindName('StateText')
        LiveText = $root.FindName('LiveText'); Stale = $false
    }
    # Le clic lit l'action a faire dans Tag (mise a jour a chaque changement d'etat)
    $view.ActBtn.Add_Click({
        param($eventSource, $e)
        [void]$e
        Invoke-TaskPanelAction -Action $eventSource.Tag
    })
    return $view
}

function Update-TaskPanel {
    <#
    .SYNOPSIS
        Synchronise le panneau avec la file : taches en attente / en cours, puis les
        dernieres taches terminees (jusqu'a ce qu'on les masque ou qu'elles expirent).
        Appele a chaque changement et par la minuterie : les controles existants sont
        mis a jour sur place (pas de reconstruction, donc les clics ne sont pas perdus).
    #>
    $now   = Get-Date
    $tasks = @(Get-ToolkitTaskState -Queue $script:TaskQueue)
    $show  = [System.Collections.Generic.List[object]]::new()
    $finished = [System.Collections.Generic.List[object]]::new()

    foreach ($t in $tasks) {
        if ($t.Status -in 'Queued', 'Running') { $show.Add($t); continue }
        if ($t.Status -eq 'Cancelled' -and -not $t.StartedAt) { continue }   # retiree de la file avant de tourner
        if ($script:HiddenTaskIds.Contains([int]$t.Id)) { continue }
        $view = $script:TaskViews[[int]$t.Id]
        $hasOutput = if ($view -and $view.Status -eq $t.Status) { $view.HasOutput }
                     else { [bool]($t.OutputPath -and (Test-Path -LiteralPath $t.OutputPath)) }
        # Duree d'affichage : longue si un resultat est a ouvrir, courte sinon
        $limit = if ($hasOutput) { 600 } elseif ($t.Status -eq 'Done') { 20 } else { 60 }
        $age = if ($t.EndedAt) { ($now - $t.EndedAt).TotalSeconds } else { 0 }
        if ($age -le $limit) { $finished.Add($t) }
        else { [void]$script:HiddenTaskIds.Add([int]$t.Id) }   # expiree : plus jamais reevaluee
    }
    # Au plus 3 taches terminees (les plus recentes)
    $skip = [Math]::Max(0, $finished.Count - 3)
    for ($i = $skip; $i -lt $finished.Count; $i++) { $show.Add($finished[$i]) }

    # Retire les vues qui ne sont plus affichees
    $wanted = @{}
    foreach ($t in $show) { $wanted[[int]$t.Id] = $true }
    foreach ($id in @($script:TaskViews.Keys)) {
        if (-not $wanted.ContainsKey($id)) {
            $C.TaskList.Children.Remove($script:TaskViews[$id].Root)
            $script:TaskViews.Remove($id)
        }
    }

    foreach ($t in $show) {
        $id = [int]$t.Id
        if (-not $script:TaskViews.ContainsKey($id)) {
            $script:TaskViews[$id] = New-TaskPanelItem
            [void]$C.TaskList.Children.Add($script:TaskViews[$id].Root)
        }
        $v = $script:TaskViews[$id]
        $v.NameText.Text = $t.Name
        $v.NameText.ToolTip = $t.Name

        $cancelling = ($t.Status -eq 'Running' -and $script:CancelRequested)
        if ($v.Status -ne $t.Status -or $v.Cancelling -ne $cancelling) {
            # Changement d'etat : textes, icones et action du lien
            $v.Status = $t.Status; $v.Cancelling = $cancelling
            $v.IcoDone.Visibility = if ($t.Status -eq 'Done') { 'Visible' } else { 'Collapsed' }
            $v.IcoFail.Visibility = if ($t.Status -in 'Failed', 'Cancelled') { 'Visible' } else { 'Collapsed' }
            $v.Bar.Visibility     = if ($t.Status -in 'Queued', 'Running') { 'Visible' } else { 'Collapsed' }
            $v.Bar.IsIndeterminate = ($t.Status -eq 'Queued') -or ($t.Status -eq 'Running' -and $t.Total -le 0)
            $v.HasOutput = [bool]($t.OutputPath -and (Test-Path -LiteralPath $t.OutputPath))
            $v.StateText.Text = switch ($t.Status) {
                'Queued'    { $script:T.TK_StateQueued }
                'Running'   { if ($cancelling) { $script:T.MW_StatusCancelling } else { $script:T.TK_StateRunning } }
                'Done'      { $script:T.TK_StateDone }
                'Cancelled' { $script:T.TK_StateCancelled }
                default     { $script:T.TK_StateFailed }
            }
            $v.StateText.ToolTip = if ($t.Status -eq 'Failed') { "$($t.Error)" } else { $null }
            $v.DetailText.Text = ''
            if (($t.Status -in 'Queued', 'Running') -and -not $cancelling) {
                $v.ActBtn.Content    = $script:T.MW_BtnCancel
                $v.ActBtn.Tag        = @{ Kind = 'Cancel'; Id = $t.Id }
                $v.ActBtn.Visibility = 'Visible'
                Set-AutomationName $v.ActBtn ("{0} - {1}" -f $script:T.MW_BtnCancel, $t.Name)
            }
            elseif ($v.HasOutput) {
                $v.ActBtn.Content    = $script:T.TK_BtnOpen
                $v.ActBtn.Tag        = @{ Kind = 'Open'; Path = $t.OutputPath }
                $v.ActBtn.ToolTip    = $t.OutputPath
                $v.ActBtn.Visibility = 'Visible'
                Set-AutomationName $v.ActBtn ("{0} - {1}" -f $script:T.TK_BtnOpen, $t.Name)
            }
            else { $v.ActBtn.Visibility = 'Collapsed' }
        }

        if ($t.Status -eq 'Running') {
            $live = Get-ToolkitTaskLiveInfo -Task $t -Now $now
            if ($t.Total -gt 0) {
                $v.Bar.IsIndeterminate = $false
                $v.Bar.Maximum = [double]$t.Total
                $v.Bar.Value   = [double]$t.Progress
                $v.DetailText.Text = if ($live.Eta) { "$($live.Progress) · $($script:T.TK_LiveEta -f $live.Eta)" } else { $live.Progress }
            }
            else { $v.Bar.IsIndeterminate = $true }
            if (-not $cancelling) { $v.StateText.Text = $script:T.TK_LiveRunning -f $live.Elapsed }
            # Ce que fait le script en ce moment, et s'il n'a rien dit depuis longtemps
            $text = if ($live.Activity) {
                if ($live.StepSince) { "$($live.Activity) ($($live.StepSince))" } else { $live.Activity }
            } else { '' }
            if ($cancelling) {
                # Annulation : l'action s'arrete au prochain point de controle, sinon arret force
                $left = $null
                if ($script:TaskEngine -and $script:TaskEngine.CancelClock) {
                    $left = [int][Math]::Max(0, [Math]::Ceiling($script:ToolkitTaskCancelGraceSeconds - $script:TaskEngine.CancelClock.Elapsed.TotalSeconds))
                }
                $text = if ($null -ne $left) { $script:T.TK_CancelCountdown -f $left } else { $script:T.TK_CancelWaiting }
            }
            elseif ($live.Stale) {
                $text = (($text, ($script:T.TK_LiveStale -f $live.Idle)) | Where-Object { $_ }) -join "`n"
            }
            $v.LiveText.Text = $text
            $v.LiveText.Visibility = if ($text) { 'Visible' } else { 'Collapsed' }
            if ($v.Stale -ne $live.Stale) {
                $v.Stale = $live.Stale
                $v.LiveText.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty,
                    $(if ($live.Stale) { 'LOrangeText' } else { 'LTextSoft' }))
            }
        }
        elseif ($t.Status -eq 'Queued') {
            # En attente du moteur d'arriere-plan (premier lancement apres connexion)
            $engineWait = (Test-BackgroundMode) -and (-not $script:TaskEngine -or $script:TaskEngine.Phase -eq 'Init')
            $v.LiveText.Text = if ($engineWait) { $script:T.TK_LiveEngineWait -f (Format-ToolkitDuration ($now - $t.QueuedAt).TotalSeconds) } else { '' }
            $v.LiveText.Visibility = if ($v.LiveText.Text) { 'Visible' } else { 'Collapsed' }
        }
        else { $v.LiveText.Visibility = 'Collapsed' }
    }
    $C.TaskPanel.Visibility = if ($show.Count -gt 0) { 'Visible' } else { 'Collapsed' }
}

function Invoke-TaskPanelAction {
    # Clic sur "Annuler" ou "Ouvrir" d'une ligne du panneau
    param($Action)
    if (-not $Action) { return }
    switch ($Action.Kind) {
        'Open' {
            try { Open-ToolkitPath -Path $Action.Path | Out-Null }
            catch { Write-UILog ($script:T.App_OpenFailed -f $_) 'WARN' }
        }
        'Cancel' {
            $task = $script:TaskQueue.Items | Where-Object { $_.Id -eq $Action.Id } | Select-Object -First 1
            if (-not $task) { return }
            if ($task.Status -eq 'Queued') {
                # Pas encore lancee : on la retire simplement de la file
                Set-ToolkitTaskStatus -Task $task -Status Cancelled
                Write-UILog "$($task.Name) : $($script:T.TK_StateCancelled)" 'WARN'
                Update-TaskView
                if (-not (Test-ToolkitTaskPending -Queue $script:TaskQueue)) { Set-UIReady }
            }
            elseif ($task.Status -eq 'Running') { Request-TaskCancel }
        }
    }
}

function Request-TaskCancel {
    # Annule la tache EN COURS (les taches en attente restent dans la file)
    if (-not $script:CancelRequested) { Write-UILog $script:T.TK_CancelRequested 'WARN' }
    $script:CancelRequested = $true
    # Demarre aussi le compte a rebours : si l'action n'obeit pas, arret force (voir minuterie)
    if ($script:TaskEngine -and $script:TaskEngine.Phase -eq 'Running') { Request-ToolkitEngineCancel -Engine $script:TaskEngine }
    Update-TaskPanel
}

function Set-UIBusy {
    param([string]$ActionName)
    [void]$ActionName
    if ($script:UiThreadTaskRunning) {
        # Mode classique : comme avant, tout est grise pendant l'action
        foreach ($btn in $script:BusyButtons) { $btn.IsEnabled = $false }
        $script:Window.Cursor = [System.Windows.Input.Cursors]::Wait
    }
    Update-TaskView
}

function Set-UIReady {
    foreach ($btn in $script:BusyButtons) { $btn.IsEnabled = $true }
    Update-ConnectionView
    Update-TaskView
    $script:Window.Cursor = [System.Windows.Input.Cursors]::Arrow
}

function Submit-ToolkitTask {
    <#
    .SYNOPSIS
        Ajoute une action a la file d'attente et la lance des que possible.
    .PARAMETER Script
        Code de l'action. Il peut tourner dans l'autre fil : il ne doit utiliser que
        $TaskArgs, $script:Config, $script:Settings, $script:T, $logCallback,
        $script:IsCancelled, $script:ReportProgress et les fonctions des scripts
        (jamais $C ni $script:Window).
    .PARAMETER OnCompleted
        Execute sur le fil de la fenetre en cas de succes : param($Result, $Task).
        C'est la qu'on met a jour l'affichage.
    .PARAMETER StayOnTab
        Conserve pour compatibilite : la progression s'affiche dans le panneau
        "Taches en cours", on ne change plus de page au lancement d'une action.
    #>
    param(
        [Parameter(Mandatory)] [string]$Name,
        [Parameter(Mandatory)] [scriptblock]$Script,
        [hashtable]$Arguments = @{},
        [scriptblock]$OnCompleted,
        [string]$Kind = 'Action',
        [switch]$StayOnTab
    )
    $ahead = @($script:TaskQueue.Items | Where-Object { $_.Status -in 'Queued', 'Running' }).Count
    Add-ToolkitTask -Queue $script:TaskQueue -Name $Name -Script $Script -Arguments $Arguments `
        -OnCompleted $OnCompleted -Kind $Kind -StayOnTab:$StayOnTab | Out-Null
    if ($ahead -gt 0) {
        Write-UILog ($script:T.TK_Queued -f $Name, $ahead) 'INFO'
        Write-ActivityLog "Tache '$Name' en file d'attente ($ahead avant)" -Level 'DEBUG'
    }
    Update-TaskView
    Invoke-TaskDispatch
}

function Start-TaskRun {
    # Debut commun aux deux modes : etat, interface, en-tete du journal
    param([Parameter(Mandatory)] $Task)
    Set-ToolkitTaskStatus -Task $Task -Status Running
    $script:CancelRequested  = $false
    $script:ClassicTimedOut  = $false
    $script:LastActionOutput = $null
    $script:TaskChrono = [System.Diagnostics.Stopwatch]::StartNew()
    Set-UIBusy -ActionName $Task.Name
    Write-UILog "--- $($Task.Name) ---" 'ACTION'
    $mode = if ($script:UiThreadTaskRunning) { 'classique' } else { 'arriere-plan' }
    Write-ActivityLog ("Action '{0}' : mode={1}, simulation={2}, sortie={3}" -f $Task.Name, $mode, [bool]$script:Settings.simulationMode, $script:Config.outputDirectory) -Level 'DEBUG'
    if ($script:Settings.simulationMode) { Write-UILog $script:T.MW_SimulationBanner 'WARN' }
}

function Complete-TaskRun {
    <#
    .SYNOPSIS
        Fin commune aux deux modes. $Outcome : Status (Done/Cancelled/Failed),
        Result, ErrorMessage, CancelMessage, OutputPath, PresetUsed.
    #>
    param([Parameter(Mandatory)] $Task, [Parameter(Mandatory)] [hashtable]$Outcome)

    switch ($Outcome.Status) {
        'Done'      { Write-UILog $script:T.App_ActionDone 'SUCCESS' }
        'Cancelled' {
            $msg = if ($Outcome.CancelMessage) { $Outcome.CancelMessage } else { $script:T.App_ActionCancelled }
            Write-UILog $msg 'WARN'
        }
        default     { Write-UILog "ERREUR: $($Outcome.ErrorMessage)" 'ERROR' -NoErrorDetail }
    }
    $elapsed = if ($script:TaskChrono) { $script:TaskChrono.Elapsed.TotalSeconds } else { 0 }
    Write-ActivityLog ("Action '{0}' terminee en {1:N1} s ({2})" -f $Task.Name, $elapsed, $Outcome.Status) -Level 'INFO'

    $Task.Error      = $Outcome.ErrorMessage
    $Task.OutputPath = $Outcome.OutputPath
    Set-ToolkitTaskStatus -Task $Task -Status $(if ($Outcome.Status -in 'Done', 'Cancelled') { $Outcome.Status } else { 'Failed' })
    $script:LastActionOutput = $Outcome.OutputPath

    # Prereglage d'export choisi dans l'autre fil : la sauvegarde se fait ici
    if ($Outcome.PresetUsed -and $script:Config.onPresetUsed) {
        try { & $script:Config.onPresetUsed $Outcome.PresetUsed } catch { Write-ToolkitErrorLog $_ -Context 'Memorisation du prereglage' -Level 'WARN' }
    }

    # Mise a jour de l'affichage propre a l'action (tableau de bord...), sur ce fil
    if ($Outcome.Status -eq 'Done' -and $Task.OnCompleted) {
        try { & $Task.OnCompleted $Outcome.Result $Task }
        catch {
            Write-ToolkitErrorLog $_ -Context "Fin de l'action '$($Task.Name)'"
            Write-UILog "ERREUR: $_" 'ERROR' -NoErrorDetail
        }
    }

    # Le bouton "Ouvrir" est dans le panneau "Taches en cours" (il lit OutputPath de la tache)
    if ($script:LastActionOutput -and (Test-Path -LiteralPath $script:LastActionOutput)) {
        Write-UILog ($script:T.App_ResultReady -f $script:LastActionOutput) 'SUCCESS'
        if ($script:Settings.openOutputAfter -and $Outcome.Status -eq 'Done') {
            try { Open-ToolkitPath -Path $script:LastActionOutput | Out-Null } catch { Write-UILog ($script:T.App_OpenFailed -f $_) 'WARN' }
        }
    }
    Remove-FinishedToolkitTask -Queue $script:TaskQueue -Keep 20

    # Fin de tache pendant que l'utilisateur est dans une autre application : on le signale
    Invoke-ToolkitTaskbarFlash -Window $script:Window
}

function Invoke-UiThreadTask {
    # Mode classique : execution sur le fil de la fenetre (comportement d'avant la v5.1)
    param([Parameter(Mandatory)] $Task)
    $script:UiThreadTaskRunning = $true
    Start-TaskRun -Task $Task
    Update-UiNow
    $outcome = @{ Status = 'Done' }
    $TaskArgs = $Task.Arguments      # lu par le script de l'action (portee dynamique)
    try {
        $outcome.Result = & $Task.Script
        if ($script:CancelRequested) { $outcome.Status = 'Cancelled' }
    }
    catch [System.OperationCanceledException] {
        $outcome.Status = 'Cancelled'
        $outcome.CancelMessage = $_.Exception.Message
    }
    catch {
        Write-ToolkitErrorLog $_ -Context "Action '$($Task.Name)'"
        $outcome.Status = 'Failed'
        $outcome.ErrorMessage = "$_"
    }
    finally { $script:UiThreadTaskRunning = $false }
    [void]$TaskArgs
    if ($script:ClassicTimedOut) {
        # Arretee par le delai maximal : echec (et non annulation par l'utilisateur)
        $outcome.Status = 'Failed'
        $outcome.ErrorMessage = $script:T.TK_TimeoutFailed -f [int]$script:Settings.taskTimeoutMinutes
    }
    $outcome.OutputPath = $script:LastActionOutput
    Complete-TaskRun -Task $Task -Outcome $outcome
}

function Invoke-TaskDispatch {
    <#
    .SYNOPSIS
        Lance la prochaine tache de la file si aucune ne tourne.
    #>
    if ($script:TaskDispatching) { return }   # evite la reentrance (pompage en mode classique)
    $script:TaskDispatching = $true
    try {
        Update-TaskEngineMode
        while ($true) {
            $next = Get-NextToolkitTask -Queue $script:TaskQueue
            if (-not $next) { break }

            if (Test-BackgroundMode) {
                if (-not $script:TaskEngine -or $script:TaskEngine.Phase -ne 'Ready') {
                    # Init en cours : la minuterie relancera. On le dit tout de suite au journal
                    # (sinon rien ne s'affiche pendant le chargement du module dans l'autre fil).
                    if (-not $next.EngineWaitLogged) {
                        $next.EngineWaitLogged = $true
                        $script:EngineWaitAnnounced = $true
                        Write-UILog ($script:T.TK_EngineWait -f $next.Name) 'INFO'
                    }
                    break
                }
                Start-TaskRun -Task $next
                try {
                    Start-ToolkitEngineTask -Engine $script:TaskEngine -Task $next -Config $script:Config `
                        -Settings (Copy-SettingsForTask) -DebugEnabled ([bool]$script:LogDebugEnabled)
                }
                catch {
                    Write-ToolkitErrorLog $_ -Context "Lancement de '$($next.Name)' en arriere-plan"
                    Complete-TaskRun -Task $next -Outcome @{ Status = 'Failed'; ErrorMessage = $_.Exception.Message }
                    continue
                }
                break   # la fin sera detectee par la minuterie (Update-TaskEngineTick)
            }
            Invoke-UiThreadTask -Task $next   # synchrone ; puis tache suivante
        }
    }
    finally { $script:TaskDispatching = $false }

    if (Test-ToolkitTaskPending -Queue $script:TaskQueue) { Update-TaskView } else { Set-UIReady }
}

function Update-TaskEngineTick {
    <#
    .SYNOPSIS
        Appele toutes les 100 ms par la minuterie : affiche les messages du fil
        d'arriere-plan, met a jour la progression et traite la fin d'une tache.
    #>
    $script:LastTaskTickAt = [datetime]::UtcNow   # battement de coeur (voir Invoke-TaskWatchdogTick)
    if ($script:InTaskTick -or -not $script:TaskEngine) { return }
    $script:InTaskTick = $true
    try {
        $engine = $script:TaskEngine
        $sync   = $engine.Sync
        foreach ($m in (Select-ToolkitDisplayMessage (Get-ToolkitTaskMessage -Sync $sync))) { Write-UILog -Message $m.Text -Level $m.Level -NoFile }

        # Fenetre de choix demandee par l'action : ouverte apres ce tick, sur ce fil
        if ($sync.UiRequest -and -not $script:UiRequestBusy) {
            $script:PendingUiRequest = $sync.UiRequest
            $sync.UiRequest = $null
        }
        # Fenetre de choix : ouverte APRES ce tick, par un message separe (BeginInvoke).
        # - une minuterie WPF n'est rearmee qu'a la fin de son traitement : ouvrir une
        #   fenetre modale ici l'aurait arretee tant que la fenetre restait ouverte ;
        # - poste ICI (et non apres le try) : les "return" plus bas sortent de la fonction
        #   sans passer par le code place apres le bloc try/finally (bug v5.4.1-5.4.2 :
        #   la fenetre ne s'ouvrait jamais).
        if ($script:PendingUiRequest -and -not $script:UiRequestPosted) {
            $script:UiRequestPosted = $true
            $script:Window.Dispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Normal,
                [Action]{ Invoke-PendingUiRequest }) | Out-Null
        }

        $running = $engine.Task
        if ($running -and $engine.Phase -eq 'Running') {
            # Copie pour le panneau (redessine par la minuterie juste apres ce tick)
            $running.Progress       = $sync.ProgressCurrent
            $running.Total          = $sync.ProgressTotal
            $running.Step           = $sync.Step
            $running.StepStartedAt  = $sync.StepStartedAt
            $running.LastActivityAt = $sync.LastActivityAt
            $running.LastMessage    = $sync.LastMessage
        }

        # Delai maximal et arret force : minuterie separee (Invoke-TaskWatchdogTick)
        if ((Remove-RetiredToolkitEngine) -gt 0) { Write-Verbose 'Runspace abandonne encore occupe' }

        $report = Receive-ToolkitTaskEngine -Engine $engine
        if (-not $report) { return }
        # Derniers messages ecrits juste avant la fin
        foreach ($m in (Select-ToolkitDisplayMessage (Get-ToolkitTaskMessage -Sync $sync -Max 100000))) { Write-UILog -Message $m.Text -Level $m.Level -NoFile }
        if ($script:LogDebugEnabled) {
            foreach ($v in $report.Verbose)  { Write-ActivityLog "[arriere-plan] $v" -Level 'DEBUG' }
            foreach ($w in $report.Warnings) { Write-ActivityLog "[arriere-plan] AVERTISSEMENT : $w" -Level 'DEBUG' }
        }

        if ($report.Phase -eq 'Init') {
            $engineSeconds = if ($script:EngineStartClock) { $script:EngineStartClock.Elapsed.TotalSeconds } else { 0 }
            if ($report.Status -eq 'Ready') {
                Write-ActivityLog ("Moteur d'arriere-plan pret en {0:N1} s (connexion Milestone visible)" -f $engineSeconds) -Level 'INFO'
                if ($script:EngineWaitAnnounced) {
                    $script:EngineWaitAnnounced = $false
                    Write-UILog ($script:T.TK_EngineReady -f (Format-ToolkitDuration $engineSeconds)) 'INFO'
                }
            }
            else {
                Write-ActivityLog ("Moteur d'arriere-plan indisponible :`n" + $report.Error) -Level 'WARN'
                Switch-ToClassicMode -Reason $report.ErrorMessage
            }
        }
        else { Complete-TaskRun -Task $report.Task -Outcome $report }

        Invoke-TaskDispatch
    }
    catch { Write-ToolkitErrorLog $_ -Context 'Minuterie des taches' }
    finally { $script:InTaskTick = $false }
}

function Invoke-PendingUiRequest {
    # Appele par BeginInvoke, hors de toute minuterie
    $script:UiRequestPosted = $false
    $req = $script:PendingUiRequest
    $script:PendingUiRequest = $null
    if (-not $req) { return }
    if (-not ($script:TaskEngine -and $script:TaskEngine.Phase -eq 'Running')) { return }   # tache deja terminee
    Invoke-UiRequestForTask -Request $req -Sync $script:TaskEngine.Sync
}

$script:LastTaskTickAt     = [datetime]::UtcNow
$script:InWatchdogTick     = $false
$script:UiRequestPosted    = $false
$script:TaskTickStaleSeconds = 5
function Invoke-TaskWatchdogTick {
    <#
    .SYNOPSIS
        Minuterie de surveillance (500 ms), independante de la minuterie principale :
        delai maximal, arret force apres une annulation non respectee, et relance de
        la minuterie principale si elle ne tourne plus.
    .DESCRIPTION
        v5.4.2 : tout etait dans la minuterie principale. Si elle restait retenue (fenetre
        modale ouverte depuis son traitement, appel qui ne rendait pas la main), le compte
        a rebours se figeait et l'arret force n'arrivait jamais.
    #>
    if ($script:InWatchdogTick) { return }
    $script:InWatchdogTick = $true
    try {
        # 1) Minuterie principale arretee ou retenue : on la relance et on le note
        $idle = ([datetime]::UtcNow - $script:LastTaskTickAt).TotalSeconds
        # (mode classique : l'action occupe le fil de la fenetre, c'est normal)
        if ($script:TaskTimer.IsEnabled -and -not $script:UiThreadTaskRunning -and $idle -gt $script:TaskTickStaleSeconds) {
            Write-ActivityLog ("Minuterie des taches sans activite depuis {0:N0} s (traitement en cours : {1}) : relance" -f $idle, $script:InTaskTick) -Level 'WARN'
            $script:LastTaskTickAt = [datetime]::UtcNow
            $script:TaskTimer.Stop(); $script:TaskTimer.Start()
            Update-TaskPanel
        }

        # 2) Delai maximal et arret force (annulation non respectee)
        $engine = $script:TaskEngine
        if (-not $engine -or $engine.Phase -ne 'Running') { return }
        $timeoutMin = [int]$script:Settings.taskTimeoutMinutes
        $wd = Invoke-ToolkitTaskWatchdog -Engine $engine -TimeoutMinutes $timeoutMin `
            -TimeoutMessage ($script:T.TK_TimeoutFailed -f $timeoutMin)
        if (-not $wd) { return }
        if ($wd.Action -eq 'Timeout') {
            $script:CancelRequested = $true
            Write-UILog ($script:T.TK_TimeoutCancel -f $timeoutMin) 'WARN'
            Update-TaskPanel
            return
        }
        if ($wd.Action -eq 'HardStop') {
            foreach ($m in (Select-ToolkitDisplayMessage (Get-ToolkitTaskMessage -Sync $engine.Sync -Max 100000))) { Write-UILog -Message $m.Text -Level $m.Level -NoFile }
            $r = $wd.Report
            Write-UILog ($script:T.TK_HardStop -f $r.Task.Name, $script:ToolkitTaskCancelGraceSeconds) 'WARN'
            Write-ActivityLog ("Arret force de '{0}' (delai depasse : {1}, runspace recree : {2})" -f $r.Task.Name, $r.TimedOut, $r.Recycled) -Level 'WARN'
            # Fenetre de choix encore ouverte pour cette tache : la reponse sera ignoree
            $script:PendingUiRequest = $null
            Complete-TaskRun -Task $r.Task -Outcome $r
            if ($engine.Phase -eq 'Stopped') {
                # Fil bloque abandonne : un nouveau moteur est demarre, la file reprendra
                # des qu'il sera pret (Invoke-TaskDispatch -> Start-BackgroundEngine).
                $script:TaskEngine = $null
            }
            Invoke-TaskDispatch
            Update-TaskPanel
        }
    }
    catch { Write-ToolkitErrorLog $_ -Context 'Surveillance des taches' }
    finally { $script:InWatchdogTick = $false }
}

$script:PendingUiRequest = $null
$script:UiRequestBusy    = $false
function Invoke-UiRequestForTask {
    <#
    .SYNOPSIS
        Ouvre, sur le fil de la fenetre principale, la fenetre de choix demandee par
        l'action en arriere-plan (voir Invoke-ToolkitUiRequest) et lui renvoie la reponse.
    #>
    param([Parameter(Mandatory)] $Request, $Sync)
    if ($Request.Command -notin $script:ToolkitUiRequestCommands) {
        if ($Sync) { $Sync.UiResponse = @{ Id = $Request.Id; Result = $null; Error = "Fenetre non autorisee : $($Request.Command)" } }
        return
    }
    $script:UiRequestBusy = $true
    $response = @{ Id = $Request.Id; Result = $null; Error = $null }
    try {
        $arguments = if ($Request.Arguments) { $Request.Arguments } else { @{} }
        $response.Result = & $Request.Command @arguments
    }
    catch {
        Write-ToolkitErrorLog $_ -Context "Fenetre de choix ($($Request.Command))"
        $response.Error = $_.Exception.Message
    }
    finally {
        $script:UiRequestBusy = $false
        # La tache a pu etre annulee ou arretee pendant que la fenetre etait ouverte
        if ($Sync) { $Sync.UiResponse = $response }
    }
}

$script:TaskTimer = [System.Windows.Threading.DispatcherTimer]::new()
$script:TaskTimer.Interval = [TimeSpan]::FromMilliseconds(100)
$script:TaskTimer.Add_Tick({ Update-TaskEngineTick; Update-TaskPanel; Invoke-LogAutoScroll })   # le panneau gere aussi l'expiration des taches terminees
# Surveillance separee : l'arret force ne depend pas de la minuterie principale
$script:WatchdogTimer = [System.Windows.Threading.DispatcherTimer]::new()
$script:WatchdogTimer.Interval = [TimeSpan]::FromMilliseconds(500)
$script:WatchdogTimer.Add_Tick({ Invoke-TaskWatchdogTick })

# Retourne @{ Ok = $true; Time = [datetime] ou $null (live) }
function Get-SnapshotDateTime {
    if ($C.SnapshotMode.SelectedIndex -eq 0) { return @{ Ok = $true; Time = $null } }

    $date = $C.SnapshotDate.SelectedDate
    if (-not $date) {
        Show-ToolkitMessage -Text $script:T.App_DateMissing -Title $script:T.App_DateTitle -Icon Warning | Out-Null
        return @{ Ok = $false; Time = $null }
    }
    $h = 0; $m = 0
    if (-not [int]::TryParse($C.SnapshotHour.Text, [ref]$h) -or $h -lt 0 -or $h -gt 23) {
        Show-ToolkitMessage -Text $script:T.App_HourInvalid -Title $script:T.App_HourTitle -Icon Warning | Out-Null
        return @{ Ok = $false; Time = $null }
    }
    if (-not [int]::TryParse($C.SnapshotMinute.Text, [ref]$m) -or $m -lt 0 -or $m -gt 59) {
        Show-ToolkitMessage -Text $script:T.App_MinInvalid -Title $script:T.App_MinTitle -Icon Warning | Out-Null
        return @{ Ok = $false; Time = $null }
    }
    return @{ Ok = $true; Time = $date.Date.AddHours($h).AddMinutes($m) }
}

# ============================================================
# 6. ACCUEIL (SANTE DU PARC) ET PAGE CAMERAS
# ============================================================

$script:SeverityStyle = @{
    Critical = @{ Bg = '#FDE7E9'; Fg = '#A4262C' }
    Warning  = @{ Bg = '#FFF4DC'; Fg = '#6B4200' }
    Info     = @{ Bg = '#E8F1FB'; Fg = '#12385E' }
}

function Set-CardTint {
    # Carte indicateur : teinte rouge si $Alert, sinon style normal du theme
    param($Card, $TitleBlock, $ValueBlock, [bool]$Alert, [string]$ValueColor = '')
    if ($Alert) {
        $Card.Background  = New-SolidBrush '#FDE7E9'
        $Card.BorderBrush = New-SolidBrush '#F4C7CB'
        $TitleBlock.Foreground = New-SolidBrush '#8A1F25'
    }
    else {
        $Card.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, 'LCard')
        $Card.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, 'LBorder')
        $TitleBlock.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'LTextMuted')
    }
    if ($ValueColor) { $ValueBlock.Foreground = New-SolidBrush $ValueColor }
    else { $ValueBlock.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'LText') }
}

function Show-NotAnalysed {
    # Etat "pas encore analyse" (demarrage, changement de serveur)
    $C.PanelNotAnalysed.Visibility = 'Visible'
    $C.PanelAnalysed.Visibility    = 'Collapsed'
    $prev = $script:PrevAnalysis
    if ($prev) {
        $C.TxtPrevAnalysis.Text = $script:T.HM_PrevAnalysis -f $prev.Server, $prev.At.ToString('dd/MM/yyyy HH:mm'), $prev.IssueCount
        $C.TxtPrevAnalysis.Visibility = 'Visible'
    }
    else { $C.TxtPrevAnalysis.Visibility = 'Collapsed' }
    $C.NavCamerasBadge.Visibility = 'Collapsed'
    Update-HomeHeader
    Update-CameraView
}

# --- Accueil : panneau de detail (serveurs d'enregistrement ou licences)
$script:DashboardDetailKind = ''   # '', 'Servers', 'Licenses' ou 'Hardware'

function Switch-DashboardDetail {
    # Clic sur une carte : ouvre son detail, ou le referme s'il est deja affiche
    param([ValidateSet('Servers', 'Licenses', 'Hardware', '')] [string]$Kind)
    $script:DashboardDetailKind = if ($Kind -and $script:DashboardDetailKind -ne $Kind) { $Kind } else { '' }
    Update-DashboardDetail
}

function Get-DashboardDetailBrush {
    param([ValidateSet('Ok', 'Warn', 'Bad', 'Muted')] [string]$Kind)
    New-SolidBrush (@{ Ok = '#0F7B0F'; Warn = '#9A5B00'; Bad = '#A4262C'; Muted = '#6B6B6B' }[$Kind])
}

function Update-DashboardDetail {
    $kind    = $script:DashboardDetailKind
    $summary = $script:DashboardSummary
    $C.DbDetailPanel.Visibility    = if ($kind -and $summary) { 'Visible' } else { 'Collapsed' }
    $C.Kpi3Hint.Text = if ($kind -eq 'Licenses') { $script:T.DB_DetailClose } else { $script:T.DB_DetailHint }
    $C.Kpi4Hint.Text = if ($kind -eq 'Servers')  { $script:T.DB_DetailClose } else { $script:T.DB_DetailHint }
    $C.Kpi6Hint.Text = if ($kind -eq 'Hardware') { $script:T.DB_DetailClose } else { $script:T.DB_DetailHint }
    $C.DbDetailServers.Visibility  = 'Collapsed'
    $C.DbDetailHardware.Visibility = 'Collapsed'
    $C.DbDetailLicenses.Visibility = 'Collapsed'
    $C.DbDetailEmpty.Visibility    = 'Collapsed'
    if (-not $kind -or -not $summary) { return }

    if ($kind -eq 'Servers') {
        $C.DbDetailTitle.Text = $script:T.DB_DetailServersTitle
        $rows = @($summary.Recorders | Where-Object { $_ } | ForEach-Object {
            $r = $_
            $stateBrush = switch ($r.State) { 'Online' { 'Ok' } 'Offline' { 'Bad' } 'Disabled' { 'Muted' } default { 'Warn' } }
            $stores = @(foreach ($st in @($r.Storages)) {
                $pct = Get-StorageUsagePercent -Storage $st
                [pscustomobject]@{
                    Line          = Format-RecorderStorageLine -Storage $st -Strings $script:T
                    Percent       = if ($null -ne $pct) { [double]$pct } else { 0.0 }
                    BarBrush      = Get-DashboardDetailBrush $(if ($pct -ge 95) { 'Bad' } elseif ($pct -ge 85) { 'Warn' } else { 'Ok' })
                    BarVisibility = if ($null -ne $pct) { 'Visible' } else { 'Collapsed' }
                }
            })
            if (-not $stores.Count) {
                $stores = @([pscustomobject]@{ Line = $script:T.DB_SrvNoStorage; Percent = 0.0; BarBrush = $null; BarVisibility = 'Collapsed' })
            }
            $hw = if ($null -ne $r.HardwareCount) { $r.HardwareCount } else { '?' }
            [pscustomobject]@{
                Name                = $r.Name
                HostLine            = $r.HostName
                DotBrush            = Get-DashboardDetailBrush $stateBrush
                StateBrush          = Get-DashboardDetailBrush $stateBrush
                StateText           = $script:T["HS_SrvState_$($r.State)"]
                CamerasLine         = $script:T.DB_SrvCamerasLine -f $r.CamerasOnline, $r.CamerasEnabled, $hw
                RetentionLine       = if ($null -ne $r.MinRetentionDays) { $script:T.DB_SrvRetentionMin -f $r.MinRetentionDays } else { '' }
                RetentionVisibility = if ($null -ne $r.MinRetentionDays) { 'Visible' } else { 'Collapsed' }
                Storages            = $stores
                LinkText            = $script:T.DB_SeeCameras
            }
        })
        $C.DbDetailServers.ItemsSource = $rows
        if ($rows.Count) { $C.DbDetailServers.Visibility = 'Visible' }
        else { $C.DbDetailEmpty.Text = $script:T.DB_NoRecorders; $C.DbDetailEmpty.Visibility = 'Visible' }
        return
    }

    if ($kind -eq 'Hardware') {
        $C.DbDetailTitle.Text = $script:T.DB_DetailHardwareTitle
        $hw = $summary.Hardware
        if (-not $hw -or $hw.Total -eq 0) {
            $C.DbDetailEmpty.Text = $script:T.DB_NoHardware
            $C.DbDetailEmpty.Visibility = 'Visible'
            return
        }
        $C.DbHwHeader.Text = $script:T.HS_HardwareSummary -f $hw.Enabled, $hw.ModelCount, $hw.Disabled
        $C.DbHwModels.ItemsSource = @(foreach ($m in @($hw.Models)) {
            [pscustomobject]@{
                Model        = $m.Model
                Hardware     = $m.Hardware
                CamerasText  = "$($m.Online) / $($m.Cameras)"
                Offline      = $m.Offline
                OfflineBrush = Get-DashboardDetailBrush $(if ($m.Offline -gt 0) { 'Bad' } else { 'Muted' })
                ServersText  = $m.Servers -join ', '
                LinkText     = $script:T.DB_SeeCameras
            }
        })
        $C.DbDetailHardware.Visibility = 'Visible'
        return
    }

    # Licences
    $C.DbDetailTitle.Text = $script:T.DB_DetailLicensesTitle
    $li = $summary.LicenseInfo
    $hasAny = $li -and ($li.Product -or @($li.Types).Count -or @($li.Products).Count)
    if (-not $hasAny) {
        $C.DbDetailEmpty.Text = $script:T.DB_NoLicenseDetail
        $C.DbDetailEmpty.Visibility = 'Visible'
        return
    }
    $head = @($li.Product, $(if ($li.Slc) { "SLC $($li.Slc)" }), $(if ($li.Sku) { "SKU $($li.Sku)" }) | Where-Object { $_ })
    $C.DbLicHeader.Text = $head -join '  ·  '
    $care = ''
    if ($li.CareLevel) {
        $care = "Care $($li.CareLevel)"
        if ($li.CareEnd) { $care += ' ' + ($script:T.HS_CareUntil -f $li.CareEnd.ToString('dd/MM/yyyy')) }
    }
    $C.DbLicCare.Text = $care
    $C.DbLicCare.Visibility = if ($care) { 'Visible' } else { 'Collapsed' }

    $types = @(foreach ($t in @($li.Types)) {
        $usage = if ($null -ne $t.Total) { "  $($t.Used) / $($t.Total)" + $(if ($null -ne $t.Percent) { " ($($t.Percent) %)" }) }
                 elseif ($null -ne $t.Activated) { "  $($t.Activated)" } else { '' }
        $brush = if ($t.Percent -ge 90) { 'Bad' } elseif ($t.Percent -ge 75) { 'Warn' } else { 'Ok' }
        $parts = @()
        if ($null -ne $t.InGrace)      { $parts += "$($script:T.HS_ColInGrace) : $($t.InGrace)" }
        if ($t.GraceExpired -gt 0)     { $parts += "$($script:T.HS_LicGraceExpired -f $t.GraceExpired)" }
        if ($null -ne $t.NotLicensed)  { $parts += "$($script:T.HS_ColNotLicensed) : $($t.NotLicensed)" }
        if ($t.Changes -and $t.Changes -ne 'N/A') { $parts += "$($script:T.HS_ColChanges) : $($t.Changes)" }
        [pscustomobject]@{
            LicenseType   = $t.LicenseType
            UsageText     = $usage
            UsageBrush    = Get-DashboardDetailBrush $brush
            Percent       = if ($null -ne $t.Percent) { [double]$t.Percent } else { 0.0 }
            BarVisibility = if ($null -ne $t.Percent) { 'Visible' } else { 'Collapsed' }
            DetailText    = $parts -join '  ·  '
        }
    })
    $C.DbLicTypes.ItemsSource = $types

    $warnDays = [int]$script:Settings.dashboard.licenseWarningDays
    $products = @(foreach ($p in @($li.Products)) {
        $exp = if ($p.Expiration) { "$($script:T.HS_ColExpiration) : $($p.Expiration.ToString('dd/MM/yyyy'))" } else { $script:T.HS_Perpetual }
        $brush = if ($null -eq $p.DaysLeft) { 'Muted' } elseif ($p.DaysLeft -lt 0) { 'Bad' } elseif ($p.DaysLeft -le $warnDays) { 'Warn' } else { 'Muted' }
        [pscustomobject]@{ Line = "$($p.Name)  —  $exp"; Brush = Get-DashboardDetailBrush $brush }
    })
    $C.DbLicProducts.ItemsSource = $products
    $C.DbLicProductsTitle.Visibility = if ($products.Count) { 'Visible' } else { 'Collapsed' }
    $C.DbDetailLicenses.Visibility = 'Visible'
}

function Show-DashboardSummary {
    param([Parameter(Mandatory)] $Summary, [datetime]$At = (Get-Date), [double]$Seconds = 0)

    $C.PanelNotAnalysed.Visibility = 'Collapsed'
    $C.PanelAnalysed.Visibility    = 'Visible'
    $cams = $Summary.Cameras

    # Anneau : part des cameras actives en ligne (circonference moyenne = pi x 136 px, en epaisseurs de trait)
    $enabled = [int]$cams.Enabled
    $pct = if ($enabled -gt 0) { [Math]::Round(100.0 * $cams.Online / $enabled) } else { 0 }
    $unit = [Math]::PI * 136 / 14
    $dash = [System.Windows.Media.DoubleCollection]::new()
    $dash.Add($unit * $pct / 100)
    $dash.Add($unit)
    $C.RingArc.StrokeDashArray = $dash
    $C.RingArc.Visibility = if ($pct -gt 0) { 'Visible' } else { 'Collapsed' }
    $ringColor = if ($pct -ge 95) { '#0F7B0F' } elseif ($pct -ge 80) { '#9A5B00' } else { '#A4262C' }
    $C.RingArc.Stroke = New-SolidBrush $ringColor
    $C.RingPct.Text   = if ($enabled -gt 0) { "$pct %" } else { '-' }
    $issueCount = @($Summary.Issues).Count
    $C.RingIssues.Text = $script:T.HM_RingIssues -f $issueCount

    # Cartes indicateurs
    $C.Kpi1Value.Text = "$($cams.Online)"
    $C.Kpi1Sub.Text   = "/ $($cams.Enabled)"
    $C.Kpi2Value.Text = "$($cams.Offline)"
    $C.Kpi2Sub.Text   = if ($cams.Unknown -gt 0) { $script:T.HS_CardOfflineSub -f $cams.Unknown } else { '' }
    Set-CardTint $C.Kpi2Card $C.Kpi2Title $C.Kpi2Value ($cams.Offline -gt 0) $(if ($cams.Offline -gt 0) { '#A4262C' } else { '' })

    $days = Get-LicenseMinDays -Data $script:DashboardData
    $warnDays = [int]$script:Settings.dashboard.licenseWarningDays
    if ($null -ne $days) {
        $C.Kpi3Value.Text = $script:T.HM_KpiDays -f $days
        $C.Kpi3Sub.Text  = ''
        $licColor = if ($days -lt 0) { '#A4262C' } elseif ($days -le $warnDays) { '#9A5B00' } else { '' }
    }
    else { $C.Kpi3Value.Text = '-'; $C.Kpi3Sub.Text = $script:T.HM_KpiLicenseNone; $licColor = '' }
    Set-CardTint $C.Kpi3Card $C.Kpi3Title $C.Kpi3Value $false $licColor

    $C.Kpi4Value.Text = "$($Summary.RecordingServers)"
    $srvOff = [int]$Summary.RecordersOffline
    $C.Kpi4Sub.Text   = if ($srvOff -gt 0) { $script:T.DB_Kpi4Offline -f $srvOff } else { '' }
    Set-CardTint $C.Kpi4Card $C.Kpi4Title $C.Kpi4Value ($srvOff -gt 0) $(if ($srvOff -gt 0) { '#A4262C' } else { '' })

    $hw = $Summary.Hardware
    if ($hw) {
        $C.Kpi6Value.Text = "$($hw.Enabled)"
        $C.Kpi6Sub.Text   = $script:T.DB_Kpi6Models -f $hw.ModelCount
    }
    else { $C.Kpi6Value.Text = '-'; $C.Kpi6Sub.Text = '' }

    # Panneau de detail : rafraichi s'il est ouvert (nouvelle analyse)
    if ($script:DashboardDetailKind) { Update-DashboardDetail }

    if ($Summary.Retention -and $null -ne $Summary.Retention.MinDays) {
        $C.Kpi5Card.Visibility = 'Visible'
        $C.Kpi5Value.Text = $script:T.HM_KpiDays -f $Summary.Retention.MinDays
        $C.Kpi5Sub.Text   = $script:T.HS_CardRetentionSub -f $Summary.Retention.AvgDays
    }
    else { $C.Kpi5Card.Visibility = 'Collapsed' }
    Set-CardTint $C.Kpi5Card $C.Kpi5Title $C.Kpi5Value $false

    # Pastille de statut global
    $pill = @{ OK = '#0F7B0F'; Warning = '#9A5B00'; Critical = '#A4262C' }[$Summary.Status]
    $C.DbStatusPill.Background = New-SolidBrush $pill
    $C.DbStatusText.Text       = $script:T["HS_Status$($Summary.Status)"]
    $C.DbStatusPill.Visibility = 'Visible'
    $C.DbLastRefresh.Text      = $script:T.HM_AnalysedAt -f $At.ToString('HH:mm'), [int][Math]::Round($Seconds)

    # Points d'attention : severite, sujet, detail, conseil et lien eventuel (objets lies au modele XAML)
    $rows = @($Summary.Issues | ForEach-Object {
        $style  = $script:SeverityStyle[$_.Severity]
        $advice = Get-HealthAdvice -Issue $_ -Strings $script:T
        $isCam  = ($_.Category -eq 'Camera')
        # Serveur ou licence : le lien ouvre le panneau de detail correspondant
        $detailKind = @{ Server = 'Servers'; License = 'Licenses' }[$_.Category]
        [pscustomobject]@{
            ChipBg           = $style.Bg
            ChipFg           = $style.Fg
            SeverityText     = $script:T["HS_Sev$($_.Severity)"]
            Subject          = $_.Subject
            Detail           = ' - ' + (Format-HealthIssue -Issue $_ -Strings $script:T)
            Advice           = if ($advice) { $script:T.HM_Advice -f $advice } else { '' }
            AdviceVisibility = if ($advice) { 'Visible' } else { 'Collapsed' }
            LinkKind         = if ($isCam) { 'Cameras:' + $(if ($_.PSObject.Properties['Filter'] -and $_.Filter) { $_.Filter } else { 'Offline' }) } elseif ($detailKind) { $detailKind } else { '' }
            LinkText         = if ($isCam) { $script:T.HM_LinkCameras } elseif ($detailKind) { $script:T.DB_DetailHint } else { '' }
            LinkVisibility   = if ($isCam -or $detailKind) { 'Visible' } else { 'Collapsed' }
        }
    })
    $C.DbIssues.ItemsSource     = $rows
    $C.DbPlaceholder.Visibility = if ($rows.Count -eq 0) { 'Visible' } else { 'Collapsed' }

    # Badge de la navigation : nombre de cameras hors ligne
    if ($cams.Offline -gt 0) {
        $C.TxtNavCamerasBadge.Text    = "$($cams.Offline)"
        $C.NavCamerasBadge.Visibility = 'Visible'
    }
    else { $C.NavCamerasBadge.Visibility = 'Collapsed' }
    Update-HomeHeader
}

# --- Page Cameras (vue Cameras ou Peripheriques, memes pastilles de filtre)
# Filtre special ouvert depuis un point d'attention (ex. 'Recorder') : aucune pastille cochee
$script:CamSpecialFilter = ''

function Get-CameraFilterKey {
    if ($C.ChipOnline.IsChecked)   { return 'Online' }
    if ($C.ChipOffline.IsChecked)  { return 'Offline' }
    if ($C.ChipUnknown.IsChecked)  { return 'Unknown' }
    if ($C.ChipDisabled.IsChecked) { return 'Disabled' }
    if ($C.ChipAll.IsChecked)      { return 'All' }
    if ($script:CamSpecialFilter)  { return $script:CamSpecialFilter }
    return 'All'
}

function Test-DeviceView { return [bool]$C.ViewDevices.IsChecked }

function Set-CameraChipCounts {
    param($Counts, [bool]$Devices)
    $p = if ($Devices) { 'DV_' } else { 'CV_' }
    $C.ChipAll.Content      = $script:T["${p}ChipAll"] -f $Counts.All
    $C.ChipOnline.Content   = $script:T.CV_ChipOnline -f $Counts.Online
    $C.ChipOffline.Content  = $script:T.CV_ChipOffline -f $Counts.Offline
    $C.ChipUnknown.Content  = $script:T.CV_ChipUnknown -f $Counts.Unknown
    $C.ChipDisabled.Content = $script:T["${p}ChipDisabled"] -f $Counts.Disabled
}

function Update-CameraView {
    $devices = Test-DeviceView
    $rows = if ($devices) { @($script:DeviceRows) } else { @($script:CameraRows) }
    $C.CamGrid.Visibility = if ($devices) { 'Collapsed' } else { 'Visible' }
    $C.DevGrid.Visibility = if ($devices) { 'Visible' } else { 'Collapsed' }
    $C.TxtCamTitle.Text = if ($devices) { $script:T.DV_Title } else { $script:T.CV_Title }
    if (@($script:CameraRows).Count -eq 0) {
        $C.CamEmpty.Visibility   = 'Visible'
        $C.CamContent.Visibility = 'Collapsed'
        $C.TxtCamSub.Text = ''
        Set-CameraChipCounts -Counts ([pscustomobject]@{ All = 0; Online = 0; Offline = 0; Unknown = 0; Disabled = 0 }) -Devices $devices
        $C.CamGrid.ItemsSource = $null
        $C.DevGrid.ItemsSource = $null
        return
    }
    $at = if ($script:DashboardData) { $script:DashboardData.CollectedAt.ToString('HH:mm') } else { '' }
    $filter = Get-CameraFilterKey
    if ($devices) {
        $counts = Get-DeviceViewCounts -Rows $rows
        $C.TxtCamSub.Text = $script:T.DV_Sub -f $counts.All, $counts.Offline, $at
        $shown = @(Select-DeviceViewRows -Rows $rows -Filter $filter -Text $C.CamFilter.Text)
        $C.DevGrid.ItemsSource = $shown
    }
    else {
        $counts = Get-CameraViewCounts -Rows $rows
        $C.TxtCamSub.Text = $script:T.CV_Sub -f $counts.All, $counts.Offline, $at
        $shown = @(Select-CameraViewRows -Rows $rows -Filter $filter -Text $C.CamFilter.Text)
        $C.CamGrid.ItemsSource = $shown
    }
    Set-CameraChipCounts -Counts $counts -Devices $devices
    $C.TxtCamNoRows.Text = if ($devices) { $script:T.DV_NoRows } else { $script:T.CV_NoRows }
    $C.CamEmpty.Visibility   = 'Collapsed'
    $C.CamContent.Visibility = 'Visible'
    $C.TxtCamNoRows.Visibility = if ($shown.Count -eq 0) { 'Visible' } else { 'Collapsed' }
    Update-CameraDetail
}

# Ouvre la page Cameras sur une vue, un filtre et une recherche (liens de l'accueil)
function Show-CameraList {
    param([string]$Filter = 'All', [string]$Text = '', [switch]$Devices)
    $script:CamSpecialFilter = ''
    if ($Devices) { $C.ViewDevices.IsChecked = $true } else { $C.ViewCameras.IsChecked = $true }
    $chip = @{ All = $C.ChipAll; Online = $C.ChipOnline; Offline = $C.ChipOffline; Unknown = $C.ChipUnknown; Disabled = $C.ChipDisabled }[$Filter]
    if ($chip) { $chip.IsChecked = $true }
    else {
        # Filtre sans pastille : on decoche tout, Get-CameraFilterKey le renverra
        $script:CamSpecialFilter = $Filter
        foreach ($c in @($C.ChipAll, $C.ChipOnline, $C.ChipOffline, $C.ChipUnknown, $C.ChipDisabled)) { $c.IsChecked = $false }
    }
    $C.CamFilter.Text = $Text
    Update-CameraView
    Show-Page -Name 'Cameras'
}

function Update-DeviceDetail {
    $row = $C.DevGrid.SelectedItem
    $C.DetPanel.Visibility = 'Collapsed'
    if (-not $row) {
        $C.DetEmpty.Text = $script:T.DV_DetailNone
        $C.DetEmpty.Visibility = 'Visible'
        $C.DevPanel.Visibility = 'Collapsed'
        return
    }
    $dash = '-'
    $C.DetEmpty.Visibility = 'Collapsed'
    $C.DevPanel.Visibility = 'Visible'
    $C.DevName.Text       = $row.Name
    $C.DevState.Text      = $row.StateText
    $C.DevState.Foreground = New-SolidBrush $row.StateColor
    $C.DevStateDot.Fill   = New-SolidBrush $row.StateColor
    $C.DevModel.Text      = if ($row.Model)   { $row.Model }   else { $dash }
    $C.DevServer.Text     = if ($row.Server)  { $row.Server }  else { $dash }
    $C.DevAddress.Text    = if ($row.Address) { $row.Address } else { $dash }
    $C.DevMac.Text        = if ($row.Mac)     { $row.Mac }     else { $dash }
    $C.LblDevCameras.Text = $script:T.DV_CamerasCount -f $row.CameraCount
    $C.DevCameras.ItemsSource = @($row.Cameras)
}

function Update-CameraDetail {
    if (Test-DeviceView) { Update-DeviceDetail; return }
    $C.DevPanel.Visibility = 'Collapsed'
    $C.DetEmpty.Text = $script:T.CV_DetailNone
    $row = $C.CamGrid.SelectedItem
    if (-not $row) {
        $C.DetEmpty.Visibility = 'Visible'
        $C.DetPanel.Visibility = 'Collapsed'
        return
    }
    $C.DetEmpty.Visibility = 'Collapsed'
    $C.DetPanel.Visibility = 'Visible'
    $dash = '-'
    $C.DetName.Text      = $row.Name
    $stateText = $row.StateText
    if ($row.PSObject.Properties['FromRecorder'] -and $row.FromRecorder) {
        $stateText += ' - ' + $script:T.CV_StateFromRecorder
        if ($false -eq $row.RecordingNow) { $stateText += ' - ' + $script:T.CV_NotRecordingNow }
    }
    $C.DetState.Text     = $stateText
    $C.DetState.Foreground = New-SolidBrush $row.StateColor
    $C.DetStateDot.Fill  = New-SolidBrush $row.StateColor
    $C.DetModel.Text     = if ($row.Model)   { $row.Model }   else { $dash }
    $C.DetServer.Text    = if ($row.Server)  { $row.Server }  else { $dash }
    $C.DetAddress.Text   = if ($row.Address) { $row.Address } else { $dash }
    $C.DetMac.Text       = if ($row.Mac) { $row.Mac } else { $dash }
    $C.DetHardware.Text  = if ($row.HardwareName) { $row.HardwareName } else { $dash }
    $C.DetRetention.Text = $row.RetentionText
    $C.DetFirst.Text     = if ($row.FirstRecording) { $row.FirstRecording.ToString('dd/MM/yyyy HH:mm') } else { $dash }
    $C.DetLast.Text      = if ($row.LastRecording)  { $row.LastRecording.ToString('dd/MM/yyyy HH:mm') } else { $dash }
}

function Invoke-DashboardRefresh {
    # Une seule analyse a la fois (les boutons sont aussi grises pendant ce temps)
    if (Test-ToolkitTaskPending -Queue $script:TaskQueue -Kind 'Dashboard') { return }
    Submit-ToolkitTask -Name $script:T.Act_Dashboard -Kind 'Dashboard' -StayOnTab `
        -Arguments @{ IncludeRetention = [bool]$C.ChkDbRetention.IsChecked; IncludeMac = [bool]$C.ChkDbMac.IsChecked } -Script {
            Get-DashboardData -Log $logCallback -IncludeRetention:([bool]$TaskArgs.IncludeRetention) -IncludeMac:([bool]$TaskArgs.IncludeMac) `
                -Cancel $script:IsCancelled -ReportProgress $script:ReportProgress
        } -OnCompleted {
            # Fil de la fenetre : analyse (rapide, sans serveur) et affichage
            param($Result, $Task)
            $data = @($Result | Where-Object { $_ -and $_.PSObject.Properties['CollectedAt'] }) | Select-Object -Last 1
            if (-not $data) { return }
            if ($data.ServerName) { $script:ServerName = $data.ServerName }
            $seconds = if ($Task.StartedAt -and $Task.EndedAt) { ($Task.EndedAt - $Task.StartedAt).TotalSeconds } else { 0 }
            $script:DashboardSummary = Get-HealthSummary -Data $data -Thresholds $script:Settings.dashboard
            $script:DashboardData    = $data
            $script:PrevAnalysis     = $null
            $script:CameraRows       = @(Get-CameraViewRows -Data $data -Strings $script:T)
            $script:DeviceRows       = @(Get-DeviceViewRows -Data $data -CameraRows $script:CameraRows -Strings $script:T)
            Show-DashboardSummary -Summary $script:DashboardSummary -At $data.CollectedAt -Seconds $seconds
            Update-CameraView
            Write-UILog ($script:T.DB_LogDone -f @($script:DashboardSummary.Issues).Count)
        }
}

function Invoke-ClientReport {
    if (-not $script:DashboardSummary) {
        Show-ToolkitMessage -Text $script:T.DB_NoData -Icon Information | Out-Null
        return
    }
    try {
        $html = ConvertTo-HealthReportHtml -Summary $script:DashboardSummary -Strings $script:T `
            -ServerName $script:ServerName -CompanyName $script:Settings.branding.companyName `
            -AppVersion $script:AppVersion -GeneratedAt $script:DashboardData.CollectedAt
        $path = New-OutputFilePath -Directory $script:Config.outputDirectory -FileName $script:T.DB_ReportFileName `
            -Timestamp:$script:Config.timestampFiles
        [System.IO.File]::WriteAllText($path, $html, [System.Text.UTF8Encoding]::new($true))
        Write-UILog ($script:T.DB_ReportSaved -f $path) 'SUCCESS'
        Open-ToolkitPath -Path $path | Out-Null
    }
    catch { Write-UILog "ERREUR: $_" 'ERROR' }
}

Show-NotAnalysed

# ============================================================
# 7. EVENEMENTS
# ============================================================

# --- Navigation
foreach ($key in $script:NavItems.Keys) {
    $C[$script:NavItems[$key]].Add_Checked({
        param($eventSource, $e)
        [void]$e
        Show-Page -Name $eventSource.Tag
    })
}

$C.SnapshotMode.Add_SelectionChanged({
    $C.DateTimePanel.Visibility = if ($C.SnapshotMode.SelectedIndex -eq 1) { 'Visible' } else { 'Collapsed' }
})

# --- Actions (les fonctions sont definies dans src/Actions).
# Chaque action a une fonction : la carte de la page Exports, la tuile de l'accueil et
# les boutons de la page Cameras appellent la meme.
# Cameras des lignes selectionnees sur la page Cameras (en vue Peripheriques : celles du boitier)
function Get-SelectedCameraIds {
    if (Test-DeviceView) {
        $hw = $C.DevGrid.SelectedItem
        if (-not $hw) { return @() }
        return @($script:CameraRows | Where-Object { $_.HardwareId -and $_.HardwareId -eq $hw.Id -and $_.StateKey -ne 'Disabled' } | ForEach-Object { "$($_.Id)" })
    }
    return @(@($C.CamGrid.SelectedItems) | Where-Object { $_ -and $_.Id } | ForEach-Object { "$($_.Id)" })
}

function Invoke-SnapshotSelectedAction {
    # Sans -CameraIds (ou sans ligne selectionnee), l'action ouvre la fenetre de choix
    param([string[]]$CameraIds = @())
    $snap = Get-SnapshotDateTime; if (-not $snap.Ok) { return }
    Submit-ToolkitTask -Name $script:T.Act_SnapshotSel -Arguments @{ SnapshotTime = $snap.Time; CameraIds = $CameraIds } -Script {
        Get-SnapshotSelected -Config $script:Config -Log $logCallback -Cancel $script:IsCancelled `
            -SnapshotTime $TaskArgs.SnapshotTime -CameraIds $TaskArgs.CameraIds
    }
}

function Invoke-SnapshotAllAction {
    $snap = Get-SnapshotDateTime; if (-not $snap.Ok) { return }
    Submit-ToolkitTask -Name $script:T.Act_SnapshotAll -Arguments @{ SnapshotTime = $snap.Time } -Script {
        Get-SnapshotAll -Config $script:Config -Log $logCallback -Cancel $script:IsCancelled `
            -ReportProgress $script:ReportProgress -SnapshotTime $TaskArgs.SnapshotTime
    }
}

function Invoke-PtzSnapshotAction {
    $snap = Get-SnapshotDateTime; if (-not $snap.Ok) { return }
    Submit-ToolkitTask -Name $script:T.Act_SnapshotPtz -Arguments @{ SnapshotTime = $snap.Time } -Script {
        Get-PtzPresetSnapshot -Config $script:Config -Log $logCallback -Cancel $script:IsCancelled `
            -ReportProgress $script:ReportProgress -SnapshotTime $TaskArgs.SnapshotTime
    }
}

# Actions standard : meme signature (Config, Log, Cancel, ReportProgress).
# Le nom de la fonction passe par $TaskArgs : le bloc de code est transmis sous forme
# de texte a l'autre fil, les variables locales de cette fonction n'y existent pas.
function Invoke-StandardAction {
    param([string]$NameKey, [string]$Function)
    Submit-ToolkitTask -Name $script:T[$NameKey] -Arguments @{ Function = $Function } -Script {
        & $TaskArgs.Function -Config $script:Config -Log $logCallback -Cancel $script:IsCancelled `
            -ReportProgress $script:ReportProgress
    }
}

function Invoke-LicenseAction {
    Submit-ToolkitTask -Name $script:T.Act_License -Script { Get-VmsLicenseSummary -Log $logCallback }
}

$C.BtnSnapshotSelected.Add_Click({ Invoke-SnapshotSelectedAction })
$C.BtnSnapshotAll.Add_Click({      Invoke-SnapshotAllAction })
$C.BtnPtzSnapshot.Add_Click({      Invoke-PtzSnapshotAction })
$C.BtnExportHardware.Add_Click({   Invoke-StandardAction 'Act_ExportHW'   'Export-HardwareReport' })
$C.BtnGroupByModel.Add_Click({     Invoke-StandardAction 'Act_GroupModel' 'Set-CameraGroupByModel' })
$C.BtnAlarms.Add_Click({           Invoke-StandardAction 'Act_Alarms'     'New-BulkAlarm' })
$C.BtnPlaybackReport.Add_Click({   Invoke-StandardAction 'Act_Playback'   'Get-PlaybackReport' })
$C.BtnRecordingStats.Add_Click({   Invoke-StandardAction 'Act_RecStats'   'Get-RecordingStats' })
$C.BtnLicenseInfo.Add_Click({      Invoke-LicenseAction })
$C.BtnGroupContent.Add_Click({     Invoke-StandardAction 'Act_GroupContent' 'Get-CameraGroupContent' })

# --- Page Cameras : export de la liste affichee (filtre et recherche appliques) et copie
$C.BtnCamCsv.Add_Click({
    $devices = Test-DeviceView
    $rows = if ($devices) { @(ConvertTo-DeviceExportRows -Rows @($C.DevGrid.ItemsSource) -Strings $script:T) }
            else { @(ConvertTo-CameraExportRows -Rows @($C.CamGrid.ItemsSource) -Strings $script:T) }
    if ($rows.Count -eq 0) { Write-UILog $(if ($devices) { $script:T.DV_NoRows } else { $script:T.CV_NoRows }) 'WARN'; return }
    $sev = @(foreach ($r in @($(if ($devices) { $C.DevGrid.ItemsSource } else { $C.CamGrid.ItemsSource }))) {
        if ($r.StateKey -eq 'Offline') { 'error' } elseif ($r.StateKey -in @('Partial', 'Unknown')) { 'warn' } else { '' } })
    $title = if ($devices) { $script:T.DV_Title } else { $script:T.CV_Title }
    $file  = if ($devices) { $script:T.DV_FileName } else { $script:T.CV_FileName }
    Submit-ToolkitTask -Name $script:T.Act_CamCsv -StayOnTab -Arguments @{ Rows = $rows; Severity = $sev; Title = $title; File = $file } -Script {
        Export-ToolkitReportTable -Config $script:Config -Rows @($TaskArgs.Rows) -Severity @($TaskArgs.Severity) `
            -FileName $TaskArgs.File -SheetName $TaskArgs.Title -Title $TaskArgs.Title -Log $logCallback
    }
})
# --- Fiches camera / peripherique : une petite icone "copier" a cote de chaque valeur.
# Le bouton porte dans Tag le nom du texte a copier (ex. CpDetAddress -> DetAddress).
$script:CopyValueNames = @('DetName', 'DetModel', 'DetServer', 'DetAddress', 'DetMac', 'DetHardware', 'DetRetention', 'DetFirst', 'DetLast',
                           'DevName', 'DevModel', 'DevServer', 'DevAddress', 'DevMac')
$script:CopyIcons = @($script:CopyValueNames | ForEach-Object { $C["Cp$_"] } | Where-Object { $_ })
$script:CopyGlyph = [string][char]0xE8C8   # icone "copier"
$script:CopyDone  = [string][char]0xE73E   # coche
$script:CopyResetTimer = [System.Windows.Threading.DispatcherTimer]::new()
$script:CopyResetTimer.Interval = [TimeSpan]::FromSeconds(1.5)
$script:CopyResetTimer.Add_Tick({
    $script:CopyResetTimer.Stop()
    foreach ($b in $script:CopyIcons) { $b.Content = $script:CopyGlyph; $b.ClearValue([System.Windows.Controls.Control]::ForegroundProperty) }
})
function Update-CopyIcons {
    # Pas d'icone devant une valeur vide ou "-"
    foreach ($b in $script:CopyIcons) {
        $v = "$($C["$($b.Tag)"].Text)".Trim()
        $b.IsEnabled = ($v -and $v -ne '-')
    }
}
foreach ($b in $script:CopyIcons) {
    $label = $C["Lbl$($b.Tag)"]
    $what  = if ($label) { $label.Text } elseif ("$($b.Tag)" -eq 'DevName') { $C.LblDetHardware.Text } else { $script:T.CV_ColName }
    $b.ToolTip = $script:T.CV_CopyValue -f $what
    Set-AutomationName $b ($script:T.CV_CopyValue -f $what) ''
    $b.Add_Click({
        param($sender)
        $v = "$($C["$($sender.Tag)"].Text)".Trim()
        if (-not $v -or $v -eq '-') { return }
        try {
            [System.Windows.Clipboard]::SetText($v)
            $sender.Content = $script:CopyDone
            $sender.Foreground = New-SolidBrush '#0F7B0F'
            $script:CopyResetTimer.Stop(); $script:CopyResetTimer.Start()
        }
        catch { Write-UILog ($script:T.App_OpenFailed -f $_) 'WARN' }
    })
}
$C.DevGrid.Add_SelectionChanged({ Update-CameraDetail; Update-CopyIcons })

# --- Copie des parametres de flux : camera modele (bouton de la fiche), puis cameras
# cibles selectionnees dans la liste (Ctrl+clic, Maj+clic), puis "Appliquer".
$script:StreamSource = $null
function Get-StreamCopyTargetIds {
    if (-not $script:StreamSource) { return @() }
    return @(@($C.CamGrid.SelectedItems) | Where-Object { $_ -and "$($_.Id)" -and "$($_.Id)" -ne "$($script:StreamSource.Id)" } |
        ForEach-Object { "$($_.Id)" } | Select-Object -Unique)
}
function Update-StreamCopyBar {
    $src = $script:StreamSource
    $C.StreamCopyBar.Visibility = if ($src -and -not (Test-DeviceView)) { 'Visible' } else { 'Collapsed' }
    if (-not $src) { return }
    $model = if ($src.Model) { $src.Model } else { '-' }
    $C.StreamCopyText.Text = $script:T.SC_BarText -f $src.Name, $model
    $n = @(Get-StreamCopyTargetIds).Count
    $C.StreamCopyHint.Text = if ($n) { $script:T.SC_BarSelected -f $n } else { $script:T.SC_BarHint }
    $C.BtnStreamApply.Content = $script:T.SC_BtnApply -f $n
    $C.BtnStreamApply.IsEnabled = ($n -gt 0 -and ([bool]$C.ChkStreamSettings.IsChecked -or [bool]$C.ChkStreamLayout.IsChecked))
}
$C.BtnDetStreamSource.Add_Click({
    $row = $C.CamGrid.SelectedItem
    if (-not $row -or -not "$($row.Id)") { return }
    $script:StreamSource = $row
    Update-StreamCopyBar
    Write-UILog ($script:T.SC_LogSourceChosen -f $row.Name) 'INFO'
})
$C.BtnStreamCancel.Add_Click({ $script:StreamSource = $null; Update-StreamCopyBar })
$C.CamGrid.Add_SelectionChanged({ Update-StreamCopyBar })
foreach ($chk in @($C.ChkStreamSettings, $C.ChkStreamLayout)) { $chk.Add_Click({ Update-StreamCopyBar }) }
$C.BtnStreamApply.Add_Click({
    $ids = @(Get-StreamCopyTargetIds)
    if (-not $script:StreamSource -or $ids.Count -eq 0) { return }
    Submit-ToolkitTask -Name $script:T.Act_StreamCopy -Arguments @{
        SourceId = "$($script:StreamSource.Id)"; TargetIds = [string[]]$ids
        CopySettings = [bool]$C.ChkStreamSettings.IsChecked; CopyLayout = [bool]$C.ChkStreamLayout.IsChecked
    } -Script {
        Copy-CameraStreamSettings -Config $script:Config -Log $logCallback -Cancel $script:IsCancelled `
            -ReportProgress $script:ReportProgress -SourceId $TaskArgs.SourceId -TargetIds $TaskArgs.TargetIds `
            -CopySettings $TaskArgs.CopySettings -CopyLayout $TaskArgs.CopyLayout
    }
})
# Carte de la page Modifications : la copie se fait depuis la page Cameras
$C.BtnStreamCopy.Content = $script:T.SC_BtnOpenCameras
$C.BtnStreamCopy.Add_Click({
    Show-Page -Name 'Cameras'
    $C.ViewCameras.IsChecked = $true
    Write-UILog $script:T.SC_LogHowTo 'INFO'
})

# --- Tuiles de l'accueil
$C.TileExportHW.Add_Click({     Invoke-StandardAction 'Act_ExportHW'   'Export-HardwareReport' })
$C.TileSnapshots.Add_Click({    Show-Page -Name 'Exports' })    # le mode live / date se choisit sur la page Exports
$C.TileGroupContent.Add_Click({ Invoke-StandardAction 'Act_GroupContent' 'Get-CameraGroupContent' })
$C.TileReport.Add_Click({       Invoke-ClientReport })
$C.TileGroupByModel.Add_Click({ Invoke-StandardAction 'Act_GroupModel' 'Set-CameraGroupByModel' })
$C.TileAlarms.Add_Click({       Invoke-StandardAction 'Act_Alarms'     'New-BulkAlarm' })
# --- Sante (lecture seule) : boutons de la page Exports et tuiles de l'accueil
$C.BtnDetailedStatus.Add_Click({  Invoke-StandardAction 'Act_DetailedStatus' 'Get-CameraDetailedStatus' })
$C.TileDetailedStatus.Add_Click({ Invoke-StandardAction 'Act_DetailedStatus' 'Get-CameraDetailedStatus' })
$C.BtnRetention.Add_Click({       Invoke-StandardAction 'Act_Retention'      'Test-RetentionCompliance' })
$C.TileRetention.Add_Click({      Invoke-StandardAction 'Act_Retention'      'Test-RetentionCompliance' })

# --- Analyse de sante
$C.BtnAnalyse.Add_Click({    Invoke-DashboardRefresh })
$C.BtnDbRefresh.Add_Click({  Invoke-DashboardRefresh })
$C.BtnCamAnalyse.Add_Click({ Invoke-DashboardRefresh })
$C.BtnCamRefresh.Add_Click({ Invoke-DashboardRefresh })
$C.BtnDbReport.Add_Click({   Invoke-ClientReport })

# --- Page Cameras
$C.BtnCamExport.Add_Click({   Invoke-StandardAction 'Act_ExportHW' 'Export-HardwareReport' })
$C.BtnCamSnapshot.Add_Click({ Invoke-SnapshotSelectedAction -CameraIds (Get-SelectedCameraIds) })
$C.CamFilter.Add_TextChanged({ Update-CameraView })
foreach ($chip in @($C.ChipAll, $C.ChipOnline, $C.ChipOffline, $C.ChipUnknown, $C.ChipDisabled)) {
    $chip.Add_Checked({ $script:CamSpecialFilter = ''; Update-CameraView })
}
foreach ($v in @($C.ViewCameras, $C.ViewDevices)) { $v.Add_Checked({ Update-CameraView; Update-StreamCopyBar }) }
$C.CamGrid.Add_SelectionChanged({ Update-CameraDetail; Update-CopyIcons })

# Lien "Voir la liste" d'un point d'attention : ouvre la page Cameras filtree sur les hors ligne.
# Un seul gestionnaire pour toute la liste (les boutons sont crees par le modele XAML).
$C.DbIssues.AddHandler([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent,
    [System.Windows.RoutedEventHandler]{
        param($eventSource, $e)
        [void]$eventSource
        $btn = $e.OriginalSource
        if ($btn -isnot [System.Windows.Controls.Button]) { return }
        switch ("$($btn.Tag)") {
            { "$_" -like 'Cameras:*' } {
                Show-CameraList -Filter ("$($btn.Tag)".Substring(8))
            }
            { $_ -in 'Servers', 'Licenses' } {
                # Toujours ouvrir (jamais refermer) depuis un point d'attention, puis faire defiler jusqu'au panneau
                $script:DashboardDetailKind = ''
                Switch-DashboardDetail -Kind "$($btn.Tag)"
                $C.DbDetailPanel.BringIntoView()
            }
        }
    })

# Cartes cliquables de l'accueil et panneau de detail
$C.BtnKpiServers.Add_Click({ Switch-DashboardDetail -Kind 'Servers' })
$C.BtnKpiLicenses.Add_Click({ Switch-DashboardDetail -Kind 'Licenses' })
$C.BtnKpiHardware.Add_Click({ Switch-DashboardDetail -Kind 'Hardware' })
# "Voir les cameras" d'un modele : page Cameras filtree sur le modele
$C.DbHwModels.AddHandler([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent,
    [System.Windows.RoutedEventHandler]{
        param($eventSource, $e)
        [void]$eventSource
        $btn = $e.OriginalSource
        if ($btn -is [System.Windows.Controls.Button] -and "$($btn.Tag)") {
            Show-CameraList -Filter 'All' -Text "$($btn.Tag)" -Devices
        }
    })
$C.BtnDbDetailClose.Add_Click({ Switch-DashboardDetail -Kind '' })
# "Voir les cameras" d'un serveur : page Cameras filtree sur le nom du serveur
$C.DbDetailServers.AddHandler([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent,
    [System.Windows.RoutedEventHandler]{
        param($eventSource, $e)
        [void]$eventSource
        $btn = $e.OriginalSource
        if ($btn -is [System.Windows.Controls.Button] -and "$($btn.Tag)") {
            Show-CameraList -Filter 'All' -Text "$($btn.Tag)"
        }
    })

# --- Journal
$C.BtnClearLog.Add_Click({ $C.LogOutput.Document.Blocks.Clear(); $script:LogLiveRun = $null })

# --- Diagnostic : dossier des journaux et pack a envoyer pour analyse
$C.BtnLogFolder.Add_Click({
    $dir = $script:ToolkitLogDirectory
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -Path $dir -ItemType Directory -Force | Out-Null }
    try { Open-ToolkitPath -Path $dir | Out-Null } catch { Write-UILog ($script:T.App_OpenFailed -f $_) 'WARN' }
})

$C.BtnDiagnostic.Add_Click({
    # Description facultative du probleme, jointe au pack
    $notes = Read-ToolkitInput -Prompt $script:T.DG_NotesPrompt -Title $script:T.DG_Title -ConfirmLabel $script:T.DG_BtnCreate
    # Etat de la fenetre lu ICI (fil de la fenetre), puis transmis a la tache
    $extra = [ordered]@{ 'Serveur connecte' = [bool]$script:IsConnected }
    if ($script:DashboardSummary) {
        $cams = $script:DashboardSummary.Cameras
        $extra['Cameras (actives / hors ligne)'] = "$($cams.Enabled) / $($cams.Offline)"
        $extra['Serveurs d''enregistrement'] = $script:DashboardSummary.RecordingServers
    }
    $extra['Mode des taches'] = if (Test-BackgroundMode) { 'arriere-plan' } else { 'classique' }
    $servers = @(@($script:ServerName) + @($script:DashboardData.ServerName) | Where-Object { $_ })
    # Noms deja en memoire (derniere analyse du tableau de bord) : aucune requete au serveur
    $recorders = @(); $cameras = @()
    if ($script:DashboardData) {
        $recorders = @(@($script:DashboardData.RecordingServers | ForEach-Object { "$($_.Name)" }) +
                       @($script:DashboardData.Cameras | ForEach-Object { "$($_.RecordingServer)" }) |
                       Where-Object { $_ } | Select-Object -Unique)
        $cameras = @($script:DashboardData.Cameras | ForEach-Object { "$($_.Name)" } | Where-Object { $_ })
    }
    $diagArgs = @{ Notes = $notes; Extra = $extra; ServerNames = $servers; RecorderNames = $recorders; CameraNames = $cameras }
    Submit-ToolkitTask -Name $script:T.DG_Title -Arguments $diagArgs -Script {
        $envInfo = Get-ToolkitEnvironmentInfo -Lang $script:Lang
        foreach ($k in $TaskArgs.Extra.Keys) { $envInfo[$k] = $TaskArgs.Extra[$k] }
        $pkg = New-DiagnosticPackage -LogDirectory $script:ToolkitLogDirectory `
            -OutputDirectory $script:Config.outputDirectory -Settings $script:Settings `
            -EnvironmentInfo $envInfo -ServerNames $TaskArgs.ServerNames -Notes $TaskArgs.Notes `
            -RecorderNames $TaskArgs.RecorderNames -CameraNames $TaskArgs.CameraNames
        & $logCallback ($script:T.DG_Done -f $pkg.LogFiles)
        & $logCallback $script:T.DG_Anonymized
        Register-ActionOutput -Path $pkg.Path
    }
})

# --- Filet de securite : une erreur non prevue dans un bouton ne ferme pas l'application
$script:Window.Dispatcher.Add_UnhandledException({
    param($eventSource, $e)
    [void]$eventSource
    Write-ToolkitErrorLog $e.Exception -Context 'Erreur non geree (interface)'
    try { Write-UILog ("ERREUR: $($e.Exception.Message)") 'ERROR' } catch { Write-Verbose $_ }
    $e.Handled = $true
})

# --- Panneau "Taches en cours" : masquer les taches terminees
$C.BtnTasksHide.Add_Click({
    foreach ($t in @(Get-ToolkitTaskState -Queue $script:TaskQueue)) {
        if ($t.Status -notin 'Queued', 'Running') { [void]$script:HiddenTaskIds.Add([int]$t.Id) }
    }
    Update-TaskPanel
})

# --- Dossier de sortie (persiste dans les parametres)
$C.BtnOpenOutput.Add_Click({
    $dir = $script:Config.outputDirectory
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -Path $dir -ItemType Directory -Force | Out-Null }
    Open-ToolkitPath -Path $dir | Out-Null
})

# --- Format des rapports : enregistre le choix (page Exports ou fenetre d'export)
function Set-ToolkitReportFormats {
    param([bool]$Html, [bool]$Xlsx, [bool]$Csv)
    if (-not ($Html -or $Xlsx -or $Csv)) { $Html = $true }   # toujours au moins un format
    $r = $script:Settings.reports
    if ([bool]$r.html -eq $Html -and [bool]$r.xlsx -eq $Xlsx -and [bool]$r.csv -eq $Csv) { return }
    $script:Settings.reports = [ordered]@{ html = $Html; xlsx = $Xlsx; csv = $Csv }
    try { $script:Settings = Save-ToolkitSettings -AppRoot $script:AppRoot -Settings $script:Settings }
    catch { Write-ToolkitErrorLog $_ -Context 'Enregistrement du format des rapports' -Level 'WARN' }
    Update-RuntimeConfig
    Update-SettingsView
}
$script:SyncingFormats = $false
$onFormatChanged = {
    if ($script:SyncingFormats) { return }
    $h = [bool]$C.ChkFmtHtml.IsChecked; $x = [bool]$C.ChkFmtXlsx.IsChecked; $v = [bool]$C.ChkFmtCsv.IsChecked
    if (-not ($h -or $x -or $v)) {
        # Decocher le dernier format : on le recoche (il en faut au moins un)
        $script:SyncingFormats = $true
        try { $this.IsChecked = $true } finally { $script:SyncingFormats = $false }
        return
    }
    Set-ToolkitReportFormats -Html $h -Xlsx $x -Csv $v
}
foreach ($chk in @($C.ChkFmtHtml, $C.ChkFmtXlsx, $C.ChkFmtCsv)) {
    $chk.Add_Checked($onFormatChanged); $chk.Add_Unchecked($onFormatChanged)
}

$C.BtnOutputDir.Add_Click({
    $dialog = [System.Windows.Forms.FolderBrowserDialog]::new()
    $dialog.Description         = $script:T.App_ChooseDir
    $dialog.SelectedPath        = $script:Config.outputDirectory
    $dialog.ShowNewFolderButton = $true
    if ($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $script:Settings.outputDirectory = ConvertTo-ToolkitRelativePath -AppRoot $script:AppRoot -Path $dialog.SelectedPath
        $script:Settings = Save-ToolkitSettings -AppRoot $script:AppRoot -Settings $script:Settings
        Update-RuntimeConfig
        Update-SettingsView
        Write-UILog ($script:T.App_OutputChanged -f $script:Config.outputDirectory) 'INFO'
    }
})

# --- Parametres
function Open-SettingsDialog {
    if (-not $C.BtnSettings.IsEnabled) { return }
    $result = Show-SettingsWindow -AppRoot $script:AppRoot -Settings $script:Settings -Owner $script:Window
    # Mise a jour trouvee depuis "A propos" : bandeau de l'accueil
    if ($script:PendingUpdate) { Show-UpdateBanner }
    if ($result) {
        $script:Settings = $result
        Update-RuntimeConfig
        Update-SettingsView
        Set-DebugLogging -Enabled ([bool]$script:Settings.debugLogging)
        Update-TaskEngineMode
        Update-TaskView
        Write-ActivityLog ("Parametres enregistres : " + (ConvertTo-Json -InputObject $script:Settings -Depth 5 -Compress)) -Level 'DEBUG'
        Write-UILog $script:T.ST_Saved 'SUCCESS'
    }
}
$C.BtnSettings.Add_Click({ Open-SettingsDialog })

# --- Raccourcis clavier : F5 = analyser, Ctrl+F = rechercher une camera, Ctrl+, = parametres
$script:Window.Add_PreviewKeyDown({
    param($eventSource, $e)
    [void]$eventSource
    $ctrl = ([System.Windows.Input.Keyboard]::Modifiers -band [System.Windows.Input.ModifierKeys]::Control) -ne 0
    if ($e.Key -eq [System.Windows.Input.Key]::F5 -and -not $ctrl) {
        if ($C.BtnAnalyse.IsEnabled) { Invoke-DashboardRefresh }
        $e.Handled = $true
    }
    elseif ($ctrl -and $e.Key -eq [System.Windows.Input.Key]::F) {
        Show-Page -Name 'Cameras'
        # Differe : la page vient d'etre rendue visible, le champ n'accepte le focus qu'apres
        $script:Window.Dispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Input,
            [Action]{ [void]$C.CamFilter.Focus(); $C.CamFilter.SelectAll() }) | Out-Null
        $e.Handled = $true
    }
    elseif ($ctrl -and $e.Key -eq [System.Windows.Input.Key]::OemComma) {
        Open-SettingsDialog
        $e.Handled = $true
    }
})

# Case "adresses MAC" (deux endroits de l'accueil) : memorisee
foreach ($chk in @($C.ChkDbMac, $C.ChkDbMac2)) {
    $chk.Add_Click({
        param($eventSource, $e)
        [void]$e
        $value = [bool]$eventSource.IsChecked
        $C.ChkDbMac.IsChecked  = $value
        $C.ChkDbMac2.IsChecked = $value
        $script:Settings.dashboard.includeMac = $value
        try { $script:Settings = Save-ToolkitSettings -AppRoot $script:AppRoot -Settings $script:Settings } catch { Write-Verbose $_ }
    })
}

# Case "inclure la retention" (presente a deux endroits de l'accueil) : memorisee
foreach ($chk in @($C.ChkDbRetention, $C.ChkDbRetention2)) {
    $chk.Add_Click({
        param($eventSource, $e)
        [void]$e
        $value = [bool]$eventSource.IsChecked
        $C.ChkDbRetention.IsChecked  = $value
        $C.ChkDbRetention2.IsChecked = $value
        $script:Settings.dashboard.includeRetention = $value
        try { $script:Settings = Save-ToolkitSettings -AppRoot $script:AppRoot -Settings $script:Settings } catch { Write-Verbose $_ }
    })
}

# --- Changement de serveur (sans redemarrer l'application)
$C.BtnChangeServer.Add_Click({
    $C.StatusText.Text = $script:T.CN_Changing
    Update-UiNow
    try { Disconnect-ManagementServer -ErrorAction SilentlyContinue } catch { Write-Verbose $_ }
    $script:IsConnected = $false
    Write-UILog $script:T.CN_Disconnected 'WARN'

    if (Connect-Toolkit) {
        Write-UILog ($script:T.CN_Connected -f $script:ServerName) 'SUCCESS'
        # Les resultats du tableau de bord concernaient l'ancien serveur : on en garde
        # seulement une ligne de rappel sur l'accueil.
        if ($script:DashboardSummary -and $script:DashboardData) {
            $script:PrevAnalysis = @{
                Server     = $script:DashboardData.ServerName
                At         = $script:DashboardData.CollectedAt
                IssueCount = @($script:DashboardSummary.Issues).Count
            }
        }
        $script:DashboardSummary = $null
        $script:DashboardData    = $null
        $script:CameraRows       = @()
        $script:DeviceRows       = @()
        $C.DbIssues.ItemsSource  = $null
        $script:DashboardDetailKind = ''
        Update-DashboardDetail
        $C.DbStatusPill.Visibility = 'Collapsed'
        $C.DbLastRefresh.Text      = ''
        Show-NotAnalysed
        Update-ConnectionView
        if ($script:Settings.dashboard.refreshOnStart) { Invoke-DashboardRefresh }
    }
    else { Update-ConnectionView }
})

$script:Window.Add_Closing({
    param($eventSource, $e)
    [void]$eventSource
    $running = Get-RunningToolkitTask -Queue $script:TaskQueue
    if ($running -and -not $script:UiThreadTaskRunning) {
        $answer = Show-ToolkitMessage -Text ($script:T.TK_CloseBusy -f $running.Name) -Buttons YesNo -Icon Warning `
            -ConfirmLabel $script:T.TK_BtnQuitAnyway -CancelLabel $script:T.TK_BtnKeepWorking -Destructive
        if ("$answer" -ne 'Yes') {
            $e.Cancel = $true
            # Fermeture annulee : la mise a jour preparee est abandonnee (aucun updater lance)
            if ($script:UpdatePackage) {
                Remove-ToolkitUpdatePackage -Package $script:UpdatePackage
                $script:UpdatePackage = $null
                Write-UILog $script:T.SC_AppUpdateCancelled 'WARN'
            }
            return
        }
    }
    Save-MainWindowPlacement
    $script:TaskTimer.Stop()
    $script:WatchdogTimer.Stop()
    # ORDRE IMPORTANT : d'abord arreter le moteur (annulation puis arret force, 8 s au plus),
    # ENSUITE se deconnecter. Sinon l'action en cours perdrait la connexion en plein appel.
    if ($script:TaskEngine) {
        Stop-ToolkitTaskEngine -Engine $script:TaskEngine -WaitSeconds 8
        $stopOutcome = $script:TaskEngine.StopOutcome
        if ($stopOutcome -eq 'Abandoned') {
            Write-ActivityLog "Fermeture : la tache en arriere-plan ne repond pas a l'arret force ; deconnexion quand meme" -Level 'WARN' -LogDirectory $script:Config.logDirectory
        }
        else { Write-ActivityLog "Fermeture : moteur d'arriere-plan arrete ($stopOutcome)" -Level 'DEBUG' -LogDirectory $script:Config.logDirectory }
        $script:TaskEngine = $null
    }
    Write-ActivityLog -Message $script:T.App_Closing -Level 'INFO' -LogDirectory $script:Config.logDirectory
    try { Disconnect-ManagementServer } catch { Write-Verbose $_ }
    Set-DebugLogging -Enabled $false
    Show-Console
})

# --- Mise a jour detectee par le Launcher : bandeau d'information sur l'accueil
# Adresse ouverte dans le navigateur uniquement si c'est du https vers GitHub
# (les adresses sont construites dans UpdateCheck.ps1, ceci est une ceinture de securite).
function Test-UpdateLinkSafe {
    param([string]$Url)
    $uri = $null
    return [bool]($Url -and [System.Uri]::TryCreate($Url, [System.UriKind]::Absolute, [ref]$uri) -and
        $uri.Scheme -eq 'https' -and $uri.Host -match '(^|\.)github\.com$')
}

function Show-UpdateBanner {
    $upd = $script:PendingUpdate
    if (-not $upd) { $C.UpdateBanner.Visibility = 'Collapsed'; return }
    $C.UpdateTitle.Text = $script:T.HM_UpdateText -f $upd.Version
    $C.BtnUpdateNotes.Visibility = if (Test-UpdateLinkSafe "$($upd.NotesUrl)") { 'Visible' } else { 'Collapsed' }
    if (Test-UpdateDirectInstall) {
        # Installation directe : archive de confiance + empreinte SHA256 publiees
        $C.UpdateSub.Text = $script:T.HM_UpdateSubInstall
        $C.BtnUpdateDownload.Content = if ($script:UpdateInstallAttempts -gt 0) { $script:T.UP_Retry -f $upd.Version } else { $script:T.HM_UpdateInstall -f $upd.Version }
        $C.BtnUpdateDownload.Visibility = 'Visible'
    }
    else {
        # Secours : lien de telechargement (release pas encore prete, echec precedent...)
        $C.UpdateSub.Text = $script:T.HM_UpdateSub
        $C.BtnUpdateDownload.Content = $script:T.HM_UpdateDownload
        $C.BtnUpdateDownload.Visibility = if (Test-UpdateLinkSafe "$($upd.DownloadUrl)") { 'Visible' } else { 'Collapsed' }
    }
    $C.UpdateBanner.Visibility = 'Visible'
}

# Vrai si la mise a jour en attente peut etre installee directement. Apres un premier
# echec : "Reessayer" ; apres le deuxieme, on ne propose plus que le lien de telechargement.
$script:UpdateInstallFailed = $false
$script:UpdateInstallAttempts = 0

function Format-UpdateDownloadProgress {
    # Pure : texte du bouton pendant le telechargement ("Telechargement : 45 / 118 Mo")
    param([AllowNull()] $Progress)
    if (-not $Progress -or [long]$Progress.Received -le 0) { return $script:T.UP_Downloading }
    $got = [Math]::Round(([double]$Progress.Received) / 1MB)
    if ([long]$Progress.Total -gt 0) {
        return ($script:T.UP_DownloadProgress -f $got, [Math]::Round(([double]$Progress.Total) / 1MB))
    }
    return ($script:T.UP_DownloadProgressNoTotal -f $got)
}
function Test-UpdateDirectInstall {
    return ((-not $script:UpdateInstallFailed) -and (Test-ToolkitUpdateInstallable -Update $script:PendingUpdate))
}

# Mise a jour telechargee et verifiee, en attente de la fermeture DEFINITIVE de la
# fenetre. L'updater n'est lance qu'apres ShowDialog (fin du script) : si la fermeture
# est annulee, aucun updater ne tourne.
# Sequence : confirmation -> telechargement verifie (SHA256) -> fermeture -> Updater.ps1
# remplace les fichiers (UserData, Logs, Output conserves) -> relance du .bat.
$script:UpdatePackage = $null
$script:UpdateInstalling = $false

function Install-PendingUpdate {
    $upd = $script:PendingUpdate
    if (-not $upd -or $script:UpdateInstalling -or -not (Test-UpdateDirectInstall)) { return }
    # Une action en cours serait coupee net par la fermeture : on refuse
    $running = Get-RunningToolkitTask -Queue $script:TaskQueue
    if ($running -or $script:UiThreadTaskRunning) {
        $name = if ($running) { $running.Name } else { '' }
        Show-ToolkitMessage -Text ($script:T.UP_BusyRefused -f $name) -Title $script:T.SC_AppUpdateTitle -Icon Warning | Out-Null
        return
    }
    $answer = Show-ToolkitMessage -Text ($script:T.UP_Confirm -f $upd.Version, $script:AppVersion) `
        -Title $script:T.SC_AppUpdateTitle -Buttons YesNo -Icon Question `
        -ConfirmLabel $script:T.UP_ConfirmBtn -CancelLabel $script:T.TK_BtnKeepWorking
    if ("$answer" -ne 'Yes') { return }

    $script:UpdateInstalling = $true
    $C.BtnUpdateDownload.IsEnabled = $false
    $C.BtnUpdateDownload.Content = $script:T.UP_Downloading
    Write-UILog $script:T.UP_Downloading 'INFO'
    try {
        # Telechargement + verification + extraction hors du fil de la fenetre (archive ~120 Mo)
        $job = Start-ToolkitUpdatePackageAsync -Update $upd
        $script:UpdateDownloadProgress = $job.Progress
        $script:UpdatePackage = Wait-ToolkitUpdatePackage -Job $job -OnWait {
            $C.BtnUpdateDownload.Content = Format-UpdateDownloadProgress -Progress $script:UpdateDownloadProgress
            Update-UiNow
        }
        Write-ActivityLog "Mise a jour $($upd.Tag) telechargee et verifiee (SHA256) : fermeture de l'application" -Level 'INFO'
        $script:Window.Close()
    }
    catch {
        Write-ToolkitErrorLog $_ -Context 'Mise a jour de l application'
        $script:UpdateInstallAttempts++
        # Deux echecs : on arrete d'insister, le bandeau repasse au lien de telechargement
        if ($script:UpdateInstallAttempts -ge 2) { $script:UpdateInstallFailed = $true }
        $msg = if ($script:UpdateInstallFailed) { $script:T.UP_FailedLink } else { $script:T.UP_FailedRetry }
        Show-ToolkitError -Message $msg -Details $_.Exception.Message -Title $script:T.SC_AppUpdateTitle
    }
    finally {
        $script:UpdateInstalling = $false
        $C.BtnUpdateDownload.IsEnabled = $true
        Show-UpdateBanner
    }
}

function Open-UpdateLink {
    param([string]$Url)
    if (-not (Test-UpdateLinkSafe $Url)) { return }
    try {
        Start-Process -FilePath $Url | Out-Null
        Write-ActivityLog "Mise a jour : ouverture de $Url" -Level 'INFO'
    }
    catch { Write-UILog ($script:T.App_OpenFailed -f $_) 'WARN' }
}

$C.BtnUpdateDownload.Add_Click({
    if (Test-UpdateDirectInstall) { Install-PendingUpdate; return }
    $upd = $script:PendingUpdate
    if ($upd) {
        Open-UpdateLink "$($upd.DownloadUrl)"
        Write-UILog ($script:T.HM_UpdateDownloadHint -f $upd.Version) 'INFO'
    }
})
$C.BtnUpdateNotes.Add_Click({
    $upd = $script:PendingUpdate
    if ($upd) { Open-UpdateLink "$($upd.NotesUrl)" }
})
# "Masquer" repousse la proposition au prochain lancement (comme l'ancien "Non")
$C.BtnUpdateClose.Add_Click({
    $script:PendingUpdate = $null
    Show-UpdateBanner
})

# ============================================================
# AFFICHAGE
# ============================================================

Write-UILog $script:T.App_Started 'SUCCESS'
Write-UILog ($script:T.App_OutputDir -f $script:Config.outputDirectory)
Show-UpdateBanner

# Compte rendu de la derniere mise a jour directe (ecrit par Updater.ps1 dans %TEMP%)
try {
    $script:UpdaterReport = Get-ToolkitUpdaterReport
    if ($script:UpdaterReport) {
        Write-ActivityLog "Compte rendu de l'updater : $($script:UpdaterReport.Result)`n$($script:UpdaterReport.Text)" -Level 'INFO'
        if ($script:UpdaterReport.Result -eq 'Updated') { Write-UILog ($script:T.UP_Done -f $script:AppVersion) 'SUCCESS' }
        else {
            Write-UILog ($script:T.UP_ReportFailed -f $script:UpdaterReport.Result) 'WARN'
            $script:Window.Dispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::ContextIdle, [Action]{
                Show-ToolkitError -Message ($script:T.UP_ReportFailed -f $script:UpdaterReport.Result) `
                    -Details $script:UpdaterReport.Text -Title $script:T.SC_AppUpdateTitle
            }) | Out-Null
        }
    }
}
catch { Write-ToolkitErrorLog $_ -Context 'Compte rendu de mise a jour' -Level 'WARN' }

# Boites de dialogue rattachees a la fenetre principale (fil de la fenetre : objet WPF ;
# fil d'arriere-plan : handle Windows, transmis au demarrage du moteur)
$script:ToolkitDialogOwner = $script:Window
$script:ToolkitOwnerHandle = 0
$script:Window.Add_SourceInitialized({
    try { $script:ToolkitOwnerHandle = [long][System.Windows.Interop.WindowInteropHelper]::new($script:Window).Handle }
    catch { Write-ToolkitErrorLog $_ -Context 'Handle de la fenetre principale' -Level 'WARN' }
})

$script:Window.Add_Loaded({
    $script:Window.Activate()
    $script:TaskTimer.Start()
    $script:WatchdogTimer.Start()
    if (Test-BackgroundMode) {
        # Prechauffage differe : la fenetre s'affiche d'abord, puis le runspace charge
        # les modules pendant que l'utilisateur lit l'ecran.
        $script:Window.Dispatcher.BeginInvoke(
            [System.Windows.Threading.DispatcherPriority]::ApplicationIdle,
            [Action]{ Start-BackgroundEngine }) | Out-Null
    }
    if ($script:Settings.dashboard.refreshOnStart) {
        # Differe : la fenetre s'affiche d'abord, l'analyse demarre ensuite
        $script:Window.Dispatcher.BeginInvoke(
            [System.Windows.Threading.DispatcherPriority]::ContextIdle,
            [Action]{ Invoke-DashboardRefresh }) | Out-Null
    }
})
[void]$script:Window.ShowDialog()

# Fenetre fermee pour de bon : on peut lancer l'updater, qui attend la fin de CE processus
if ($script:UpdatePackage) {
    try {
        Start-ToolkitUpdater -AppRoot $script:AppRoot -Package $script:UpdatePackage -ParentPid $PID
        Write-ActivityLog "Updater lance (attend la fin du processus $PID)" -Level 'INFO' -LogDirectory $script:Config.logDirectory
    }
    catch {
        Write-ToolkitErrorLog $_ -Context 'Lancement de l updater'
        Remove-ToolkitUpdatePackage -Package $script:UpdatePackage
        Show-ToolkitMessage -Text ($script:T.SC_AppUpdateErr -f $_.Exception.Message) `
            -Title $script:T.SC_AppUpdateTitle -Icon Error | Out-Null
    }
}
