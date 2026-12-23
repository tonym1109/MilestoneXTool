# Tests v5.8.1 : alarme de test toujours supprimee et verifiee, noms d'alarme en double
# signales, statistiques du module coupees, nom de camera lisible, avertissement sur les
# mots de passe exportes.

BeforeDiscovery {
    $script:IsWin = [System.Environment]::OSVersion.Platform -eq 'Win32NT'
}

BeforeAll {
    $script:SrcPath = (Resolve-Path (Join-Path $PSScriptRoot '..\src')).Path
    . (Join-Path $script:SrcPath 'Lang\fr.ps1')
    . (Join-Path $script:SrcPath 'Core\Write-ActivityLog.ps1')
    . (Join-Path $script:SrcPath 'Core\RequiredModules.ps1')
    . (Join-Path $script:SrcPath 'Core\Initialize-Modules.ps1')
    . (Join-Path $script:SrcPath 'Actions\New-BulkAlarm.ps1')

    # Faux serveur : une simple liste d'alarmes. Comme le vrai module, la suppression
    # demande confirmation (ConfirmImpact High) si on n'ecrit pas -Confirm:$false.
    function Get-VmsManagementServer {
        $folder = [pscustomobject]@{} | Add-Member ScriptMethod ClearChildrenCache { $script:CacheCleared++ } -PassThru
        [pscustomobject]@{ AlarmDefinitionFolder = $folder }
    }
    function Get-VmsAlarmDefinition { [CmdletBinding()] param() if ($script:ReadFails) { throw 'lecture refusee' }; $script:Alarms.ToArray() }
    function New-VmsAlarmDefinition {
        [CmdletBinding()] param($Name, $EventTypeGroup, $EventType, $Source, $Priority, $Category, $Instructions, $RelatedCameras)
        $script:Alarms.Add([pscustomobject]@{ Name = $Name })
    }
    function Remove-VmsAlarmDefinition {
        [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')] param($AlarmDefinition)
        if (-not $PSBoundParameters.ContainsKey('Confirm') -or $PSBoundParameters['Confirm']) { throw 'confirmation impossible en arriere-plan' }
        if ($script:RemoveFails) { throw 'suppression refusee' }
        [void]$script:Alarms.Remove($AlarmDefinition)
    }
    function Invoke-ToolkitUiRequest { param($Command) $script:Cfg }
    function Confirm-ServerChange { param($Config, $Message, $ConfirmLabel) $script:Message = $Message; return (-not $Config.simulationMode) }
    function Show-ToolkitMessage { param($Text, $Title, $Icon) $script:Shown.Add($Text) }
    function Invoke-Bulk {
        param([hashtable]$Config = @{ simulationMode = $false })
        New-BulkAlarm -Config $Config -Log { param($m) $script:Lines.Add("$m") }
    }
}

Describe 'Get-AlarmNameConflicts' {
    It 'signale un nom deja present, sans tenir compte de la casse' {
        @(Get-AlarmNameConflicts -Planned 'Perte Hall', 'Perte Quai' -Existing 'perte hall', 'Autre') | Should -Be @('Perte Hall')
    }
    It 'signale une seule fois un nom repete dans la liste' {
        @(Get-AlarmNameConflicts -Planned 'A', 'A', 'a', 'B' -Existing @()) | Should -Be @('A')
    }
    It 'ne signale rien sans doublon' {
        @(Get-AlarmNameConflicts -Planned 'A', 'B' -Existing 'C').Count | Should -Be 0
        @(Get-AlarmNameConflicts -Planned @() -Existing @()).Count | Should -Be 0
    }
}

Describe 'New-BulkAlarm' {
    BeforeEach {
        $script:Alarms = [System.Collections.Generic.List[object]]::new()
        $script:Lines = [System.Collections.Generic.List[string]]::new()
        $script:Shown = [System.Collections.Generic.List[string]]::new()
        $script:Message = ''; $script:RemoveFails = $false; $script:ReadFails = $false; $script:CacheCleared = 0
        $script:Cfg = @{
            GroupId = 'g'; EventId = 'e'; Priority = $null; Category = $null; Instructions = ''
            Scope = 'Selection'; PerCamera = $true; Name = 'Perte {camera}'
            Cameras = @([pscustomobject]@{ Name = 'Hall'; Path = 'Camera[1]' }, [pscustomobject]@{ Name = 'Quai'; Path = 'Camera[2]' })
        }
        Mock Write-ActivityLog { }
    }
    It 'supprime l alarme de test sans demander de confirmation, puis relit le serveur' {
        Invoke-Bulk
        @($script:Alarms.Name) | Should -Be @('Perte Hall', 'Perte Quai')
        $script:CacheCleared | Should -Be 1
        $script:Shown.Count | Should -Be 0
    }
    It 'previent, avec le nom, si l alarme de test reste sur le serveur' {
        $script:RemoveFails = $true
        Invoke-Bulk
        $left = @($script:Alarms.Name | Where-Object { $_ -like '__mt_preflight_*' })
        $left.Count | Should -Be 1
        $script:Shown.Count | Should -Be 1
        $script:Shown[0] | Should -Match $left[0]
        ($script:Lines -join "`n") | Should -Match "AVERTISSEMENT.*$($left[0])"
    }
    It 'previent dans la confirmation si un nom existe deja' {
        $script:Alarms.Add([pscustomobject]@{ Name = 'Perte Hall' })
        Invoke-Bulk
        $script:Message | Should -Match 'ATTENTION : 1 nom'
        $script:Message | Should -Match '  - Perte Hall'
        $script:Message | Should -Not -Match '  - Perte Quai'
    }
    It 'sans doublon, la confirmation reste celle d avant' {
        Invoke-Bulk
        $script:Message | Should -Be ($script:T.SF_AlarmConfirm -f 2)
    }
    It 'le dit si les alarmes existantes sont illisibles' {
        $script:ReadFails = $true
        Invoke-Bulk
        $script:Message | Should -Match 'Impossible de v'
    }
    It 'en mode simulation, n ecrit rien mais signale les doublons' {
        $script:Alarms.Add([pscustomobject]@{ Name = 'Perte Hall' })
        Invoke-Bulk -Config @{ simulationMode = $true }
        $script:Alarms.Count | Should -Be 1
        ($script:Lines -join "`n") | Should -Match 'en double : Perte Hall'
    }
}

Describe 'Statistiques du module MilestonePSTools' {
    It 'Import-BundledModule les coupe avant de charger quoi que ce soit' {
        $old = $env:VMS_ApplicationInsights__Enabled
        try {
            $env:VMS_ApplicationInsights__Enabled = $null
            Mock Get-Module -ParameterFilter { $ListAvailable } { }
            Import-BundledModule -Name 'Absent' -Version '' -DependenciesPath $TestDrive | Out-Null
            $env:VMS_ApplicationInsights__Enabled | Should -Be 'false'
        }
        finally { $env:VMS_ApplicationInsights__Enabled = $old }
    }
}

Describe 'Fenetres' {
    It 'la colonne du nom a une largeur minimale et reste visible au defilement' {
        [xml]$x = Get-Content -Raw -Encoding UTF8 (Join-Path $script:SrcPath 'UI\MainWindow.xaml')
        $grid = $x.SelectNodes('//*[local-name()="DataGrid"]') | Where-Object { $_.GetAttribute('Name', 'http://schemas.microsoft.com/winfx/2006/xaml') -eq 'CamGrid' }
        $grid.FrozenColumnCount | Should -Be '1'
        $first = $grid.SelectSingleNode('*[local-name()="DataGrid.Columns"]/*[1]')
        $first.SortMemberPath | Should -Be 'Name'
        [int]$first.MinWidth | Should -BeGreaterOrEqual 180
    }
    It 'l export previent quand la case Mot de passe est cochee' {
        $code = Get-Content -Raw -Encoding UTF8 (Join-Path $script:SrcPath 'Actions\Export-HardwareReport.ps1')
        $code | Should -Match 'x:Name="PasswordWarn" Visibility="Collapsed"'
        $code | Should -Match "\['MotDePasse'\]\.Add_Checked"
        $code | Should -Match "\['MotDePasse'\]\.Add_Unchecked"
    }
}
