# Tests v5.8.2 : la capture par camera ne passe plus par Select-Camera (fenetre du SDK
# Milestone ouverte depuis le fil d'arriere-plan, qui pouvait rester invisible).

BeforeDiscovery { $script:IsWin = [System.Environment]::OSVersion.Platform -eq 'Win32NT' }

BeforeAll {
    $script:SrcPath = (Resolve-Path (Join-Path $PSScriptRoot '..\src')).Path
    . (Join-Path $script:SrcPath 'Lang\fr.ps1')
    foreach ($f in 'Write-ActivityLog', 'UiHelpers', 'BackgroundTask', 'CameraSnapshot', 'CameraPicker', 'VmsCompat', 'ParallelRunner') {
        . (Join-Path $script:SrcPath "Core\$f.ps1")
    }
    . (Join-Path $script:SrcPath 'Actions\Get-SnapshotSelected.ps1')
    $script:ToolkitLogDirectory = Join-Path $TestDrive 'logs'
    $script:IdA = '11111111-1111-1111-1111-111111111111'
    $script:IdB = '22222222-2222-2222-2222-222222222222'
    $script:IdC = '33333333-3333-3333-3333-333333333333'
    # Faux module Milestone : B n'a pas d'enregistrement, C est desactivee
    $script:FakeModule = Join-Path $TestDrive 'FauxMilestone.psm1'
    Set-Content -LiteralPath $script:FakeModule -Encoding UTF8 -Value @"
function Get-VmsManagementServer { [pscustomobject]@{ Name = 'SRV' } }
function Get-VmsCamera {
    [CmdletBinding()] param([guid[]]`$Id)
    `$all = @(
        [pscustomobject]@{ Id = '$script:IdB'; Name = 'Quai'; Enabled = `$true }
        [pscustomobject]@{ Id = '$script:IdA'; Name = 'Entree'; Enabled = `$true }
        [pscustomobject]@{ Id = '$script:IdC'; Name = 'Atelier'; Enabled = `$false })
    if (`$Id) { `$all | Where-Object { [guid]`$_.Id -in `$Id } } else { `$all | Where-Object Enabled }
}
function Select-Camera { throw 'Select-Camera ne doit plus etre appelee' }
function Get-Snapshot {
    [CmdletBinding()] param([Parameter(ValueFromPipeline)]`$Camera, [switch]`$Save, `$Path, `$FileName, `$Behavior, `$Quality, [datetime]`$Timestamp)
    process {
        if (`$Camera.Name -eq 'Quai') { Write-Warning 'Unable to connect to Quai'; return }
        Set-Content -LiteralPath (Join-Path `$Path `$FileName) -Value 'jpg'
    }
}
"@
    Import-Module $script:FakeModule -Global -Force
}
AfterAll { Remove-Module FauxMilestone -ErrorAction SilentlyContinue }

Describe 'Fonctions de la fenetre de choix' {
    It 'lignes simples, triees par nom' {
        @(ConvertTo-CameraPickerRow -Cameras @(Get-VmsCamera)).Name | Should -Be @('Entree', 'Quai')
        @(ConvertTo-CameraPickerRow -Cameras $null).Count | Should -Be 0
    }
    It 'recherche dans le nom et le detail, caracteres speciaux neutralises, choix conserve' {
        $rows = @([pscustomobject]@{ Id = 'a'; Name = "Hall [1] d'entree" }, [pscustomobject]@{ Id = 'b'; Name = '100% quai' })
        $details = Get-CameraPickerDetailMap -CameraRows @([pscustomobject]@{ Id = 'B'; Model = 'AXIS'; Address = '10.0.0.4'; Server = '' })
        $t = New-CameraPickerTable -Rows $rows -Details $details
        foreach ($case in @(@("[1] d'", 'a'), @('100%', 'b'), @('axis', 'b'), @('10.0.0.4', 'b'))) {
            $t.DefaultView.RowFilter = Get-CameraPickerFilter -Text $case[0]
            @($t.DefaultView | ForEach-Object { $_['Id'] }) | Should -Be @($case[1]) -Because $case[0]
        }
        $t.Rows[0]['Selected'] = $true          # masquee par le filtre courant : reste choisie
        Get-CameraPickerSelection -Table $t | Should -Be @('a')
        $t.DefaultView.RowFilter = Get-CameraPickerFilter -Text ' '
        $t.DefaultView.Count | Should -Be 2
    }
}

Describe 'Plus aucune fenetre Milestone ouverte en arriere-plan' {
    It 'les captures n appellent plus Select-Camera' {
        foreach ($f in 'Get-SnapshotSelected', 'Get-SnapshotAll', 'Get-PtzPresetSnapshot') {
            Get-Content -Raw (Join-Path $script:SrcPath "Actions\$f.ps1") | Should -Not -Match '(?<!-Toolkit)\bSelect-Camera\b' -Because $f
        }
    }
    It 'App.ps1 charge CameraPicker aussi dans le fil d arriere-plan' {
        Get-Content -Raw (Join-Path $script:SrcPath 'App.ps1') | Should -Match "(?s)TaskCoreFiles = @\([^)]*'CameraPicker'"
    }
}

Describe 'Capture par camera dans le vrai moteur d arriere-plan' {
    BeforeAll {
        # Lance l'action comme App.ps1 ; $Answer = Id choisis dans la fenetre ($null = annuler)
        function Invoke-CaptureTask {
            param([string[]]$CameraIds = @(), [string[]]$Answer)
            $out = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
            $e = Start-ToolkitTaskEngine -InitScript (Get-ToolkitTaskInitScript) -InitParameters @{
                SrcPath = $script:SrcPath; LangName = 'fr'; ModulePaths = @($script:FakeModule); DependenciesPath = ''; Probe = $true
                CoreFiles = @('Write-ActivityLog', 'Diagnostics', 'Settings', 'UiHelpers', 'BackgroundTask', 'CameraSnapshot', 'CameraPicker', 'VmsCompat', 'ParallelRunner')
                ActionFiles = @('Get-SnapshotSelected')
            } -Variables @{ ToolkitLogDirectory = $out; LogSessionId = 't'; LogDebugEnabled = $false; Lang = 'fr' }
            $asked = $null
            $wait = {
                $limit = [datetime]::Now.AddSeconds(60)
                while ([datetime]::Now -lt $limit) {
                    $r = Receive-ToolkitTaskEngine -Engine $e
                    if ($r) { return $r }
                    $req = $e.Sync.UiRequest
                    if ($req) {
                        $e.Sync.UiRequest = $null
                        Set-Variable -Name asked -Value $req -Scope 1
                        $e.Sync.UiResponse = @{ Id = $req.Id; Error = $null; Result = $(if ($Answer) { @{ Ids = $Answer } }) }
                    }
                    Start-Sleep -Milliseconds 20
                }
                throw 'La tache est restee bloquee'
            }
            try {
                $init = & $wait
                if ($init.Status -ne 'Ready') { throw $init.ErrorMessage }
                $task = Add-ToolkitTask -Queue (New-ToolkitTaskQueue) -Name 'Capture' -Arguments @{ SnapshotTime = $null; CameraIds = $CameraIds } -Script {
                    Get-SnapshotSelected -Config $script:Config -Log $logCallback -Cancel $script:IsCancelled `
                        -SnapshotTime $TaskArgs.SnapshotTime -CameraIds $TaskArgs.CameraIds
                }
                Start-ToolkitEngineTask -Engine $e -Task $task -Config @{ outputDirectory = $out; snapshotQuality = 90; parallelism = 4 }
                $r = & $wait
                [pscustomobject]@{
                    Status = $r.Status; Error = $r.ErrorMessage; Asked = $asked
                    Log    = @((Get-ToolkitTaskMessage -Sync $e.Sync).Text) -join "`n"
                    Files  = @(Get-ChildItem (Join-Path $out 'Snapshots') -Filter *.jpg -ErrorAction SilentlyContinue | ForEach-Object Name)
                }
            }
            finally { [void](Stop-ToolkitTaskEngine -Engine $e) }
        }
    }
    It 'sans selection : demande le choix a la fenetre principale, puis capture' {
        $r = Invoke-CaptureTask -Answer $script:IdA
        $r.Error | Should -BeNullOrEmpty
        $r.Status | Should -Be 'Done'
        $r.Asked.Command | Should -Be 'Show-CameraPicker'
        @($r.Asked.Arguments.Rows).Count | Should -Be 2
        $r.Files.Count | Should -Be 1
        $r.Files[0] | Should -Match '^Entree_11111111_'
    }
    It 'choix annule : la tache se termine sans rien capturer' {
        $r = Invoke-CaptureTask
        $r.Status | Should -Be 'Done'
        $r.Files.Count | Should -Be 0
        $r.Log | Should -Match ([regex]::Escape($script:T.SS_LogNone))
    }
    It 'cameras deja selectionnees : aucune fenetre ; echec et camera desactivee signales' {
        $r = Invoke-CaptureTask -CameraIds $script:IdA, $script:IdB, $script:IdC
        $r.Status | Should -Be 'Done'
        $r.Asked | Should -BeNullOrEmpty
        $r.Files.Count | Should -Be 1
        $r.Log | Should -Match "'Quai' : Unable to connect to Quai"
        $r.Log | Should -Match "'Atelier' \($($script:T.SNAP_Disabled)\)"
    }
}

Describe 'Fenetre de choix reelle (Windows)' -Skip:(-not $script:IsWin) {
    BeforeAll {
        Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
        $script:UiPath = Join-Path $script:SrcPath 'UI'
        $script:ToolkitDialogOwner = $null; $script:ToolkitOwnerHandle = $null
        # Pilote la fenetre comme un utilisateur, une fois affichee
        function Invoke-Picker {
            param([scriptblock]$Drive)
            $script:PickerDrive = $Drive; $script:PickerError = $null
            function Set-ToolkitDialogOwner {
                param($Window)
                $Window.Add_ContentRendered({
                    param($s)
                    try { & $script:PickerDrive $s } catch { $script:PickerError = $_; $s.Close() }
                })
            }
            $res = Show-CameraPicker -Rows $script:PickRows
            if ($script:PickerError) { throw $script:PickerError }
            return $res
        }
        function Find-CheckBox($Element) {
            for ($i = 0; $i -lt [System.Windows.Media.VisualTreeHelper]::GetChildrenCount($Element); $i++) {
                $c = [System.Windows.Media.VisualTreeHelper]::GetChild($Element, $i)
                if ($c -is [System.Windows.Controls.CheckBox]) { $c } else { Find-CheckBox $c }
            }
        }
        $script:Click = [System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent)
        $script:PickRows = @(1..30 | ForEach-Object { [pscustomobject]@{ Id = "id$_"; Name = ('Parking & Hall_{0:D2}' -f $_) } })
        $script:CameraRows = @($script:PickRows | ForEach-Object { [pscustomobject]@{ Id = $_.Id; Model = 'AXIS P3265'; Address = '192.0.2.1'; Server = 'SRV-REC-01' } })
    }
    It 'une case cochee a la souris est prise en compte' {
        $r = Invoke-Picker {
            param($w)
            if ($w.FindName('BtnOk').IsEnabled) { throw 'Capturer actif sans choix' }
            $boxes = @(Find-CheckBox $w.FindName('LstCameras'))
            if ($boxes.Count -lt 3) { throw "cases visibles : $($boxes.Count)" }
            $peer = [System.Windows.Automation.Peers.CheckBoxAutomationPeer]::new($boxes[1])
            $peer.GetPattern([System.Windows.Automation.Peers.PatternInterface]::Toggle).Toggle()
            $boxes[1].RaiseEvent($script:Click)
            if (-not $w.FindName('BtnOk').IsEnabled) { throw 'Capturer reste grise' }
            if ($env:PICKER_CAPTURE) {
                $el = $w.Content; $el.UpdateLayout()
                $bmp = [System.Windows.Media.Imaging.RenderTargetBitmap]::new([int]($el.ActualWidth * 1.5), [int]($el.ActualHeight * 1.5), 144, 144, [System.Windows.Media.PixelFormats]::Pbgra32)
                $bmp.Render($el)
                $enc = [System.Windows.Media.Imaging.PngBitmapEncoder]::new(); $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($bmp))
                $fs = [IO.File]::Create($env:PICKER_CAPTURE); $enc.Save($fs); $fs.Dispose()
            }
            $w.FindName('BtnOk').RaiseEvent($script:Click)
        }
        $r.Ids | Should -Be @('id2')
    }
    It 'recherche puis tout cocher : seulement les cameras affichees' {
        $r = Invoke-Picker {
            param($w)
            $w.FindName('TxtSearch').Text = 'hall_1'
            $w.FindName('BtnSelectAll').RaiseEvent($script:Click)
            $w.FindName('TxtSearch').Text = ''
            $w.FindName('BtnOk').RaiseEvent($script:Click)
        }
        @($r.Ids).Count | Should -Be 10
    }
    It 'fermer la fenetre annule' {
        Invoke-Picker { param($w) $w.Close() } | Should -BeNullOrEmpty
    }
}
