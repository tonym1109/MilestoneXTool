# Charge a la place de Window.ShowDialog() par Capture-Ui.ps1 : meme portee que App.ps1.
# Donnees entierement FICTIVES. Colonnes de la liste : verifiees ici aux trois tailles de fenetre.
$script:OutCap = $env:AUDIT_OUT
function Save-Visual {
    param($Window, [string]$Name, [int]$W = 0, [int]$H = 0, [double]$Scale = 1.5)
    try {
        $el = $Window.Content
        if ($W) { $el.Measure([System.Windows.Size]::new($W, $H)); $el.Arrange([System.Windows.Rect]::new(0, 0, $W, $H)); $el.UpdateLayout() }
        else { $W = [int][Math]::Ceiling($el.ActualWidth); $H = [int][Math]::Ceiling($el.ActualHeight) }
        $dv = [System.Windows.Media.DrawingVisual]::new(); $dc = $dv.RenderOpen()
        $r = [System.Windows.Rect]::new(0, 0, $W, $H)
        $dc.DrawRectangle($Window.Background, $null, $r)
        $vb = [System.Windows.Media.VisualBrush]::new($el); $vb.Stretch = 'None'; $vb.AlignmentX = 'Left'; $vb.AlignmentY = 'Top'
        $vb.ViewboxUnits = 'Absolute'; $vb.Viewbox = $r
        $dc.DrawRectangle($vb, $null, $r); $dc.Close()
        $bmp = [System.Windows.Media.Imaging.RenderTargetBitmap]::new([int]($W * $Scale), [int]($H * $Scale), 96 * $Scale, 96 * $Scale, [System.Windows.Media.PixelFormats]::Pbgra32)
        $bmp.Render($dv)
        $enc = [System.Windows.Media.Imaging.PngBitmapEncoder]::new(); $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($bmp))
        $fs = [IO.File]::Create((Join-Path $script:OutCap "$Name.png")); $enc.Save($fs); $fs.Dispose()
        Write-Host "capture $Name ${W}x$H"
    } catch { Write-Host "ECHEC $Name : $_" }
}
function Invoke-Pump { $script:Window.Dispatcher.Invoke([Action]{}, [System.Windows.Threading.DispatcherPriority]::ApplicationIdle) }
function Save-Main { param([string]$Name) Invoke-Pump; Save-Visual $script:Window $Name 1280 760 }

