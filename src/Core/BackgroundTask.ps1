<#
.SYNOPSIS
    Moteur d'execution des actions en arriere-plan (la fenetre ne se fige plus).
.DESCRIPTION
    Pourquoi : WPF n'a qu'un seul fil (thread) pour dessiner la fenetre. Tant qu'une
    action tourne sur ce fil, la fenetre ne peut ni se redessiner ni reagir aux clics.
    Les actions tournent donc dans un second "runspace" PowerShell (un autre fil).

    Regles de securite entre les deux fils :
      - le fil d'arriere-plan ne touche JAMAIS aux controles de la fenetre principale ;
      - il ne fait qu'ecrire dans un objet partage synchronise ($Sync) : messages du
        journal (file d'attente), progression, resultat, erreur ;
      - la fenetre relit cet objet toutes les ~100 ms (DispatcherTimer, dans App.ps1).

    Le runspace est en STA + ReuseThread : toutes les actions tournent sur le MEME fil,
    compatible avec les boites de dialogue (selecteur de cameras, choix des colonnes,
    confirmations). Elles s'ouvrent comme des fenetres independantes.

    Ce fichier contient :
      1. la file d'attente des taches (pure, testee) ;
      2. l'objet partage et ses fonctions (pures, testees) ;
      3. le moteur (runspace) : aucune dependance a WPF, teste avec un script factice.
    Le "collage" avec la fenetre (minuterie, barre de progression) est dans App.ps1.
#>

# ============================================================
# 1. FILE D'ATTENTE DES TACHES
# ============================================================

$script:ToolkitTaskStatuses = @('Queued', 'Running', 'Done', 'Failed', 'Cancelled')

function New-ToolkitTaskQueue {
    <#
    .SYNOPSIS
        Cree une file d'attente FIFO : une seule tache tourne a la fois.
    #>
    @{
        Items  = [System.Collections.Generic.List[object]]::new()
        NextId = 1
    }
}

function Add-ToolkitTask {
    <#
    .SYNOPSIS
        Ajoute une tache en fin de file et la retourne.
    .PARAMETER Script
        Code de l'action. Il est transmis au fil d'arriere-plan sous forme de TEXTE :
        il ne doit utiliser que $TaskArgs, $script:Config, $script:T, $logCallback,
        $script:IsCancelled, $script:ReportProgress et les fonctions des scripts.
    .PARAMETER Arguments
        Donnees simples (texte, dates, nombres) lues par le script via $TaskArgs.
    .PARAMETER OnCompleted
        Execute sur le fil de la fenetre quand la tache reussit : param($Result, $Task).
    .PARAMETER Kind
        Categorie libre (ex. 'Dashboard') pour griser le bon bouton.
    #>
    param(
        [Parameter(Mandatory)] [hashtable]$Queue,
        [Parameter(Mandatory)] [string]$Name,
        [Parameter(Mandatory)] [scriptblock]$Script,
        [hashtable]$Arguments = @{},
        [scriptblock]$OnCompleted,
        [string]$Kind = 'Action',
        [switch]$StayOnTab
    )
    $task = [pscustomobject]@{
        Id          = $Queue.NextId
        Name        = $Name
        Kind        = $Kind
        Script      = $Script
        Arguments   = $Arguments
        OnCompleted = $OnCompleted
        StayOnTab   = [bool]$StayOnTab
        Status      = 'Queued'
        Progress    = 0
        Total       = 0
        OutputPath  = $null
        Error       = $null
        QueuedAt    = Get-Date
        StartedAt   = $null
        EndedAt     = $null
        # Suivi en direct (panneau "Taches en cours") : etape, derniere activite
        Step           = $null
        StepStartedAt  = $null
        LastActivityAt = $null
        LastMessage    = $null
        EngineWaitLogged = $false
    }
    $Queue.NextId++
    $Queue.Items.Add($task)
    return $task
}

function Get-RunningToolkitTask {
    param([Parameter(Mandatory)] [hashtable]$Queue)
    foreach ($t in $Queue.Items) { if ($t.Status -eq 'Running') { return $t } }
    return $null
}

function Get-NextToolkitTask {
    <#
    .SYNOPSIS
        Retourne la plus ancienne tache en attente, ou $null si une tache tourne deja
        (une seule a la fois) ou si la file est vide.
    #>
    param([Parameter(Mandatory)] [hashtable]$Queue)
    if (Get-RunningToolkitTask -Queue $Queue) { return $null }
    foreach ($t in $Queue.Items) { if ($t.Status -eq 'Queued') { return $t } }
    return $null
}

function Get-QueuedToolkitTaskCount {
    param([Parameter(Mandatory)] [hashtable]$Queue)
    @($Queue.Items | Where-Object { $_.Status -eq 'Queued' }).Count
}

function Set-ToolkitTaskStatus {
    <#
    .SYNOPSIS
        Change l'etat d'une tache. Seules les transitions logiques sont acceptees :
        Queued -> Running/Cancelled ; Running -> Done/Failed/Cancelled.
    #>
    param(
        [Parameter(Mandatory)] $Task,
        [Parameter(Mandatory)] [ValidateSet('Queued', 'Running', 'Done', 'Failed', 'Cancelled')] [string]$Status
    )
    $allowed = @{
        Queued  = @('Running', 'Cancelled')
        Running = @('Done', 'Failed', 'Cancelled')
    }
    $from = "$($Task.Status)"
    if (-not $allowed.ContainsKey($from) -or $Status -notin $allowed[$from]) {
        throw "Transition de tache invalide : $from -> $Status"
    }
    $Task.Status = $Status
    if ($Status -eq 'Running') {
        $Task.StartedAt = Get-Date
        if ($Task.PSObject.Properties['LastActivityAt']) { $Task.LastActivityAt = $Task.StartedAt }
    }
    else { $Task.EndedAt = Get-Date }
}

function Test-ToolkitTaskPending {
    <#
    .SYNOPSIS
        $true si une tache (eventuellement d'une categorie donnee) attend ou tourne.
    #>
    param([Parameter(Mandatory)] [hashtable]$Queue, [string]$Kind)
    foreach ($t in $Queue.Items) {
        if ($t.Status -in 'Queued', 'Running' -and (-not $Kind -or $t.Kind -eq $Kind)) { return $true }
    }
    return $false
}

function Remove-FinishedToolkitTask {
    <#
    .SYNOPSIS
        Ne garde que les $Keep dernieres taches terminees (historique borne).
    #>
    param([Parameter(Mandatory)] [hashtable]$Queue, [int]$Keep = 20)
    $finished = @($Queue.Items | Where-Object { $_.Status -in 'Done', 'Failed', 'Cancelled' })
    $excess = $finished.Count - $Keep
    for ($i = 0; $i -lt $excess; $i++) { [void]$Queue.Items.Remove($finished[$i]) }
}

function Get-ToolkitTaskState {
    <#
    .SYNOPSIS
        Vue simple des taches (pour un futur panneau "Taches en cours").
        Status : Queued / Running / Done / Failed / Cancelled.
    #>
    param([Parameter(Mandatory)] [hashtable]$Queue)
    @($Queue.Items | ForEach-Object {
        [pscustomobject]@{
            Id         = $_.Id
            Name       = $_.Name
            Kind       = $_.Kind
            Status     = $_.Status
            Progress   = $_.Progress
            Total      = $_.Total
            OutputPath = $_.OutputPath
            Error      = $_.Error
            QueuedAt   = $_.QueuedAt
            StartedAt  = $_.StartedAt
            EndedAt    = $_.EndedAt
            Step           = $_.Step
            StepStartedAt  = $_.StepStartedAt
            LastActivityAt = $_.LastActivityAt
            LastMessage    = $_.LastMessage
        }
    })
}

# ============================================================
# 2. OBJET PARTAGE ENTRE LES DEUX FILS
# ============================================================

function New-ToolkitTaskSync {
    <#
    .SYNOPSIS
        Cree l'objet partage (hashtable synchronisee : lecture/ecriture sures depuis
        deux fils). La file des messages est une ConcurrentQueue (sans verrou).
    #>
    $sync = [hashtable]::Synchronized(@{})
    $sync.Messages = [System.Collections.Concurrent.ConcurrentQueue[object]]::new()
    Reset-ToolkitTaskSync -Sync $sync
    return $sync
}

function Reset-ToolkitTaskSync {
    <#
    .SYNOPSIS
        Remet l'objet partage a zero avant une nouvelle tache (les messages non lus
        sont conserves : ils seront encore affiches).
    #>
    param([Parameter(Mandatory)] [hashtable]$Sync)
    $Sync.CancelRequested  = $false
    $Sync.ProgressCurrent  = 0
    $Sync.ProgressTotal    = 0
    $Sync.LastActionOutput = $null
    $Sync.PresetUsed       = $null
    $Sync.Result           = $null
    $Sync.Error            = $null
    $Sync.ErrorMessage     = $null
    $Sync.CancelMessage    = $null
    $Sync.Status           = 'Idle'
    $Sync.UiRequest        = $null
    $Sync.UiResponse       = $null
    $Sync.Step             = $null
    $Sync.StepStartedAt    = $null
    $Sync.LastMessage      = $null
    $Sync.LastActivityAt   = Get-Date
}

