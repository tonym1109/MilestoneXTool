# Captures des fenetres de l'outil avec des donnees fictives, sans serveur Milestone.
# Ne modifie aucun fichier de src/ : App.ps1 est lu, et seule sa COPIE temporaire est adaptee.
param([Parameter(Mandatory)] [string]$Out, [switch]$Launcher)
$ErrorActionPreference = 'Continue'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
New-Item -ItemType Directory -Force $Out | Out-Null
$env:AUDIT_OUT = (Resolve-Path $Out).Path
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms
if ($Launcher) {
    foreach ($f in 'Version', 'Lang/fr', 'Core/Write-ActivityLog', 'Core/ConsoleWindow', 'Core/RequiredModules', 'Core/Initialize-Modules', 'Core/UpdateCheck', 'Core/ServerConnection', 'Core/Settings', 'Core/UiHelpers', 'Core/Show-Launcher') { . (Join-Path $root "src/$f.ps1") }
    $script:Lang = 'fr'; $script:ToolkitLogDirectory = Join-Path $root 'Logs'
    $fn = [regex]::Match((Get-Content -Raw (Join-Path $PSScriptRoot 'Capture-Main.ps1')), '(?s)function Save-Visual \{.*?\n\}').Value
    . ([scriptblock]::Create($fn)); $script:OutCap = $env:AUDIT_OUT
    $script:Ticks = 0; $script:Clock = [Diagnostics.Stopwatch]::StartNew()
    $tm = [System.Windows.Threading.DispatcherTimer]::new(); $tm.Interval = [TimeSpan]::FromSeconds(2)
    $tm.Add_Tick({
        $script:Ticks++
        if ($script:Ticks -eq 2) { Save-Visual $script:_LN.Win '14-demarrage-verifications' }
        if ($script:_LN.State -eq 'connect' -or $script:Clock.Elapsed.TotalSeconds -gt 240) {
            Write-Host "etat $($script:_LN.State) apres $([int]$script:Clock.Elapsed.TotalSeconds) s"
            Save-Visual $script:_LN.Win '15-demarrage-connexion'; $script:_LN.Win.Close()
        }
    })
    $tm.Start()
    Show-Launcher -AppRoot $root -Settings (Read-ToolkitSettings -AppRoot $root) | Out-Null
    return
}
function global:Get-VmsManagementServer {
    $probe = [pscustomobject]@{ Name = ''; PriorityValues = @{ High = 1; Medium = 2; Low = 3 }; CategoryValues = @{ Technique = 1 }; EventTypeGroupValues = @{ 'Device Events' = '1eacbcad-d566-4375-834b-cfbe3d937caa' } }
    $folder = [pscustomobject]@{ P = $probe } | Add-Member ScriptMethod AddAlarmDefinition { $this.P } -PassThru
    $et = [pscustomobject]@{ DisplayName = 'Communication Error'; Name = 'x'; Id = ''; Path = 'EventType[11111111-1111-1111-1111-111111111111]' }
    $grp = [pscustomobject]@{ DisplayName = 'Device - Predefined'; EventTypeFolder = [pscustomobject]@{ EventTypes = @($et) } }
    [pscustomobject]@{ Name = 'SRV-DEMO'; Version = '26.1'; AlarmDefinitionFolder = $folder; EventTypeGroupFolder = [pscustomobject]@{ EventTypeGroups = @($grp) } }
}
function global:Get-VmsAlarmDefinition { }
$app = [IO.File]::ReadAllText((Join-Path $root 'src/App.ps1'))
$needle = '[void]$script:Window.ShowDialog()'
if (-not $app.Contains($needle)) { throw 'Point d''accroche introuvable dans App.ps1' }
$tmp = Join-Path $env:TEMP 'App.audit.ps1'
[IO.File]::WriteAllText($tmp, $app.Replace($needle, ". '$PSScriptRoot\Capture-Main.ps1'"), [Text.UTF8Encoding]::new($true))
& $tmp -RootPath $root -Lang fr -Preconnected