$hw = @(); $cams = @(); $states = @(); $ret = @(); $now = Get-Date
$models = 'AXIS P3265-LVE', 'AXIS Q6135-LE PTZ', 'Hanwha XNV-8080R', 'Bosch FLEXIDOME IP 8000i'
$lieux = 'Hall accueil', 'Parking Nord', 'Quai de chargement 2', 'Couloir RDC', 'Local technique', 'Entree fournisseurs', 'Escalier B', 'Toiture Est'
for ($i = 1; $i -le 40; $i++) {
    $srv = if ($i -le 22) { 'SRV-REC-01' } else { 'SRV-REC-02' }; $sid = if ($i -le 22) { 'r1' } else { 'r2' }
    $n = '{0} - {1:D2}' -f $lieux[$i % 8], $i; $ip = "192.0.2.$i"; $m = $models[$i % 4]; $mac = '02:00:00:00:00:{0:X2}' -f $i
    $hw += [pscustomobject]@{ Id = "h$i"; Name = "$m ($ip)"; Enabled = ($i -ne 40); Model = $m; Address = $ip; Server = $srv; Mac = $mac }
    $cams += [pscustomobject]@{ Id = "c$i"; Name = $n; Enabled = ($i -ne 40); RecordingServer = $srv; RecordingServerId = $sid; Model = $m; Address = $ip; Mac = $mac; HardwareName = "$m ($ip)"; HardwareId = "h$i" }
    if ($i -ne 39) { $states += [pscustomobject]@{ Id = "c$i"; State = $(if ($i -in 5, 17, 31) { 'Not Responding' } else { 'Responding' }) } }
    $ret += [pscustomobject]@{ Id = "c$i"; Begin = $now.AddDays(-30 + ($i % 5) * 6); End = $now }
}
$states += [pscustomobject]@{ Id = 'r1'; State = 'Server Responding' }, [pscustomobject]@{ Id = 'r2'; State = 'Server Responding' }
$data = [pscustomobject]@{
    ServerName = 'SRV-DEMO'; CollectedAt = $now; Cameras = $cams; Hardware = $hw; States = $states; Retention = $ret; Errors = @()
    RecordingServers = @(
        [pscustomobject]@{ Id = 'r1'; Name = 'SRV-REC-01'; HostName = 'srv-rec-01.demo.local'; Enabled = $true; HardwareCount = 22; Storages = @([pscustomobject]@{ Name = 'Local'; IsDefault = $true; MaxSizeMB = 20971520; UsedMB = 18500000; RetentionDays = 30; Archives = 1 }) }
        [pscustomobject]@{ Id = 'r2'; Name = 'SRV-REC-02'; HostName = 'srv-rec-02.demo.local'; Enabled = $true; HardwareCount = 18; Storages = @([pscustomobject]@{ Name = 'Local'; IsDefault = $true; MaxSizeMB = 20971520; UsedMB = 9500000; RetentionDays = 30; Archives = 0 }) })
    Licenses = @([pscustomobject]@{ Name = 'XProtect Corporate'; ExpirationDate = $now.AddDays(21).ToString('yyyy-MM-dd'); Slc = 'M01-DEMO'; CarePlus = $now.AddDays(21).ToString('yyyy-MM-dd'); CarePremium = 'N/A' })
    LicenseDetails = @([pscustomobject]@{ LicenseType = 'Hardware Device'; Activated = '39'; InGrace = '1'; GraceExpired = '0'; NotLicensed = '0'; ChangesWithoutActivation = '1 out of 10' })
    LicenseInfo = [pscustomobject]@{ DisplayName = 'XProtect Corporate 2026 R1'; Slc = 'M01-DEMO'; Sku = 'XPCO'; CareLevel = 'Plus'; CareId = '' }
    LicenseOverview = @([pscustomobject]@{ LicenseType = 'Hardware Device'; Activated = '39 out of 40' })
}
$script:Settings.backgroundTasks = $false
$script:Window.Show()
$script:TaskTimer.Stop()
if ($env:AUDIT_REAL) {
    # Mode fidele : la fenetre est vraiment redimensionnee, aucune mise en page forcee.
    $script:ServerName = 'SRV-DEMO'
    $script:DashboardSummary = Get-HealthSummary -Data $data -Thresholds $script:Settings.dashboard
    $script:DashboardData = $data
    $script:CameraRows = @(Get-CameraViewRows -Data $data -Strings $script:T)
    $script:DeviceRows = @(Get-DeviceViewRows -Data $data -CameraRows $script:CameraRows -Strings $script:T)
    Show-DashboardSummary -Summary $script:DashboardSummary -At $now -Seconds 12
    Update-CameraView; Update-ConnectionView
    Write-Host "ecran $([System.Windows.SystemParameters]::PrimaryScreenWidth) x $([System.Windows.SystemParameters]::PrimaryScreenHeight)"
    foreach ($size in @(@(1280, 800), @(1093, 580), @(1000, 560))) {
        $script:Window.Left = 0; $script:Window.Top = 0
        $script:Window.Width = $size[0]; $script:Window.Height = $size[1]
        foreach ($page in 'Home', 'Cameras', 'Exports') {
            Show-Page $page; Invoke-Pump
            if ($page -eq 'Cameras') { $C.CamGrid.SelectedIndex = 0; Invoke-Pump
                Write-Host ("colonnes {0} : {1}" -f $size[0], (($C.CamGrid.Columns | ForEach-Object { [int]$_.ActualWidth }) -join ' ')) }
            Save-Visual $script:Window "30-$page-$($size[0])"
        }
        if ($size[0] -eq 1280) { Show-Page Changes; Invoke-Pump; Save-Visual $script:Window '30-Changes-1280'; Show-Page Exports; $C.PageExports.ScrollToEnd(); Invoke-Pump; Save-Visual $script:Window '30-Exports-bas-1280'; $C.PageExports.ScrollToTop() }
    }
    return
}
$C.NavHome.IsChecked = $true; Show-Page Home
Save-Main '01-accueil-avant-analyse'
$script:DashboardSummary = Get-HealthSummary -Data $data -Thresholds $script:Settings.dashboard
$script:DashboardData = $data; $script:ServerName = 'SRV-DEMO'
$script:CameraRows = @(Get-CameraViewRows -Data $data -Strings $script:T)
$script:DeviceRows = @(Get-DeviceViewRows -Data $data -CameraRows $script:CameraRows -Strings $script:T)
Show-DashboardSummary -Summary $script:DashboardSummary -At $now -Seconds 12
Update-CameraView; Update-ConnectionView
Save-Main '02-accueil-analyse'
$C.PageHome.ScrollToEnd(); Save-Main '03-accueil-bas'; $C.PageHome.ScrollToTop()
Show-Page Cameras; $C.CamGrid.SelectedIndex = 0; Save-Main '04-cameras'
Show-Page Exports; Save-Main '05-exports'
Show-Page Changes; Save-Main '06-modifications'
Show-Page Journal; Save-Main '07-journal'
Show-Page Cameras; Invoke-Pump; Save-Visual $script:Window '08-cameras-petite-fenetre' 984 520
Show-Page Exports; Invoke-Pump; Save-Visual $script:Window '09-exports-petite-fenetre' 984 520