function Set-ToolkitTaskActivity {
    <#
    .SYNOPSIS
        Note une activite de la tache (fil d'arriere-plan ou de la fenetre) : sert a
        afficher en direct ce que fait le script et depuis quand il n'a rien dit.
    .PARAMETER Target
        Objet partage (hashtable) ou tache de la file (mode classique).
    .PARAMETER Step
        Nouvelle etape (texte) ; -ClearStep l'efface (on affiche alors le dernier message).
    #>
    param(
        [Parameter(Mandatory)] $Target,
        [AllowNull()] [AllowEmptyString()] [string]$Step,
        [AllowNull()] [AllowEmptyString()] [string]$Message,
        [switch]$ClearStep
    )
    $now = Get-Date
    if ($ClearStep) { $Target.Step = $null; $Target.StepStartedAt = $null }
    elseif ($Step) { $Target.Step = $Step; $Target.StepStartedAt = $now }
    if ($Message) { $Target.LastMessage = $Message }
    $Target.LastActivityAt = $now
}

function Format-ToolkitDuration {
    <#
    .SYNOPSIS
        Pure : duree lisible ("8 s", "1 min 05 s", "1 h 03 min").
    #>
    param([double]$Seconds)
    $t = [int][Math]::Max(0, [Math]::Round($Seconds))
    if ($t -lt 60)   { return "$t s" }
    if ($t -lt 3600) { return ('{0} min {1:00} s' -f [Math]::Floor($t / 60), ($t % 60)) }
    return ('{0} h {1:00} min' -f [Math]::Floor($t / 3600), [Math]::Floor(($t % 3600) / 60))
}

function Get-ToolkitTaskEtaSeconds {
    <#
    .SYNOPSIS
        Pure : temps restant estime d'apres le rythme observe, ou $null si on ne sait pas
        encore (moins de 2 elements traites ou moins de 5 s ecoulees).
    #>
    param([int]$Done, [int]$Total, [double]$ElapsedSeconds)
    if ($Total -le 0 -or $Done -lt 2 -or $Done -ge $Total -or $ElapsedSeconds -lt 5) { return $null }
    return [double]($ElapsedSeconds / $Done * ($Total - $Done))
}

function Get-ToolkitTaskLiveInfo {
    <#
    .SYNOPSIS
        Pure : ce que le panneau affiche pour une tache en cours.
    .OUTPUTS
        @{ Elapsed = 'x' ; Activity = texte (etape ou dernier message) ;
           StepSince = duree de l'etape ou $null ; Progress = '120 / 450' ou $null ;
           Eta = 'x' ou $null ; IdleSeconds ; Stale = $true si rien depuis StaleAfter s }
    #>
    param([Parameter(Mandatory)] $Task, [datetime]$Now = (Get-Date), [int]$StaleAfterSeconds = 20)
    $elapsed = if ($Task.StartedAt) { ($Now - $Task.StartedAt).TotalSeconds } else { 0 }
    $last = if ($Task.LastActivityAt) { $Task.LastActivityAt } elseif ($Task.StartedAt) { $Task.StartedAt } else { $Now }
    $idle = [Math]::Max(0, ($Now - $last).TotalSeconds)
    $info = @{
        Elapsed     = Format-ToolkitDuration $elapsed
        Activity    = if ($Task.Step) { "$($Task.Step)" } elseif ($Task.LastMessage) { "$($Task.LastMessage)".Trim() } else { $null }
        StepSince   = if ($Task.Step -and $Task.StepStartedAt) { Format-ToolkitDuration ($Now - $Task.StepStartedAt).TotalSeconds } else { $null }
        Progress    = $null
        Eta         = $null
        IdleSeconds = $idle
        Idle        = Format-ToolkitDuration $idle
        Stale       = ($idle -ge $StaleAfterSeconds)
    }
    if ($Task.Total -gt 0) {
        $info.Progress = "$($Task.Progress) / $($Task.Total)"
        $eta = Get-ToolkitTaskEtaSeconds -Done $Task.Progress -Total $Task.Total -ElapsedSeconds $elapsed
        if ($null -ne $eta) { $info.Eta = Format-ToolkitDuration $eta }
    }
    return $info
}

function Add-ToolkitTaskMessage {
    param(
        [Parameter(Mandatory)] [hashtable]$Sync,
        [Parameter(Mandatory)] [AllowEmptyString()] [string]$Message,
        [string]$Level = 'INFO'
    )
    $Sync.Messages.Enqueue([pscustomobject]@{ Text = $Message; Level = $Level; Time = Get-Date })
}

function Get-ToolkitTaskMessage {
    <#
    .SYNOPSIS
        Retire et retourne les messages en attente (au plus $Max, pour ne pas bloquer
        la fenetre si une action en produit des milliers d'un coup).
    #>
    param([Parameter(Mandatory)] [hashtable]$Sync, [int]$Max = 500)
    $list = [System.Collections.Generic.List[object]]::new()
    $item = $null
    while ($list.Count -lt $Max -and $Sync.Messages.TryDequeue([ref]$item)) { $list.Add($item) }
    return , $list.ToArray()
}

function Select-ToolkitDisplayMessage {
    <#
    .SYNOPSIS
        Pure : retire d'un lot de messages les lignes de progression (niveau PROGRESS)
        aussitot remplacees par une autre ligne de progression. Seule la derniere d'une
        suite est affichee : la fenetre ne redessine pas des centaines de fois la meme ligne.
    #>
    param([AllowNull()] [AllowEmptyCollection()] [object[]]$Messages)
    $list = @($Messages | Where-Object { $_ })
    $out = [System.Collections.Generic.List[object]]::new()
    for ($i = 0; $i -lt $list.Count; $i++) {
        $isProgress = $list[$i].Level -eq 'PROGRESS'
        $nextIsProgress = ($i + 1 -lt $list.Count) -and $list[$i + 1].Level -eq 'PROGRESS'
        if ($isProgress -and $nextIsProgress) { continue }
        $out.Add($list[$i])
    }
    return , $out.ToArray()
}

function Write-ToolkitItemProgress {
    <#
    .SYNOPSIS
        Element en cours d'une action ("[37/250] Cam Entree") : une seule ligne du journal
        qui se met a jour (canal $script:ReportItem), au lieu d'une ligne par element.
        Sans ce canal (tests, ancien appelant), le texte part dans le journal normal.
    #>
    param([Parameter(Mandatory)] [AllowEmptyString()] [string]$Text, [scriptblock]$Log)
    if ($script:ReportItem) {
        try { & $script:ReportItem $Text; return } catch { Write-Verbose "$_" }
    }
    if ($Log) { & $Log $Text }
}

# Fenetres de choix autorisees a etre ouvertes par la fenetre principale pour le compte
# d'une action en arriere-plan (liste fermee : rien d'autre ne peut etre demande)
$script:ToolkitUiRequestCommands = @('Show-ExportColumnSelector', 'Show-CameraGroupSelector', 'Show-AlarmBuilderDialog', 'Show-CameraPicker')

function Invoke-ToolkitUiRequest {
    <#
    .SYNOPSIS
        Ouvre une fenetre de choix et renvoie son resultat ($null si fermee ou annulee).
    .DESCRIPTION
        Pourquoi : une fenetre ouverte depuis le fil d'arriere-plan, rattachee a la fenetre
        principale (autre fil), pouvait bloquer ce fil a sa fermeture : la tache restait
        "en cours" sans fin et ne pouvait plus etre annulee. En arriere-plan, la demande
        est donc deposee dans l'objet partage ; la fenetre principale ouvre la fenetre sur
        SON fil et renvoie la reponse. Ici on attend, en surveillant l'annulation.
        En mode classique (ou dans les tests), la fonction est appelee directement.
    .PARAMETER Arguments
        Donnees simples uniquement (textes, nombres, tables, objets de donnees) : jamais de
        bloc de script, qui ne peut pas changer de fil.
    #>
    param(
        [Parameter(Mandatory)] [ValidateScript({ $_ -in $script:ToolkitUiRequestCommands })] [string]$Command,
        [hashtable]$Arguments = @{},
        [int]$PollMilliseconds = 100
    )
    $sync = $script:TaskSync
    if (-not ($script:ToolkitInBackground -and $sync)) { return (& $Command @Arguments) }

    $id = [guid]::NewGuid().ToString('N')
    $sync.UiResponse = $null
    $sync.UiRequest  = @{ Id = $id; Command = $Command; Arguments = $Arguments }
    $stepText = if ($script:T -and $script:T['TK_WaitingDialog']) { $script:T['TK_WaitingDialog'] } else { 'En attente de votre choix' }
    Set-ToolkitTaskActivity -Target $sync -Step $stepText
    try {
        while ($true) {
            $resp = $sync.UiResponse
            if ($resp -and $resp.Id -eq $id) {
                $sync.UiResponse = $null
                if ($resp.Error) { throw "$($resp.Error)" }
                return $resp.Result
            }
            if ($sync.CancelRequested) {
                $sync.UiRequest = $null
                return $null
            }
            Start-Sleep -Milliseconds $PollMilliseconds
            $sync.LastActivityAt = Get-Date   # attente normale : pas d'alerte "aucune nouvelle"
        }
    }
    finally { Set-ToolkitTaskActivity -Target $sync -ClearStep }
}

function Get-ToolkitMessageLevel {
    <#
    .SYNOPSIS
        Deduit le niveau d'un message d'action d'apres son prefixe
        ("ERREUR", "AVERTISSEMENT", "[SIMULATION]"...). Utilise pour la couleur.
    #>
    param([AllowEmptyString()] [AllowNull()] [string]$Message)
    $trimmed = "$Message".TrimStart()
    if ($trimmed -match '^(ERREUR|ERROR)')           { return 'ERROR' }
    if ($trimmed -match '^(AVERTISSEMENT|WARN)')     { return 'WARN' }
    if ($trimmed -match '^\[SIMULATION\]')           { return 'WARN' }
    return 'INFO'
}

function ConvertTo-ToolkitTaskConfig {
    <#
    .SYNOPSIS
        Copie la configuration pour l'autre fil, SANS les blocs de code : un bloc de
        code appartient au runspace qui l'a cree et ne doit pas etre execute ailleurs.
    #>
    param([Parameter(Mandatory)] [System.Collections.IDictionary]$Config)
    $copy = @{}
    foreach ($k in $Config.Keys) {
        if ($Config[$k] -isnot [scriptblock]) { $copy[$k] = $Config[$k] }
    }
    return $copy
}

# ============================================================
# 3. MOTEUR (RUNSPACE D'ARRIERE-PLAN)
# ============================================================

# Execute dans le runspace pour CHAQUE tache. Definit l'environnement attendu par
# les actions ($logCallback, $script:IsCancelled...) en ne touchant que $TaskSync.
$script:ToolkitTaskRunner = @'
param([string]$TaskScript, $TaskArgs, $TaskConfig, $TaskSettings, [bool]$DebugEnabled)

$script:LogDebugEnabled = $DebugEnabled
# Le runspace est reutilise d'une tache a l'autre : on vide la liste des erreurs pour
# que le detail journalise ("Derniere erreur PowerShell") appartienne a CETTE tache.
$global:Error.Clear()
$script:LastLoggedError = $null
if ($null -ne $TaskSettings) { $script:Settings = $TaskSettings }
$script:Config = $TaskConfig
# L'export Hardware memorise son prereglage : la sauvegarde se fera cote fenetre
$script:Config.onPresetUsed = { param([string]$PresetId) $script:TaskSync.PresetUsed = $PresetId }
$script:IsCancelled    = { [bool]$script:TaskSync.CancelRequested }
$script:ReportProgress = {
    param([int]$Current, [int]$Total)
    $script:TaskSync.ProgressCurrent = $Current
    $script:TaskSync.ProgressTotal   = $Total
    $script:TaskSync.LastActivityAt  = Get-Date
}
# Etape en cours (affichee en direct dans le panneau) ; $null = effacer
$script:ReportStep = {
    param([string]$Text)
    if ($Text) { Set-ToolkitTaskActivity -Target $script:TaskSync -Step $Text }
    else { Set-ToolkitTaskActivity -Target $script:TaskSync -ClearStep }
}
# Element en cours : une ligne du journal qui se met a jour (niveau PROGRESS) ; le
# detail ligne par ligne reste dans le fichier en DEBUG (mode "Journal detaille")
$script:ReportItem = {
    param([string]$Text)
    if (Get-Command Write-ActivityLog -ErrorAction SilentlyContinue) { Write-ActivityLog -Message $Text -Level 'DEBUG' }
    Add-ToolkitTaskMessage -Sync $script:TaskSync -Message $Text -Level 'PROGRESS'
    Set-ToolkitTaskActivity -Target $script:TaskSync -Message $Text
}
$logCallback = {
    param([string]$Message)
    $level = Get-ToolkitMessageLevel $Message
    # Le fichier est ecrit ici (ordre exact des lignes) ; la fenetre se contente d'afficher
    if (Get-Command Write-ActivityLog -ErrorAction SilentlyContinue) {
        Write-ActivityLog -Message $Message -Level $level
        if ($level -eq 'ERROR' -and $global:Error.Count -gt 0 -and
            -not [object]::ReferenceEquals($global:Error[0], $script:LastLoggedError)) {
            Write-ToolkitErrorLog $global:Error[0] -Context 'Derniere erreur PowerShell enregistree'
        }
    }
    Add-ToolkitTaskMessage -Sync $script:TaskSync -Message $Message -Level $level
    Set-ToolkitTaskActivity -Target $script:TaskSync -Message $Message
}

$script:TaskSync.Status = 'Running'
try {
    $out = & ([scriptblock]::Create($TaskScript))
    $script:TaskSync.Result = $out
    $script:TaskSync.Status = if ($script:TaskSync.CancelRequested) { 'Cancelled' } else { 'Done' }
}
catch [System.OperationCanceledException] {
    $script:TaskSync.CancelMessage = $_.Exception.Message
    $script:TaskSync.Status = 'Cancelled'
}
catch {
    if (Get-Command Write-ToolkitErrorLog -ErrorAction SilentlyContinue) {
        Write-ToolkitErrorLog $_ -Context 'Tache en arriere-plan'
    }
    $script:TaskSync.ErrorMessage = "$($_.Exception.Message)"
    $script:TaskSync.Error = if (Get-Command Format-ErrorDetail -ErrorAction SilentlyContinue) { Format-ErrorDetail $_ } else { "$_" }
    $script:TaskSync.Status = 'Failed'
}
'@

function Start-ToolkitTaskEngine {
    <#
    .SYNOPSIS
        Cree le runspace d'arriere-plan et lance (sans attendre) son initialisation.
    .PARAMETER InitScript
        Script d'initialisation (chargement des scripts, modules, sonde de connexion).
        Il tourne dans le runspace ; une exception = moteur inutilisable.
    .PARAMETER InitParameters
        Parametres nommes passes au script d'initialisation.
    .PARAMETER Variables
        Variables creees dans le runspace avant tout (ex. ToolkitLogDirectory).
        La variable TaskSync (objet partage) est toujours ajoutee.
    .OUTPUTS
        Objet moteur : a passer a Receive-ToolkitTaskEngine / Start-ToolkitEngineTask.
    #>
    param(
        [Parameter(Mandatory)] [string]$InitScript,
        [hashtable]$InitParameters = @{},
        [hashtable]$Variables = @{}
    )
    $sync = New-ToolkitTaskSync
    $iss  = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault()
    $all  = @{} + $Variables
    $all['TaskSync'] = $sync
    foreach ($name in $all.Keys) {
        $iss.Variables.Add([System.Management.Automation.Runspaces.SessionStateVariableEntry]::new($name, $all[$name], ''))
    }

    if ([System.Environment]::OSVersion.Platform -eq 'Win32NT') {
        # Meme politique que l'application (Bootstrap : Bypass pour le processus) :
        # sans elle, le chargement des scripts pourrait etre refuse dans ce runspace.
        try { $iss.ExecutionPolicy = [Microsoft.PowerShell.ExecutionPolicy]::Bypass } catch { Write-Verbose "$_" }
    }

    $rs = [runspacefactory]::CreateRunspace($iss)
    # STA : obligatoire pour les fenetres et boites de dialogue (Windows uniquement)
    if ([System.Environment]::OSVersion.Platform -eq 'Win32NT') { $rs.ApartmentState = 'STA' }
    # ReuseThread : toutes les taches sur le meme fil (les fenetres WPF y sont liees)
    $rs.ThreadOptions = 'ReuseThread'
    $rs.Open()

    $engine = @{
        Runspace = $rs
        Sync     = $sync
        Phase    = 'Init'      # Init -> Ready <-> Running ; Failed / Stopped
        Ps       = $null
        Handle   = $null
        Task     = $null
        InitError = $null
        Clock       = $null    # chronometre de la tache en cours (delai maximal)
        CancelClock = $null    # chronometre depuis la demande d'annulation (arret force)
        TimedOut    = $false   # la tache a depasse le delai maximal
        TimeoutMessage = $null
        StopOutcome = $null    # resultat de Stop-ToolkitTaskEngine : Idle / Stopped / Abandoned
    }
    $ps = [powershell]::Create()
    $ps.Runspace = $rs
    [void]$ps.AddScript($InitScript)
    foreach ($k in $InitParameters.Keys) { [void]$ps.AddParameter($k, $InitParameters[$k]) }
    $engine.Ps     = $ps
    $engine.Handle = $ps.BeginInvoke()
    return $engine
}

function Start-ToolkitEngineTask {
    <#
    .SYNOPSIS
        Lance une tache dans le runspace (sans attendre). Le moteur doit etre 'Ready'.
    #>
    param(
        [Parameter(Mandatory)] [hashtable]$Engine,
        [Parameter(Mandatory)] $Task,
        [System.Collections.IDictionary]$Config = @{},
        [System.Collections.IDictionary]$Settings,
        [bool]$DebugEnabled = $false
    )
    if ($Engine.Phase -ne 'Ready') { throw "Moteur non disponible (etat : $($Engine.Phase))" }
    Reset-ToolkitTaskSync -Sync $Engine.Sync

    $ps = [powershell]::Create()
    $ps.Runspace = $Engine.Runspace
    [void]$ps.AddScript($script:ToolkitTaskRunner)
    [void]$ps.AddParameter('TaskScript', $Task.Script.ToString())
    [void]$ps.AddParameter('TaskArgs', $Task.Arguments)
    [void]$ps.AddParameter('TaskConfig', (ConvertTo-ToolkitTaskConfig -Config $Config))
    [void]$ps.AddParameter('TaskSettings', $Settings)
    [void]$ps.AddParameter('DebugEnabled', $DebugEnabled)
    $Engine.Ps     = $ps
    $Engine.Task   = $Task
    $Engine.Phase  = 'Running'
    $Engine.Clock       = [System.Diagnostics.Stopwatch]::StartNew()
    $Engine.CancelClock = $null
    $Engine.TimedOut    = $false
    $Engine.TimeoutMessage = $null
    $Engine.Handle = $ps.BeginInvoke()
}

function Receive-ToolkitTaskEngine {
    <#
    .SYNOPSIS
        A appeler regulierement. Si l'initialisation ou la tache en cours vient de se
        terminer, retourne un compte rendu ; sinon $null.
    .OUTPUTS
        @{ Phase = 'Init'|'Task'; Status = 'Ready'|'Failed'|'Done'|'Cancelled'; Task;
           Result; ErrorMessage; Error; CancelMessage; OutputPath; PresetUsed;
           Verbose = [string[]]; Warnings = [string[]] }
    #>
    param([Parameter(Mandatory)] [hashtable]$Engine)
    if (-not $Engine.Ps -or -not $Engine.Handle -or -not $Engine.Handle.IsCompleted) { return $null }

    $ps = $Engine.Ps
    $invokeError = $null
    $output = $null
    try { $output = $ps.EndInvoke($Engine.Handle) }
    catch { $invokeError = $_ }

    $verbose  = @($ps.Streams.Verbose | ForEach-Object { "$($_.Message)" })
    $warnings = @($ps.Streams.Warning | ForEach-Object { "$($_.Message)" })
    $ps.Dispose()
    $Engine.Ps = $null
    $Engine.Handle = $null
    $sync = $Engine.Sync

    if ($Engine.Phase -eq 'Init') {
        $report = @{ Phase = 'Init'; Status = 'Ready'; ErrorMessage = $null; Error = $null; Result = $output
                     Verbose = $verbose; Warnings = $warnings }
        # Seule une erreur BLOQUANTE compte (le script d'init tourne en mode Stop) :
        # un simple avertissement d'un module ne doit pas desactiver le moteur.
        $failure = $invokeError
        if ($failure) {
            $ex = if ($failure.Exception.InnerException) { $failure.Exception.InnerException } else { $failure.Exception }
            # "Stop" emballe l'erreur d'origine : on remonte au message utile
            if ($ex -is [System.Management.Automation.ActionPreferenceStopException] -and $ex.ErrorRecord) {
                $ex = $ex.ErrorRecord.Exception
            }
            $report.Status       = 'Failed'
            $report.ErrorMessage = "$($ex.Message)"
            $report.Error        = if (Get-Command Format-ErrorDetail -ErrorAction SilentlyContinue) { Format-ErrorDetail $failure } else { "$failure" }
            $Engine.Phase        = 'Failed'
            $Engine.InitError    = $report.ErrorMessage
        }
        else { $Engine.Phase = 'Ready' }
        return $report
    }

    # Fin d'une tache
    $task = $Engine.Task
    $Engine.Task  = $null
    $Engine.Phase = 'Ready'
    $status = "$($sync.Status)"
    $report = @{
        Phase         = 'Task'
        Task          = $task
        Status        = $status
        Result        = $sync.Result
        ErrorMessage  = $sync.ErrorMessage
        Error         = $sync.Error
        CancelMessage = $sync.CancelMessage
        OutputPath    = $sync.LastActionOutput
        PresetUsed    = $sync.PresetUsed
        Verbose       = $verbose
        Warnings      = $warnings
        TimedOut      = [bool]$Engine.TimedOut
        HardStopped   = $false
    }
    if ($invokeError -or $status -notin 'Done', 'Cancelled', 'Failed') {
        # Le script lui-meme a ete interrompu (arret force, runspace casse...)
        $report.Status = if ($sync.CancelRequested) { 'Cancelled' } else { 'Failed' }
        if ($report.Status -eq 'Failed' -and -not $report.ErrorMessage) {
            $report.ErrorMessage = if ($invokeError) { "$($invokeError.Exception.Message)" } else { "Tache interrompue (etat : $status)" }
        }
    }
    if ($Engine.TimedOut) {
        # Arretee par le delai maximal : c'est un echec, pas une annulation de l'utilisateur
        $report.Status       = 'Failed'
        $report.ErrorMessage = $Engine.TimeoutMessage
    }
    $Engine.Clock = $null; $Engine.CancelClock = $null; $Engine.TimedOut = $false
    return $report
}

# ============================================================
# 4. DELAI MAXIMAL ET ARRET FORCE
# ============================================================
# Pourquoi : sur un grand site, une action peut rester bloquee sur un serveur qui ne
# repond plus (appel reseau sans fin). Elle bloquerait alors toute la file d'attente.
#   1. delai maximal depasse -> annulation "polie" (l'action s'arrete entre deux cameras) ;
#   2. si l'action n'a pas obei apres $ToolkitTaskCancelGraceSeconds -> arret force :
#      PowerShell.Stop(), et si le fil reste bloque (appel .NET qui ne rend pas la main),
#      le runspace est abandonne et un nouveau est cree. La file continue.
# Le meme arret force s'applique quand l'utilisateur clique "Annuler" et que l'action
# n'en tient pas compte.

$script:ToolkitTaskCancelGraceSeconds   = 15     # delai laisse a l'action pour s'arreter seule
$script:ToolkitTaskStopWaitMilliseconds = 2000   # attente de PowerShell.Stop() avant d'abandonner le fil
$script:ToolkitRetiredEngines = [System.Collections.Generic.List[object]]::new()

function Get-ToolkitTaskWatchdogAction {
    <#
    .SYNOPSIS
        Decide (sans rien modifier) ce que la surveillance doit faire pour la tache en cours.
    .PARAMETER ElapsedSeconds
        Duree d'execution de la tache.
    .PARAMETER TimeoutMinutes
        Delai maximal (parametre taskTimeoutMinutes) ; 0 = illimite.
    .PARAMETER CancelElapsedSeconds
        Secondes ecoulees depuis la demande d'annulation ; $null = pas d'annulation demandee.
    .OUTPUTS
        'None' (rien a faire), 'Timeout' (demander l'annulation), 'HardStop' (arreter de force).
    #>
    param(
        [double]$ElapsedSeconds,
        [double]$TimeoutMinutes,
        [AllowNull()] [Nullable[double]]$CancelElapsedSeconds,
        [int]$GraceSeconds = $script:ToolkitTaskCancelGraceSeconds
    )
    if ($null -ne $CancelElapsedSeconds) {
        if ($CancelElapsedSeconds -ge $GraceSeconds) { return 'HardStop' }
        return 'None'   # annulation deja demandee : on laisse le temps de grace s'ecouler
    }
    if ($TimeoutMinutes -gt 0 -and $ElapsedSeconds -ge ($TimeoutMinutes * 60)) { return 'Timeout' }
    return 'None'
}

function Request-ToolkitEngineCancel {
    <#
    .SYNOPSIS
        Demande l'annulation de la tache en cours et demarre le compte a rebours avant
        l'arret force.
    #>
    param([Parameter(Mandatory)] [hashtable]$Engine)
    if ($Engine.Phase -ne 'Running') { return }
    $Engine.Sync.CancelRequested = $true
    if (-not $Engine.CancelClock) { $Engine.CancelClock = [System.Diagnostics.Stopwatch]::StartNew() }
}

function Stop-ToolkitEngineTask {
    <#
    .SYNOPSIS
        Arret FORCE de la tache en cours. Retourne un compte rendu de fin de tache
        (meme forme que Receive-ToolkitTaskEngine, avec HardStopped = $true).
    .DESCRIPTION
        Si PowerShell.Stop() aboutit dans le delai, le runspace est reutilise (Phase Ready).
        Sinon le fil est bloque dans un appel qui ne rend pas la main : le runspace est
        mis de cote (nettoye plus tard par Remove-RetiredToolkitEngine) et le moteur passe
        en Phase 'Stopped' : l'application doit en demarrer un nouveau.
    #>
    param(
        [Parameter(Mandatory)] [hashtable]$Engine,
        [int]$WaitMilliseconds = $script:ToolkitTaskStopWaitMilliseconds
    )
    $ps = $Engine.Ps; $handle = $Engine.Handle; $sync = $Engine.Sync
    $sync.CancelRequested = $true
    $stopped = $false
    if ($ps -and $handle) {
        try {
            [void]$ps.BeginStop($null, $null)
            $stopped = $handle.IsCompleted -or $handle.AsyncWaitHandle.WaitOne($WaitMilliseconds)
        }
        catch { Write-Verbose "Arret force : $_" }
    }
    else { $stopped = $true }

    $report = @{
        Phase         = 'Task'
        Task          = $Engine.Task
        Status        = if ($Engine.TimedOut) { 'Failed' } else { 'Cancelled' }
        Result        = $null
        ErrorMessage  = if ($Engine.TimedOut) { $Engine.TimeoutMessage } else { $null }
        Error         = $null
        CancelMessage = $null
        OutputPath    = $sync.LastActionOutput
        PresetUsed    = $sync.PresetUsed
        Verbose       = @()
        Warnings      = @()
        TimedOut      = [bool]$Engine.TimedOut
        HardStopped   = $true
        Recycled      = -not $stopped
    }

    if ($stopped) {
        try { if ($ps -and $handle) { [void]$ps.EndInvoke($handle) } }
        catch { Write-Verbose "Fin de la tache arretee : $_" }   # PipelineStoppedException attendue
        if ($ps) { $ps.Dispose() }
        $Engine.Phase = 'Ready'
    }
    else {
        # Fil bloque : on ne ferme PAS le runspace maintenant (Close sur un runspace
        # occupe peut bloquer). Il sera libere quand l'appel bloque rendra la main.
        $script:ToolkitRetiredEngines.Add(@{ Ps = $ps; Handle = $handle; Runspace = $Engine.Runspace })
        $Engine.Phase = 'Stopped'
    }
    $Engine.Ps = $null; $Engine.Handle = $null; $Engine.Task = $null
    $Engine.Clock = $null; $Engine.CancelClock = $null; $Engine.TimedOut = $false
    return $report
}

function Invoke-ToolkitTaskWatchdog {
    <#
    .SYNOPSIS
        A appeler regulierement (minuterie). Applique le delai maximal et l'arret force.
    .PARAMETER TimeoutMessage
        Message d'erreur de la tache si le delai est depasse (deja traduit).
    .OUTPUTS
        $null si rien n'a ete fait ; sinon @{ Action = 'Timeout'|'HardStop'; Report }
        (Report = compte rendu de fin de tache pour 'HardStop').
    #>
    param(
        [Parameter(Mandatory)] [hashtable]$Engine,
        [double]$TimeoutMinutes = 0,
        [string]$TimeoutMessage = '',
        [int]$GraceSeconds = $script:ToolkitTaskCancelGraceSeconds,
        [int]$StopWaitMilliseconds = $script:ToolkitTaskStopWaitMilliseconds
    )
    if ($Engine.Phase -ne 'Running' -or -not $Engine.Clock) { return $null }
    # La tache vient peut-etre de finir : Receive-ToolkitTaskEngine s'en chargera
    if ($Engine.Handle -and $Engine.Handle.IsCompleted) { return $null }
    # Annulation demandee directement dans l'objet partage : on demarre le compte a rebours
    if ($Engine.Sync.CancelRequested -and -not $Engine.CancelClock) {
        $Engine.CancelClock = [System.Diagnostics.Stopwatch]::StartNew()
    }
    $cancelElapsed = if ($Engine.CancelClock) { $Engine.CancelClock.Elapsed.TotalSeconds } else { $null }
    $action = Get-ToolkitTaskWatchdogAction -ElapsedSeconds $Engine.Clock.Elapsed.TotalSeconds `
        -TimeoutMinutes $TimeoutMinutes -CancelElapsedSeconds $cancelElapsed -GraceSeconds $GraceSeconds
    switch ($action) {
        'Timeout' {
            $Engine.TimedOut = $true
            $Engine.TimeoutMessage = if ($TimeoutMessage) { $TimeoutMessage } else { "Delai maximal depasse ($TimeoutMinutes min) : tache arretee" }
            Request-ToolkitEngineCancel -Engine $Engine
            return @{ Action = 'Timeout'; Report = $null }
        }
        'HardStop' {
            return @{ Action = 'HardStop'; Report = (Stop-ToolkitEngineTask -Engine $Engine -WaitMilliseconds $StopWaitMilliseconds) }
        }
    }
    return $null
}

function Remove-RetiredToolkitEngine {
    <#
    .SYNOPSIS
        Libere les runspaces abandonnes apres un arret force, des que leur appel
        bloque a fini par rendre la main. Retourne le nombre de runspaces encore en attente.
    #>
    foreach ($r in @($script:ToolkitRetiredEngines)) {
        if ($r.Handle -and -not $r.Handle.IsCompleted) { continue }
        try {
            if ($r.Ps) { $r.Ps.Dispose() }
            $r.Runspace.Close()
            $r.Runspace.Dispose()
        }
        catch { Write-Verbose "Liberation d'un runspace abandonne : $_" }
        [void]$script:ToolkitRetiredEngines.Remove($r)
    }
    return $script:ToolkitRetiredEngines.Count
}

function Stop-ToolkitTaskEngine {
    <#
    .SYNOPSIS
        Arrete le moteur (fermeture de la fenetre, retour au mode classique).
    .PARAMETER WaitSeconds
        0 (defaut) : ne bloque pas ; une tache en cours est annulee et le fil disparait
        avec le processus.
        > 0 : attend que la tache s'arrete (d'abord annulation "polie", puis
        PowerShell.Stop()), au plus WaitSeconds. A la fermeture, cela garantit que la
        deconnexion du serveur n'arrive pas pendant qu'une action l'utilise encore.
    .NOTES
        Resultat dans $Engine.StopOutcome : 'Idle' (rien ne tournait), 'Stopped' (la tache
        s'est arretee dans le delai) ou 'Abandoned' (fil toujours bloque).
    #>
    param(
        [Parameter(Mandatory)] [hashtable]$Engine,
        [int]$WaitSeconds = 0
    )
    $Engine.Sync.CancelRequested = $true
    $busy = [bool]($Engine.Ps -and $Engine.Handle -and -not $Engine.Handle.IsCompleted)
    $outcome = 'Idle'
    try {
        if ($busy) {
            $done = $false
            $totalMs = [Math]::Max(0, $WaitSeconds) * 1000
            # 1. Annulation "polie" : l'action finit la camera en cours et s'arrete
            if ($totalMs -gt 0) { $done = $Engine.Handle.AsyncWaitHandle.WaitOne([int]($totalMs * 0.4)) }
            # 2. Arret force (sans attendre si WaitSeconds = 0)
            if (-not $done) {
                [void]$Engine.Ps.BeginStop($null, $null)
                if ($totalMs -gt 0) { $done = $Engine.Handle.AsyncWaitHandle.WaitOne([int]($totalMs * 0.6)) }
            }
            if ($done) {
                try { [void]$Engine.Ps.EndInvoke($Engine.Handle) } catch { Write-Verbose "Fin de la tache arretee : $_" }
                $Engine.Ps.Dispose()
                $Engine.Runspace.Close()
                $Engine.Runspace.Dispose()
                $outcome = 'Stopped'
            }
            else {
                # PAS de Close/Dispose ici : fermer un runspace occupe peut bloquer la
                # sortie du processus (constate en test). Le fil disparait avec le processus.
                $outcome = 'Abandoned'
            }
        }
        else {
            if ($Engine.Ps) { $Engine.Ps.Dispose() }
            $Engine.Runspace.Close()
            $Engine.Runspace.Dispose()
        }
    }
    catch { Write-Verbose "Arret du moteur : $_" }
    $Engine.StopOutcome = $outcome
    $Engine.Phase = 'Stopped'
}

function Get-ToolkitTaskInitScript {
    <#
    .SYNOPSIS
        Script d'initialisation du runspace de l'application : charge Version.ps1, la
        langue, les scripts Core/Actions, les modules, puis sonde la connexion Milestone.
    .DESCRIPTION
        La sonde (Get-VmsManagementServer) verifie que la connexion ouverte dans la
        fenetre est utilisable depuis ce second fil. Si elle echoue, l'application
        repasse en mode classique (actions sur le fil de la fenetre).
    #>
    @'
param([string]$SrcPath, [string]$LangName, [string[]]$CoreFiles, [string[]]$ActionFiles,
      [string[]]$ModulePaths, [string]$DependenciesPath, [bool]$Probe)

$ErrorActionPreference = 'Stop'
# Les modules installes dans Dependencies/ doivent etre trouvables par nom
# (dependances declarees dans les manifestes, Import-Module ImportExcel...)
if ($DependenciesPath -and (Test-Path -LiteralPath $DependenciesPath) -and
    ($env:PSModulePath -split [System.IO.Path]::PathSeparator) -notcontains $DependenciesPath) {
    $env:PSModulePath = $DependenciesPath + [System.IO.Path]::PathSeparator + $env:PSModulePath
}

. (Join-Path $SrcPath 'Version.ps1')
. (Join-Path $SrcPath "Lang/$LangName.ps1")
foreach ($f in $CoreFiles)   { . (Join-Path $SrcPath "Core/$f.ps1") }
foreach ($f in $ActionFiles) { . (Join-Path $SrcPath "Actions/$f.ps1") }

foreach ($m in $ModulePaths) {
    if ($m) { Import-Module $m -ErrorAction Stop -WarningAction SilentlyContinue | Out-Null }
}
# Les fenetres de choix ne s'ouvrent JAMAIS dans ce fil : elles sont demandees a la
# fenetre principale (Invoke-ToolkitUiRequest)
$script:ToolkitInBackground = $true
# Assemblys des boites de dialogue (Windows uniquement ; deja chargees dans le processus)
if ([System.Environment]::OSVersion.Platform -eq 'Win32NT') {
    try { Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms }
    catch { Write-Verbose "$_" }
}

if ($Probe) {
    # Leve une exception si la connexion n'est pas visible depuis ce fil
    $ms = Get-VmsManagementServer -ErrorAction Stop
    if (-not $ms) { throw 'Get-VmsManagementServer : aucun serveur retourne' }
}
'@
}

function Get-ToolkitModuleImportPath {
    <#
    .SYNOPSIS
        Chemins des modules a importer dans le runspace, dans le bon ordre (dependances
        d'abord). On reprend EXACTEMENT les modules charges par la fenetre (qui
        peuvent venir de Dependencies/, absent du PSModulePath).
    #>
    param([Parameter(Mandatory)] [string[]]$Name)
    $paths = [System.Collections.Generic.List[string]]::new()
    $add = {
        param($Module)
        $manifest = Join-Path $Module.ModuleBase "$($Module.Name).psd1"
        $p = if (Test-Path -LiteralPath $manifest) { $manifest } else { $Module.Path }
        if ($p -and -not $paths.Contains($p)) { $paths.Add($p) }
    }
    foreach ($n in $Name) {
        $m = Get-Module -Name $n | Select-Object -First 1
        if (-not $m) { if (-not $paths.Contains($n)) { $paths.Add($n) }; continue }
        foreach ($dep in @($m.RequiredModules)) {
            $loaded = Get-Module -Name $dep.Name | Select-Object -First 1
            if ($loaded) { & $add $loaded }
        }
        & $add $m
    }
    return , $paths.ToArray()
}