# Boites de dialogue : une minuterie photographie puis ferme chaque fenetre rattachee
$script:DlgName = ''
$tm = [System.Windows.Threading.DispatcherTimer]::new(); $tm.Interval = [TimeSpan]::FromMilliseconds(1200)
$tm.Add_Tick({ foreach ($w in @($script:Window.OwnedWindows)) { $pw = $w.FindName('ChkMotDePasse'); if ($pw) { $pw.IsChecked = $true; $w.UpdateLayout() }; Save-Visual $w $script:DlgName; $w.Close() } })
$tm.Start()
$steps = [ordered]@{
    '10-parametres'     = { Show-SettingsWindow -AppRoot $script:AppRoot -Settings $script:Settings -Owner $script:Window }
    '11-colonnes-export' = { Show-ExportColumnSelector -AppRoot $script:AppRoot -SelectedPresetId '' -Formats (Get-ToolkitReportFormats -Config $script:Config) }
    '12-alarmes'        = { Show-AlarmBuilderDialog }
    '13-confirmation'   = { Confirm-ServerChange -Config @{ simulationMode = $false } -Message ($script:T.SF_AlarmConfirm -f 40) -ConfirmLabel ($script:T.SF_BtnAlarmConfirm -f 40) }
}
foreach ($k in $steps.Keys) { $script:DlgName = $k; try { & $steps[$k] | Out-Null } catch { Write-Host "dialogue $k : $($_.Exception.Message)" } }
$tm.Stop()
$html = ConvertTo-HealthReportHtml -Summary $script:DashboardSummary -Strings $script:T -ServerName 'SRV-DEMO' -CompanyName 'Societe Demo' -AppVersion $script:AppVersion -GeneratedAt $now
[IO.File]::WriteAllText((Join-Path $script:OutCap 'rapport-client.html'), $html, [Text.UTF8Encoding]::new($true))
$rows = @($script:CameraRows | Select-Object -First 12 | ForEach-Object { [pscustomobject]@{ Nom = $_.Name; Modele = $_.Model; IP = $_.Address; 'Mot de passe' = 'motdepasse-fictif' } })
$inv = New-ToolkitHtmlReport -Title 'Inventaire' -Sections @([pscustomobject]@{ Title = 'Cameras'; Rows = $rows; Severity = @(); Sensitive = @('Mot de passe'); Note = '' }) -Strings $script:T -ServerName 'SRV-DEMO'
[IO.File]::WriteAllText((Join-Path $script:OutCap 'inventaire.html'), $inv, [Text.UTF8Encoding]::new($true))


