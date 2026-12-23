<#
.SYNOPSIS
    Exporte un rapport Excel de tous les equipements Milestone.
    Colonnes selectionnables via une fenetre de choix. Mots de passe exclus par defaut.
#>

function Show-ExportColumnSelector {
    param(
        [string]$AppRoot = $script:AppRoot,
        [string]$SelectedPresetId = '',
        # Formats coches a l'ouverture (ceux des parametres) : @{ Html; Xlsx; Csv }
        $Formats = $null
    )
    if (-not $Formats) { $Formats = Get-ToolkitReportFormats -Config @{} }
    # Textes proteges pour le XAML (un & ou un guillemet casserait le chargement)
    $t = @{}
    foreach ($k in @('EH_DialogTitle', 'EP_Label', 'EP_BtnDelete', 'EP_BtnSave', 'EP_PasswordNote', 'EH_PasswordWarn', 'EH_BtnSelectAll',
                     'EH_BtnDeselAll', 'EH_SelectCols', 'EH_GrpHardware', 'EH_ChkNom', 'EH_ChkFabricant', 'EH_ChkModele',
                     'EH_ChkIP', 'EH_ChkMAC', 'EH_ChkFirmware', 'EH_ChkServeurRec', 'EH_ChkUser', 'EH_ChkPassword',
                     'EH_GrpFlux', 'EH_ChkCodecRec', 'EH_ChkResRec', 'EH_ChkFpsRec', 'EH_ChkCodecLive', 'EH_ChkResLive',
                     'EH_ChkFpsLive', 'EH_ChkFluxSupp', 'EH_GrpRetention', 'EH_ChkRetention', 'EH_GrpOptions',
                     'EH_ChkImagesRef', 'EH_ChkSnapshotJ7', 'EH_ChkSnapshot', 'EH_GrpMiseEnPage', 'EH_LblRowsPerPage',
                     'EH_RppUnlimited', 'EH_BtnCancel', 'EH_BtnExport', 'RF_Title', 'RF_Html', 'RF_Xlsx', 'RF_Csv', 'RF_Hint')) {
        $t[$k] = ConvertTo-XamlText $script:T[$k]
    }

    # Style clair commun (cles L* de src/UI/Theme.xaml, fusionne par Import-ToolkitXaml)
    $xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="$($t.EH_DialogTitle)"
        Width="600" SizeToContent="Height" ResizeMode="NoResize" ShowInTaskbar="False"
        WindowStartupLocation="CenterOwner"
        Background="{DynamicResource LContent}" Foreground="{DynamicResource LText}"
        FontFamily="Segoe UI Variable, Segoe UI" FontSize="14">
    <DockPanel>
        <Border DockPanel.Dock="Bottom" Background="{DynamicResource LFooter}" BorderBrush="{DynamicResource LBorder}"
                BorderThickness="0,1,0,0" Padding="20,12">
            <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
                <Button x:Name="BtnExport" Content="$($t.EH_BtnExport)" IsDefault="True" MinWidth="110"
                        Style="{DynamicResource LPrimaryButton}" MinHeight="36" Margin="0,0,8,0"/>
                <Button x:Name="BtnCancel" Content="$($t.EH_BtnCancel)" IsCancel="True" MinWidth="110"
                        Style="{DynamicResource LSecondaryButton}" MinHeight="36"/>
            </StackPanel>
        </Border>
        <ScrollViewer VerticalScrollBarVisibility="Auto">
            <StackPanel Margin="20,16,20,16">

                <Border Style="{DynamicResource LCardBorder}" Padding="16,12" Margin="0,0,0,12">
                    <StackPanel>
                        <DockPanel>
                            <TextBlock x:Name="LblPreset" Text="$($t.EP_Label)" FontWeight="SemiBold"
                                       VerticalAlignment="Center" Margin="0,0,10,0"/>
                            <Button x:Name="BtnPresetDelete" DockPanel.Dock="Right" Content="$($t.EP_BtnDelete)"
                                    Style="{DynamicResource LSecondaryButton}" Margin="6,0,0,0"/>
                            <Button x:Name="BtnPresetSave" DockPanel.Dock="Right" Content="$($t.EP_BtnSave)"
                                    Style="{DynamicResource LSecondaryButton}" Margin="6,0,0,0"/>
                            <ComboBox x:Name="CboPreset" Style="{DynamicResource LComboBox}"
                                      AutomationProperties.LabeledBy="{Binding ElementName=LblPreset}"/>
                        </DockPanel>
                        <TextBlock Text="$($t.EP_PasswordNote)" Style="{DynamicResource LHint}" Margin="0,6,0,0"/>
                    </StackPanel>
                </Border>

                <DockPanel Margin="0,0,0,10">
                    <StackPanel DockPanel.Dock="Right" Orientation="Horizontal">
                        <Button x:Name="BtnSelectAll" Content="$($t.EH_BtnSelectAll)" Style="{DynamicResource LLinkButton}"
                                VerticalAlignment="Center" Margin="0,0,14,0"/>
                        <Button x:Name="BtnDeselectAll" Content="$($t.EH_BtnDeselAll)" Style="{DynamicResource LLinkButton}"
                                VerticalAlignment="Center"/>
                    </StackPanel>
                    <TextBlock Text="$($t.EH_SelectCols)" TextWrapping="Wrap" VerticalAlignment="Center" Margin="0,0,12,0"/>
                </DockPanel>

                <Border Style="{DynamicResource LCardBorder}" Padding="16,10" Margin="0,0,0,8">
                    <StackPanel>
                        <TextBlock Text="$($t.EH_GrpHardware)" FontWeight="SemiBold" Margin="0,0,0,4"/>
                        <UniformGrid Columns="3">
                            <CheckBox x:Name="ChkNom"         Content="$($t.EH_ChkNom)"        IsChecked="True"/>
                            <CheckBox x:Name="ChkFabricant"   Content="$($t.EH_ChkFabricant)"  IsChecked="True"/>
                            <CheckBox x:Name="ChkModele"      Content="$($t.EH_ChkModele)"     IsChecked="True"/>
                            <CheckBox x:Name="ChkIP"          Content="$($t.EH_ChkIP)"         IsChecked="True"/>
                            <CheckBox x:Name="ChkMAC"         Content="$($t.EH_ChkMAC)"        IsChecked="False"/>
                            <CheckBox x:Name="ChkFirmware"    Content="$($t.EH_ChkFirmware)"   IsChecked="False"/>
                            <CheckBox x:Name="ChkServeurRec"  Content="$($t.EH_ChkServeurRec)" IsChecked="False"/>
                            <CheckBox x:Name="ChkUtilisateur" Content="$($t.EH_ChkUser)"       IsChecked="False"/>
                            <CheckBox x:Name="ChkMotDePasse"  Content="$($t.EH_ChkPassword)"   IsChecked="False"
                                      Foreground="{DynamicResource LRedText}"/>
                        </UniformGrid>
                        <Border x:Name="PasswordWarn" Visibility="Collapsed" Background="{DynamicResource LOrangeBg}"
                                BorderBrush="{DynamicResource LOrangeBorder}" BorderThickness="1" CornerRadius="6"
                                Padding="10,8" Margin="0,6,0,2">
                            <TextBlock Text="$($t.EH_PasswordWarn)" FontSize="13" TextWrapping="Wrap"
                                       Foreground="{DynamicResource LOrangeText}"/>
                        </Border>
                    </StackPanel>
                </Border>

                <Border Style="{DynamicResource LCardBorder}" Padding="16,10" Margin="0,0,0,8">
                    <StackPanel>
                        <TextBlock Text="$($t.EH_GrpFlux)" FontWeight="SemiBold" Margin="0,0,0,4"/>
                        <UniformGrid Columns="3">
                            <CheckBox x:Name="ChkCodecEnreg"      Content="$($t.EH_ChkCodecRec)"  IsChecked="False"/>
                            <CheckBox x:Name="ChkResolutionEnreg" Content="$($t.EH_ChkResRec)"    IsChecked="True"/>
                            <CheckBox x:Name="ChkFPSEnreg"        Content="$($t.EH_ChkFpsRec)"    IsChecked="True"/>
                            <CheckBox x:Name="ChkCodecLive"       Content="$($t.EH_ChkCodecLive)" IsChecked="False"/>
                            <CheckBox x:Name="ChkResolutionLive"  Content="$($t.EH_ChkResLive)"   IsChecked="False"/>
                            <CheckBox x:Name="ChkFPSLive"         Content="$($t.EH_ChkFpsLive)"   IsChecked="False"/>
                            <CheckBox x:Name="ChkFluxSupp"        Content="$($t.EH_ChkFluxSupp)"  IsChecked="False"/>
                        </UniformGrid>
                    </StackPanel>
                </Border>

                <Border Style="{DynamicResource LCardBorder}" Padding="16,10" Margin="0,0,0,8">
                    <StackPanel>
                        <TextBlock Text="$($t.EH_GrpRetention)" FontWeight="SemiBold" Margin="0,0,0,4"/>
                        <CheckBox x:Name="ChkRetention" Content="$($t.EH_ChkRetention)" IsChecked="True"/>
                    </StackPanel>
                </Border>

                <Border Style="{DynamicResource LCardBorder}" Padding="16,10" Margin="0,0,0,8">
                    <StackPanel>
                        <TextBlock Text="$($t.EH_GrpOptions)" FontWeight="SemiBold" Margin="0,0,0,4"/>
                        <CheckBox x:Name="ChkImagesRef"  Content="$($t.EH_ChkImagesRef)"  IsChecked="False"/>
                        <CheckBox x:Name="ChkSnapshotJ7" Content="$($t.EH_ChkSnapshotJ7)" IsChecked="True"/>
                        <CheckBox x:Name="ChkSnapshot"   Content="$($t.EH_ChkSnapshot)"   IsChecked="True"/>
                    </StackPanel>
                </Border>

                <!-- Format du rapport : choisi ici, retenu pour les prochains exports -->
                <Border Style="{DynamicResource LCardBorder}" Padding="16,10" Margin="0,0,0,8">
                    <StackPanel>
                        <TextBlock Text="$($t.RF_Title)" FontWeight="SemiBold" Margin="0,0,0,6"/>
                        <WrapPanel Orientation="Horizontal">
                            <CheckBox x:Name="ChkFmtHtml" Content="$($t.RF_Html)" Margin="0,0,18,4"/>
                            <CheckBox x:Name="ChkFmtXlsx" Content="$($t.RF_Xlsx)" Margin="0,0,18,4"/>
                            <CheckBox x:Name="ChkFmtCsv"  Content="$($t.RF_Csv)"  Margin="0,0,18,4"/>
                        </WrapPanel>
                        <TextBlock Text="$($t.RF_Hint)" Style="{DynamicResource LHint}" TextWrapping="Wrap"/>
                    </StackPanel>
                </Border>

                <Border Style="{DynamicResource LCardBorder}" Padding="16,10">
                    <StackPanel>
                        <TextBlock Text="$($t.EH_GrpMiseEnPage)" FontWeight="SemiBold" Margin="0,0,0,6"/>
                        <StackPanel Orientation="Horizontal">
                            <TextBlock x:Name="LblRowsPerPage" Text="$($t.EH_LblRowsPerPage)" VerticalAlignment="Center" Margin="0,0,10,0"/>
                            <ComboBox x:Name="CboRowsPerPage" Width="140" Style="{DynamicResource LComboBox}"
                                      AutomationProperties.LabeledBy="{Binding ElementName=LblRowsPerPage}">
                                <ComboBoxItem Content="$($t.EH_RppUnlimited)" IsSelected="True"/>
                                <ComboBoxItem Content="5"/>
                                <ComboBoxItem Content="10"/>
                                <ComboBoxItem Content="15"/>
                                <ComboBoxItem Content="20"/>
                                <ComboBoxItem Content="25"/>
                                <ComboBoxItem Content="50"/>
                            </ComboBox>
                        </StackPanel>
                    </StackPanel>
                </Border>

            </StackPanel>
        </ScrollViewer>
    </DockPanel>
</Window>
"@

    $window = (Import-ToolkitXaml -Xaml $xaml).Window
    # Toujours devant la fenetre principale, hauteur limitee a l'ecran
    Set-ToolkitDialogOwner -Window $window

    $checkboxes = [ordered]@{
        'Nom'             = $window.FindName('ChkNom')
        'Fabricant'       = $window.FindName('ChkFabricant')
        'Modele'          = $window.FindName('ChkModele')
        'IP'              = $window.FindName('ChkIP')
        'MAC'             = $window.FindName('ChkMAC')
        'Firmware'        = $window.FindName('ChkFirmware')
        'ServeurRec'      = $window.FindName('ChkServeurRec')
        'Utilisateur'     = $window.FindName('ChkUtilisateur')
        'MotDePasse'      = $window.FindName('ChkMotDePasse')
        'CodecEnreg'      = $window.FindName('ChkCodecEnreg')
        'ResolutionEnreg' = $window.FindName('ChkResolutionEnreg')
        'FPSEnreg'        = $window.FindName('ChkFPSEnreg')
        'CodecLive'       = $window.FindName('ChkCodecLive')
        'ResolutionLive'  = $window.FindName('ChkResolutionLive')
        'FPSLive'         = $window.FindName('ChkFPSLive')
        'FluxSupp'        = $window.FindName('ChkFluxSupp')
        'Retention'       = $window.FindName('ChkRetention')
        'ImagesRef'       = $window.FindName('ChkImagesRef')
        'SnapshotJ7'      = $window.FindName('ChkSnapshotJ7')
        'Snapshot'        = $window.FindName('ChkSnapshot')
    }

    # Style clair des cases (le theme est fusionne apres le chargement du XAML :
    # une StaticResource vers le theme y echouerait, d'ou ce reglage par le code)
    foreach ($chk in $checkboxes.Values) {
        $chk.SetResourceReference([System.Windows.FrameworkElement]::StyleProperty, 'LCheckBox')
        $chk.FontSize = 13
        $chk.Margin   = [System.Windows.Thickness]::new(0, 5, 8, 5)
    }

    # Mots de passe : l'export reste libre, un avertissement s'affiche tant que la case est
    # cochee (Checked/Unchecked : vaut aussi pour "Tout cocher" et les prereglages).
    $passwordWarn = $window.FindName('PasswordWarn')
    $checkboxes['MotDePasse'].Add_Checked({ $passwordWarn.Visibility = 'Visible' })
    $checkboxes['MotDePasse'].Add_Unchecked({ $passwordWarn.Visibility = 'Collapsed' })

    # Demande a l'utilisateur de choisir le dossier des images de reference.
    # Decoche la case si l'utilisateur annule la selection.
    function Select-RefImagesFolder {
        param([System.Windows.Controls.CheckBox]$Checkbox)
        $dlg = [System.Windows.Forms.FolderBrowserDialog]::new()
        $dlg.Description       = $script:T.EH_RefImagesFolderPrompt
        $dlg.ShowNewFolderButton = $false
        if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
            $Checkbox.Tag = $dlg.SelectedPath
            return $true
        }
        return $false
    }

    $checkboxes['ImagesRef'].Add_Click({
        $chk = $checkboxes['ImagesRef']
        if ($chk.IsChecked -eq $true -and -not (Select-RefImagesFolder -Checkbox $chk)) {
            $chk.IsChecked = $false
        }
    })

    # ------------------------------------------------------------------
    # PREREGLAGES (voir src/Core/ExportPresets.ps1)
    # ------------------------------------------------------------------
    $cboPreset    = $window.FindName('CboPreset')
    $btnPresetDel = $window.FindName('BtnPresetDelete')
    $cboRpp       = $window.FindName('CboRowsPerPage')
    $chkFmt = @{ Html = $window.FindName('ChkFmtHtml'); Xlsx = $window.FindName('ChkFmtXlsx'); Csv = $window.FindName('ChkFmtCsv') }
    foreach ($k in $chkFmt.Keys) { $chkFmt[$k].IsChecked = [bool]$Formats.$k }
    $script:_EP_Applying = $false

    # Selectionne dans la liste "lignes par page" la valeur demandee (0 = illimite)
    $selectRowsPerPage = {
        param([int]$Rpp)
        foreach ($it in $cboRpp.Items) {
            $v = if ($it.Content -eq $script:T.EH_RppUnlimited) { 0 } else { [int]$it.Content }
            if ($v -eq $Rpp) { $cboRpp.SelectedItem = $it; return }
        }
    }

    # (Re)construit la liste : "(personnalise)", prereglages integres, prereglages utilisateur
    $fillPresets = {
        param([string]$SelectId)
        $script:_EP_Applying = $true
        $cboPreset.Items.Clear()
        $custom = [System.Windows.Controls.ComboBoxItem]::new()
        $custom.Content = $script:T.EP_Custom; $custom.Tag = $null
        [void]$cboPreset.Items.Add($custom)
        $all = @(Get-BuiltInExportPresets) + @(Get-UserExportPresets -AppRoot $AppRoot)
        foreach ($p in $all) {
            $item = [System.Windows.Controls.ComboBoxItem]::new()
            $item.Content = if ($p.BuiltIn) { $script:T[$p.NameKey] } else { $p.Name + $script:T.EP_UserSuffix }
            $item.Tag     = $p
            [void]$cboPreset.Items.Add($item)
        }
        $cboPreset.SelectedIndex = 0
        foreach ($it in $cboPreset.Items) {
            if ($it.Tag -and $it.Tag.Id -eq $SelectId) { $cboPreset.SelectedItem = $it; break }
        }
        $script:_EP_Applying = $false
    }

    # Applique le prereglage choisi aux cases a cocher
    $cboPreset.Add_SelectionChanged({
        $p = $cboPreset.SelectedItem.Tag
        $btnPresetDel.IsEnabled = [bool]($p -and -not $p.BuiltIn)
        if (-not $p -or $script:_EP_Applying) { return }
        $script:_EP_Applying = $true
        foreach ($name in $checkboxes.Keys) { $checkboxes[$name].IsChecked = ($p.Columns -contains $name) }
        & $selectRowsPerPage $p.RowsPerPage
        $script:_EP_Applying = $false
    })

    # Toute modification manuelle d'une case => "(personnalise)"
    foreach ($chk in $checkboxes.Values) {
        $chk.Add_Click({ if (-not $script:_EP_Applying) { $cboPreset.SelectedIndex = 0 } })
    }

    $window.FindName('BtnPresetSave').Add_Click({
        $current = $cboPreset.SelectedItem.Tag
        $default = if ($current -and -not $current.BuiltIn) { $current.Name } else { '' }
        $name = Read-ToolkitInput -Prompt $script:T.EP_PromptName -Title $script:T.EP_PromptTitle -Default $default `
            -ConfirmLabel $script:T.EP_BtnSaveConfirm -Owner $window
        if (-not $name) { return }
        $cols = @($checkboxes.Keys | Where-Object { $checkboxes[$_].IsChecked -eq $true })
        $rppRaw = $cboRpp.SelectedItem.Content
        $rpp    = if ($rppRaw -eq $script:T.EH_RppUnlimited) { 0 } else { [int]$rppRaw }
        try {
            $id = Save-UserExportPreset -AppRoot $AppRoot -Name $name -Columns $cols -RowsPerPage $rpp
            & $fillPresets $id
        }
        catch {
            Show-ToolkitError -Message $script:T.EP_SaveErrorSimple -Details $_.Exception.Message -Title $script:T.EP_PromptTitle -Owner $window
        }
    })

    $btnPresetDel.Add_Click({
        $p = $cboPreset.SelectedItem.Tag
        if (-not $p -or $p.BuiltIn) { return }
        $answer = Show-ToolkitMessage -Text ($script:T.EP_DeleteConfirm -f $p.Name) -Buttons YesNo -Icon Question `
            -ConfirmLabel $script:T.EP_BtnDeleteConfirm -CancelLabel $script:T.UI_Cancel -Destructive -Owner $window
        if ("$answer" -eq 'Yes') {
            Remove-UserExportPreset -AppRoot $AppRoot -Name $p.Name
            & $fillPresets ''
        }
    })

    # Etat initial : dernier prereglage utilise (sinon "Standard", qui correspond
    # aux cases cochees par defaut dans le XAML).
    if (-not $SelectedPresetId) { $SelectedPresetId = 'builtin:standard' }
    & $fillPresets ''
    foreach ($it in $cboPreset.Items) {
        if ($it.Tag -and $it.Tag.Id -eq $SelectedPresetId) { $cboPreset.SelectedItem = $it; break }
    }

    $window.FindName('BtnSelectAll').Add_Click({
        foreach ($chk in $checkboxes.Values) { $chk.IsChecked = $true }
        $cboPreset.SelectedIndex = 0
    })

    $window.FindName('BtnDeselectAll').Add_Click({
        foreach ($chk in $checkboxes.Values) { $chk.IsChecked = $false }
        $cboPreset.SelectedIndex = 0
    })

    $window.FindName('BtnExport').Add_Click({
        # Filet de securite : si la case est cochee via "Tout cocher" sans
        # passer par son gestionnaire de clic, le dossier n'a pas ete choisi.
        $chkRef = $checkboxes['ImagesRef']
        if ($chkRef.IsChecked -eq $true -and [string]::IsNullOrWhiteSpace([string]$chkRef.Tag)) {
            if (-not (Select-RefImagesFolder -Checkbox $chkRef)) { $chkRef.IsChecked = $false }
        }

        $sel = [System.Collections.Generic.List[string]]::new()
        foreach ($name in $checkboxes.Keys) {
            if ($checkboxes[$name].IsChecked -eq $true) { $sel.Add($name) }
        }
        if ($sel.Count -eq 0) {
            Show-ToolkitMessage -Text $script:T.EH_NoColumn -Title $script:T.EH_NoColumnTitle -Icon Warning -Owner $window | Out-Null
            return
        }
        $fmt = [pscustomobject]@{ Html = [bool]$chkFmt.Html.IsChecked; Xlsx = [bool]$chkFmt.Xlsx.IsChecked; Csv = [bool]$chkFmt.Csv.IsChecked }
        if (-not ($fmt.Html -or $fmt.Xlsx -or $fmt.Csv)) {
            Show-ToolkitMessage -Text $script:T.RF_NoneChecked -Icon Warning -Owner $window | Out-Null
            return
        }
        # Le choix devient le format par defaut (parametres) : fenetre principale seulement
        if (Get-Command Set-ToolkitReportFormats -ErrorAction SilentlyContinue) {
            Set-ToolkitReportFormats -Html $fmt.Html -Xlsx $fmt.Xlsx -Csv $fmt.Csv
        }
        $rppRaw = $window.FindName('CboRowsPerPage').SelectedItem.Content
        $rpp    = if ($rppRaw -eq $script:T.EH_RppUnlimited) { 0 } else { [int]$rppRaw }
        $presetTag = $cboPreset.SelectedItem.Tag
        $window.Tag = @{
            Columns = [string[]]$sel; RowsPerPage = $rpp; RefImagesFolder = [string]$chkRef.Tag
            PresetId = if ($presetTag) { $presetTag.Id } else { '' }
            Formats  = $fmt
        }
        $window.DialogResult = $true
    })

    if ($window.ShowDialog() -eq $true) { return $window.Tag }
    return $null
}


function ConvertTo-InventoryBaseRows {
    <#
    .SYNOPSIS
        Pure : lignes de base de l'inventaire (une par camera ACTIVE d'un boitier ACTIF),
        avec les MEMES noms de champs que Get-VmsCameraReport. Le reste de l'inventaire
        (colonnes, flux, retention, images, Excel) les utilise sans changement.
    .PARAMETER Hardware
        @{ Id; Name; Enabled; Model; Address; UserName; DriverPath; RecorderName }
    .PARAMETER Cameras
        @{ Id; Name; Enabled; ParentItemPath ou HardwareId }
    .PARAMETER Settings
        @{ <Id boitier en minuscules> = @{ Mac; Firmware; Password } } (absent = inconnu)
    .PARAMETER DriverGroups
        @{ <chemin du pilote en minuscules> = <fabricant (GroupName)> }
    #>
    param(
        [AllowNull()] [object[]]$Hardware,
        [AllowNull()] [object[]]$Cameras,
        [hashtable]$Settings = @{},
        [hashtable]$DriverGroups = @{},
        [string]$NoPassword = 'NotIncluded'
    )
    $hwById = @{}; $hwByPath = @{}
    foreach ($h in @($Hardware | Where-Object { $_ -and $_.Id })) {
        if ($null -ne $h.Enabled -and -not [bool]$h.Enabled) { continue }
        $hwById["$($h.Id)".ToLowerInvariant()] = $h
        if ($h.PSObject.Properties['Path'] -and $h.Path) { $hwByPath["$($h.Path)".ToLowerInvariant()] = $h }
    }
    $rows = foreach ($c in @($Cameras | Where-Object { $_ })) {
        if ($null -ne $c.Enabled -and -not [bool]$c.Enabled) { continue }
        $h = $null
        if ($c.PSObject.Properties['HardwareId'] -and $c.HardwareId) { $h = $hwById["$($c.HardwareId)".ToLowerInvariant()] }
        if (-not $h -and $c.PSObject.Properties['ParentItemPath'] -and $c.ParentItemPath) {
            $h = $hwByPath["$($c.ParentItemPath)".ToLowerInvariant()]
        }
        if (-not $h) { continue }   # boitier desactive (ou inconnu) : comme Get-VmsCameraReport
        $hid = "$($h.Id)".ToLowerInvariant()
        $set = if ($Settings.ContainsKey($hid)) { $Settings[$hid] } else { $null }
        $drv = "$($h.DriverPath)".ToLowerInvariant()
        [pscustomobject]@{
            Name         = "$($c.Name)"
            Id           = "$($c.Id)"
            Model        = "$($h.Model)"
            Address      = "$($h.Address)"
            Username     = "$($h.UserName)"
            Password     = if ($set -and $null -ne $set.Password) { "$($set.Password)" } else { $NoPassword }
            MAC          = if ($set -and $set.Mac) { ConvertTo-InventoryMacText "$($set.Mac)" } else { '' }
            Firmware     = if ($set) { "$($set.Firmware)" } else { '' }
            DriverFamily = if ($drv -and $DriverGroups.ContainsKey($drv)) { "$($DriverGroups[$drv])" } else { '' }
            RecorderName = "$($h.RecorderName)"
            HardwareName = "$($h.Name)"
            HardwareId   = "$($h.Id)"
        }
    }
    # Ordre du rapport d'origine : serveur, boitier, camera
    @($rows | Sort-Object RecorderName, HardwareName, Name)
}

function ConvertTo-InventoryMacText {
    # Pure : "00408CFA1234" ou "00-40-8c-fa-12-34" -> "00:40:8C:FA:12:34" (inchange si autre format)
    param([string]$Value)
    $hex = ("$Value" -replace '[^0-9A-Fa-f]', '').ToUpperInvariant()
    if ($hex.Length -ne 12) { return "$Value".Trim() }
    return (($hex -split '(..)' | Where-Object { $_ }) -join ':')
}

function Get-InventoryHardwareSettingValue {
    <#
    .SYNOPSIS
        Pure : valeur d'un reglage du boitier (Get-HardwareSetting) par son nom, avec des
        noms de repli (selon le pilote / la version du module). '' si absent.
    #>
    param([AllowNull()] $Settings, [Parameter(Mandatory)] [string[]]$Names)
    if ($null -eq $Settings) { return '' }
    foreach ($n in $Names) {
        $v = $null
        if ($Settings -is [System.Collections.IDictionary]) { if ($Settings.Contains($n)) { $v = $Settings[$n] } }
        elseif ($Settings.PSObject.Properties[$n]) { $v = $Settings.$n }
        if ($null -ne $v -and "$v".Trim()) { return "$v".Trim() }
    }
    return ''
}

function Get-ToolkitInventoryBase {
    <#
    .SYNOPSIS
        Collecte RAPIDE des colonnes de base de l'inventaire (nom, fabricant, modele, IP,
        MAC, firmware, serveur, utilisateur, mot de passe), a la place de Get-VmsCameraReport.
    .DESCRIPTION
        Get-VmsCameraReport chargeait TOUTE la configuration des serveurs et lisait les flux
        camera par camera (4 min pour 439 cameras sur site, v5.5.0). Ici :
          - cameras actives (Get-VmsCamera) et boitiers de chaque serveur (Get-VmsHardware) ;
          - fabricant : table des pilotes, une lecture par serveur ;
          - MAC / firmware / mot de passe : un appel par boitier, plusieurs a la fois, et
            seulement si une de ces colonnes est demandee.
        Une erreur globale remonte a l'appelant, qui revient alors a Get-VmsCameraReport.
    #>
    param(
        [Parameter(Mandatory)] [scriptblock]$Log,
        [scriptblock]$Cancel = { $false },
        [bool]$NeedSettings = $true,
        [bool]$IncludePassword = $false,
        [int]$Parallelism = 4,
        [AllowEmptyCollection()] [object[]]$Cameras = $null
    )
    if ($null -eq $Cameras) { $Cameras = @(Get-VmsCamera -ErrorAction Stop) }
    $hwList = [System.Collections.Generic.List[object]]::new()
    $driverGroups = @{}
    foreach ($rs in @(Get-VmsRecordingServer -ErrorAction Stop)) {
        if (& $Cancel) { return @() }
        foreach ($d in @($rs.HardwareDriverFolder.HardwareDrivers)) {
            if ($d -and $d.Path) { $driverGroups["$($d.Path)".ToLowerInvariant()] = "$($d.GroupName)" }
        }
        foreach ($hw in @(Get-VmsHardware -RecordingServer $rs -ErrorAction Stop)) {
            $hwList.Add([pscustomobject]@{
                Id = "$($hw.Id)"; Path = "$($hw.Path)"; Name = "$($hw.Name)"
                Enabled = if ($null -ne $hw.Enabled) { [bool]$hw.Enabled } else { $true }
                Model = "$($hw.Model)"; Address = "$($hw.Address)"; UserName = "$($hw.UserName)"
                DriverPath = "$($hw.HardwareDriverPath)"; RecorderName = "$($rs.Name)"
            })
        }
    }

    $settings = @{}
    $enabledHw = @($hwList | Where-Object { $_.Enabled })
    if (($NeedSettings -or $IncludePassword) -and $enabledHw.Count -gt 0) {
        # Bloc AUTONOME (pool de runspaces) : voir src/Core/ParallelRunner.ps1
        $work = {
            param($Item, $Shared)
            $hw = Get-VmsHardware -Id $Item -ErrorAction Stop
            $o = @{ Settings = $null; Password = $null; PasswordError = $null }
            if ($Shared.NeedSettings) { $o.Settings = Get-HardwareSetting -Hardware $hw -ErrorAction Stop }
            if ($Shared.IncludePassword) {
                try { $o.Password = "$(Get-VmsHardwarePassword -Hardware $hw -ErrorAction Stop)" }
                catch { $o.PasswordError = $_.Exception.Message }
            }
            $o
        }
        $total = $enabledHw.Count
        $stats = @{ Failed = 0; PasswordDenied = 0 }
        $onResult = {
            param($r)
            $hid = "$($r.Item)".ToLowerInvariant()
            if ($r.Error) {
                $stats.Failed++
                Write-ActivityLog ("Inventaire : reglages du boitier {0} indisponibles : {1}" -f $r.Item, $r.Error) -Level 'DEBUG'
                return
            }
            $res = $r.Result
            if ($res -is [array]) { $res = $res | Where-Object { $_ -is [System.Collections.IDictionary] } | Select-Object -Last 1 }
            if (-not $res) { return }
            if ($res.PasswordError) { $stats.PasswordDenied++ }
            $settings[$hid] = @{
                Mac      = Get-InventoryHardwareSettingValue -Settings $res.Settings -Names 'MacAddress', 'MACAddress', 'Mac'
                Firmware = Get-InventoryHardwareSettingValue -Settings $res.Settings -Names 'FirmwareVersion', 'Firmware', 'FirmwareRevision'
                Password = $res.Password
            }
        }
        $onProgress = {
            param($done, $count)
            if (Test-ToolkitProgressStep -Done $done -Total $count) {
                Write-ToolkitItemProgress ($script:T.EH_LogHwProgress -f $done, $count) -Log $Log
            }
        }
        $shared = @{ NeedSettings = [bool]$NeedSettings; IncludePassword = [bool]$IncludePassword }
        $null = Invoke-ToolkitParallel -InputObject @($enabledHw | ForEach-Object { $_.Id }) -ScriptBlock $work `
            -Arguments $shared -ThrottleLimit $Parallelism -Modules (Get-ToolkitParallelModulePath) `
            -Cancel $Cancel -OnResult $onResult -OnProgress $onProgress -Name 'Inventaire boitiers'
        & $Log ($script:T.EH_LogHwDone -f ($total - $stats.Failed), $total)
        if ($stats.Failed -gt 0) { & $Log ("AVERTISSEMENT: " + ($script:T.EH_LogHwFailed -f $stats.Failed)) }
        if ($stats.PasswordDenied -gt 0) { & $Log ("AVERTISSEMENT: " + ($script:T.EH_LogPwdDenied -f $stats.PasswordDenied)) }
    }
    $noPwd = if ($IncludePassword) { '' } else { 'NotIncluded' }
    return (ConvertTo-InventoryBaseRows -Hardware $hwList.ToArray() -Cameras $Cameras -Settings $settings `
        -DriverGroups $driverGroups -NoPassword $noPwd)
}

function Export-HardwareReport {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [hashtable]$Config,
        [Parameter(Mandatory)] [scriptblock]$Log,
        [Parameter()] [scriptblock]$Cancel = { $false },
        [Parameter()] [scriptblock]$ReportProgress = {}
    )

    function Get-StreamSetting {
        param($stream, [string]$key)
        if ($stream -and $stream.Settings -and $stream.Settings[$key]) { return $stream.Settings[$key] }
        return 'N/A'
    }

    # Valeurs des colonnes d'une camera — SOURCE UNIQUE partagee entre le chemin
    # ImportExcel et le chemin COM (evite toute divergence entre les deux exports).
    function Get-CameraRowValues {
        param($cam, [hashtable]$StreamLookup, [hashtable]$RetentionLookup, [bool]$IncludePassword, [string]$Key)
        $ip = if ($cam.Address -match '([0-9]{1,3}(?:\.[0-9]{1,3}){3})') { $Matches[1] } else { $cam.Address }
        # Recherche par Id (Guid) : deux cameras homonymes ne se melangent pas
        $key        = if ($Key) { $Key } else { Get-CameraKey $cam }
        $si         = $StreamLookup[$key]
        $recStream  = if ($si) { $si.Rec  } else { $null }
        $liveStream = if ($si) { $si.Live } else { $null }
        $extraCount = if ($si) { $si.Extra } else { 0 }
        # Meme flux physique pour enregistrement et live => on n'affiche pas deux fois
        # les memes valeurs (les colonnes live restent vides).
        $sameStream = $recStream -and $liveStream -and
                      ($recStream.StreamReferenceId -eq $liveStream.StreamReferenceId)
        $ret        = if ($RetentionLookup.ContainsKey($key)) { $RetentionLookup[$key] } else { 'N/A' }
        @{
            'Nom'             = $cam.Name
            'Fabricant'       = $cam.DriverFamily
            'Modele'          = $cam.Model
            'IP'              = $ip
            'MAC'             = $cam.MAC
            'Firmware'        = $cam.Firmware
            'ServeurRec'      = $cam.RecorderName
            'Utilisateur'     = $cam.Username
            'MotDePasse'      = if ($IncludePassword) { $cam.Password } else { '' }
            'CodecEnreg'      = Get-StreamSetting $recStream 'Codec'
            'ResolutionEnreg' = Get-StreamSetting $recStream 'Resolution'
            'FPSEnreg'        = Get-StreamSetting $recStream 'FPS'
            'CodecLive'       = if ($sameStream) { '' } else { Get-StreamSetting $liveStream 'Codec' }
            'ResolutionLive'  = if ($sameStream) { '' } else { Get-StreamSetting $liveStream 'Resolution' }
            'FPSLive'         = if ($sameStream) { '' } else { Get-StreamSetting $liveStream 'FPS' }
            'FluxSupp'        = if ($extraCount -gt 0) { $script:T.XL_ExtraFlux -f $extraCount } else { '' }
            'Retention'       = $ret
        }
    }

    $exportConfig = Invoke-ToolkitUiRequest -Command 'Show-ExportColumnSelector' -Arguments @{
        AppRoot = "$($Config.appRoot)"; SelectedPresetId = "$($Config.lastExportPreset)"; Formats = (Get-ToolkitReportFormats -Config $Config) }
    if ($null -eq $exportConfig) {
        & $Log $script:T.EH_Cancelled
        return
    }
    # Memorise le prereglage choisi pour le prochain export
    if ($Config.onPresetUsed) { & $Config.onPresetUsed $exportConfig.PresetId }
    $selectedColumns = $exportConfig.Columns
    $rowsPerPage     = [int]$exportConfig.RowsPerPage

    $includePassword    = $selectedColumns -contains 'MotDePasse'
    $includeSnapshots   = $selectedColumns -contains 'Snapshot'
    $includeSnapshotsJ7 = $selectedColumns -contains 'SnapshotJ7'
    $includeRefImages   = $selectedColumns -contains 'ImagesRef'
    $refImagesFolder    = $exportConfig.RefImagesFolder
    $needStreams       = ($selectedColumns | Where-Object {
        $_ -in 'CodecEnreg','ResolutionEnreg','FPSEnreg','CodecLive','ResolutionLive','FPSLive','FluxSupp'
    }).Count -gt 0
    $needRetention    = $selectedColumns -contains 'Retention'

    # Definition des colonnes dans l'ordre canonique
    $allColumnDefs = @(
        @{ Name = 'Nom';             Group = 'base';   Header = $script:T.XL_Nom }
        @{ Name = 'Fabricant';       Group = 'base';   Header = $script:T.XL_Fabricant }
        @{ Name = 'Modele';          Group = 'base';   Header = $script:T.XL_Modele }
        @{ Name = 'IP';              Group = 'base';   Header = $script:T.XL_IP }
        @{ Name = 'MAC';             Group = 'base';   Header = $script:T.XL_MAC }
        @{ Name = 'Firmware';        Group = 'base';   Header = $script:T.XL_Firmware }
        @{ Name = 'ServeurRec';      Group = 'base';   Header = $script:T.XL_ServeurRec }
        @{ Name = 'Utilisateur';     Group = 'base';   Header = $script:T.XL_Utilisateur }
        @{ Name = 'MotDePasse';      Group = 'base';   Header = $script:T.XL_MotDePasse }
        @{ Name = 'CodecEnreg';      Group = 'stream'; Header = $script:T.XL_CodecEnreg }
        @{ Name = 'ResolutionEnreg'; Group = 'stream'; Header = $script:T.XL_ResEnreg }
        @{ Name = 'FPSEnreg';        Group = 'stream'; Header = $script:T.XL_FpsEnreg }
        @{ Name = 'CodecLive';       Group = 'stream'; Header = $script:T.XL_CodecLive }
        @{ Name = 'ResolutionLive';  Group = 'stream'; Header = $script:T.XL_ResLive }
        @{ Name = 'FPSLive';         Group = 'stream'; Header = $script:T.XL_FpsLive }
        @{ Name = 'FluxSupp';        Group = 'stream'; Header = $script:T.XL_FluxSupp }
        @{ Name = 'Retention';    Group = 'ret';  Header = $script:T.XL_Retention }
        @{ Name = 'ImagesRef';   Group = 'snap'; Header = $script:T.XL_ImagesRef }
        @{ Name = 'SnapshotJ7';  Group = 'snap'; Header = $script:T.XL_SnapshotJ7 }
        @{ Name = 'Snapshot';    Group = 'snap'; Header = $script:T.XL_Snapshot }
    )

    $activeColumns = @($allColumnDefs | Where-Object { $selectedColumns -contains $_.Name })

    $snapColIndex   = 0
    $snapJ7ColIndex = 0
    $refImgColIndex = 0
    for ($i = 0; $i -lt $activeColumns.Count; $i++) {
        if ($activeColumns[$i].Name -eq 'Snapshot')   { $snapColIndex   = $i + 1 }
        if ($activeColumns[$i].Name -eq 'SnapshotJ7') { $snapJ7ColIndex = $i + 1 }
        if ($activeColumns[$i].Name -eq 'ImagesRef')  { $refImgColIndex = $i + 1 }
    }

    # Mesure des etapes (journal DEBUG) : collecte, flux, lecture, captures, Excel
    $clockTotal = [System.Diagnostics.Stopwatch]::StartNew()
    $parallelism = Get-ToolkitParallelism -Config $Config

    & $Log $script:T.EH_LogGenerating
    # NB : -IncludeSnapshots / -IncludeRetentionInfo de Get-VmsCameraReport ne sont pas
    # utilises : leurs captures sont redimensionnees (300 px, une camera a la fois) et
    # leurs dates de retention etaient parfois vides avant la version 25.2.61.
    # Cameras actives : base de la collecte rapide, des flux, de la retention et des images
    & $Log $script:T.EH_LogLoadCams
    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    $vmsCameras = @(Get-VmsCamera)
    Write-ToolkitPhaseDuration -Action 'Inventaire' -Phase 'Get-VmsCamera' -Stopwatch $clock -Count $vmsCameras.Count

    # Colonnes de base : collecte rapide (v5.5.1). Get-VmsCameraReport (4 min sur 439
    # cameras, sans progression) ne sert plus qu'en secours si elle echoue entierement.
    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    $camReport = $null
    try {
        $needSettings = ($selectedColumns -contains 'MAC') -or ($selectedColumns -contains 'Firmware')
        $camReport = @(Get-ToolkitInventoryBase -Log $Log -Cancel $Cancel -NeedSettings $needSettings `
            -IncludePassword $includePassword -Parallelism $parallelism -Cameras $vmsCameras)
        Write-ToolkitPhaseDuration -Action 'Inventaire' -Phase 'Collecte rapide' -Stopwatch $clock -Count $camReport.Count
    }
    catch {
        Write-ToolkitErrorLog $_ -Context 'Inventaire / collecte rapide' -Level 'WARN'
        & $Log ("AVERTISSEMENT: " + $script:T.EH_LogSlowFallback)
        $camReport = $null
    }
    if ($null -eq $camReport) {
        $clock = [System.Diagnostics.Stopwatch]::StartNew()
        if ($includePassword) {
            $camReport = @(Get-VmsCameraReport -IncludePlainTextPassword)
        } else {
            $camReport = @(Get-VmsCameraReport)
        }
        Write-ToolkitPhaseDuration -Action 'Inventaire' -Phase 'Get-VmsCameraReport' -Stopwatch $clock -Count $camReport.Count
    }
    if (& $Cancel) { & $Log $script:T.EH_Cancelled; return }
    $total = $camReport.Count
    & $Log ($script:T.EH_LogFound -f $total)
    # Index par Id (Guid) et non par nom : sur un site multi-serveurs, deux cameras
    # peuvent porter le meme nom (l'une ecrasait l'autre).
    $camResolver  = New-CameraKeyResolver -Cameras $vmsCameras
    $vmsCamById   = $camResolver.ById
    $vmsCamByPath = @{}
    foreach ($c in $vmsCameras) { $vmsCamByPath[$c.Path] = Get-CameraKey $c }

    $streamLookup = @{}
    if ($needStreams) {
        & $Log $script:T.EH_LogStreams
        $clock = [System.Diagnostics.Stopwatch]::StartNew()
        try {
            $allStreams = @(Get-ToolkitCameraStream -Cameras $vmsCameras -Parallelism $parallelism -Cancel $Cancel)

            # Regroupe d'abord TOUS les flux par camera, puis identifie enregistre/live
            # de maniere INDEPENDANTE via les drapeaux de configuration reels — un meme
            # flux peut etre a la fois enregistre ET live par defaut (cas le plus courant).
            # L'ancien if/elseif classait un tel flux uniquement en "enregistre" et
            # laissait le live vide.
            $streamsByCam = @{}
            foreach ($s in $allStreams) {
                $name = Get-CameraKey $s.Camera
                if (-not $streamsByCam.ContainsKey($name)) {
                    $streamsByCam[$name] = [System.Collections.Generic.List[object]]::new()
                }
                $streamsByCam[$name].Add($s)
            }

            foreach ($name in $streamsByCam.Keys) {
                $streams = $streamsByCam[$name]

                # Flux enregistre : on ne considere QUE les flux dont le booleen Recorded
                # est vrai (signal sans ambiguite). En multi-track, on prefere la piste
                # primaire ; le nom de piste est expose selon les versions sur
                # RecordingTrackName ou RecordingTrack, on teste les deux.
                $recorded = @($streams | Where-Object { $_.Recorded })
                $rec = $recorded | Where-Object {
                    $_.RecordingTrackName -eq 'Primary' -or $_.RecordingTrack -eq 'Primary'
                } | Select-Object -First 1
                if (-not $rec) { $rec = $recorded | Select-Object -First 1 }

                # Flux live : celui marque "LiveDefault" (peut etre le meme objet que $rec)
                $live = $streams | Where-Object { $_.LiveDefault } | Select-Object -First 1

                # Flux supplementaires : tous ceux qui ne sont ni l'enregistre ni le live retenus
                $keepIds = @()
                if ($rec)  { $keepIds += $rec.StreamReferenceId }
                if ($live) { $keepIds += $live.StreamReferenceId }
                $extra = @($streams | Where-Object { $_.StreamReferenceId -notin $keepIds }).Count

                $streamLookup[$name] = @{ Rec = $rec; Live = $live; Extra = $extra }
            }

            & $Log ($script:T.EH_LogStreamsOk -f $allStreams.Count, $streamLookup.Count)
        }
        catch { & $Log ($script:T.EH_LogStreamsErr -f $_) }
        Write-ToolkitPhaseDuration -Action 'Inventaire' -Phase 'flux' -Stopwatch $clock -Count $streamLookup.Count
    }

    $retentionLookup = @{}
    if ($needRetention) {
        & $Log $script:T.EH_LogPlayback
        $clock = [System.Diagnostics.Stopwatch]::StartNew()
        try {
            $playbackData = @(Get-ToolkitPlaybackInfo -Cameras $vmsCameras -Log $Log)
            foreach ($pb in $playbackData) {
                $name = $vmsCamByPath[$pb.Path]
                if ($name) {
                    if ($pb.Begin -and $pb.End) {
                        $days = [int]($pb.End - $pb.Begin).TotalDays
                        $retentionLookup[$name] = "$days j"
                    }
                    else { $retentionLookup[$name] = $script:T.XL_Aucun }
                }
            }
            & $Log ($script:T.EH_LogPlaybackOk -f $retentionLookup.Count)
        }
        catch { & $Log ($script:T.EH_LogPlaybackErr -f $_) }
        Write-ToolkitPhaseDuration -Action 'Inventaire' -Phase 'lecture (retention)' -Stopwatch $clock -Count $retentionLookup.Count
    }

    # Dossier temporaire DEDIE a cet export (images + fichiers du sous-processus Excel,
    # qui peuvent contenir les mots de passe des cameras) : supprime dans le finally.
    $clockExcel  = $null
    $workDir     = New-ToolkitTempFolder
    $snapPaths   = @{}
    $snapJ7Paths = @{}
    $refImgPaths = @{}
    try {
        # Capture une image par camera dans $Folder et remplit $Paths (Id -> fichier).
        # (Table passee en parametre plutot que retournee : une sortie parasite d'un appel
        # ne peut pas la corrompre.)
        # Ignore les cameras desactivees (et hors ligne pour le live), applique un delai par
        # camera, saute les serveurs d'enregistrement qui ne repondent plus, verifie
        # l'annulation entre chaque resultat et fait avancer la barre de progression.
        # Les captures se font a plusieurs en meme temps (Invoke-ToolkitParallel) ; le suivi
        # des serveurs lents est mis a jour ICI, au fil des resultats, et consulte par les
        # captures encore en attente.
        $captureAll = {
            param([string]$Folder, [nullable[datetime]]$At, [hashtable]$Paths)
            New-Item -Path $Folder -ItemType Directory -Force | Out-Null
            $live       = -not $At
            $stateById  = if ($live) { Get-CameraStateMap } else { $null }
            $timeoutPrm = Get-SnapshotTimeoutParameter -Parameters (Get-Command Get-Snapshot -ErrorAction SilentlyContinue).Parameters
            $tracker    = New-SnapshotRecorderTracker
            $snapTotal  = $camReport.Count
            $snapCount  = @{ Done = 0; Recv = 0 }
            $snapClock  = [System.Diagnostics.Stopwatch]::StartNew()

            # 1. Tri sans serveur : cameras ignorees / a capturer
            $work = [System.Collections.Generic.List[object]]::new()
            foreach ($cam in $camReport) {
                $key       = Resolve-CameraKey -Resolver $camResolver -Camera $cam
                $vmsCamera = $vmsCamById[$key]
                # Get-VmsCamera ne renvoie que les cameras actives : absente = desactivee
                $skip = if (-not $vmsCamera) { 'Disabled' } else { Get-SnapshotSkipReason -Camera $vmsCamera -StateById $stateById -SkipOffline:$live }
                if ($skip) {
                    $snapCount.Done++
                    $why = if ($skip -eq 'Offline') { $script:T.SNAP_Offline } else { $script:T.SNAP_Disabled }
                    & $Log ($script:T.SNAP_LogSkipped -f $cam.Name, $why)
                    continue
                }
                $work.Add(@{
                    Camera   = $vmsCamera
                    Name     = "$($cam.Name)"
                    Key      = $key
                    Recorder = "$($cam.RecorderName)"
                    FilePath = (Join-Path $Folder (Get-CameraFileName -Name $cam.Name -Id $key))
                })
            }
            & $ReportProgress $snapCount.Done $snapTotal

            # 2. Captures en parallele
            $snap = @{ Quality = $quality }
            if ($live) { $snap['Behavior'] = 'GetEnd' } else { $snap['Behavior'] = 'GetNearest'; $snap['Timestamp'] = $At }
            foreach ($k in $timeoutPrm.Keys) { $snap[$k] = $timeoutPrm[$k] }
            $shared = @{ Mode = 'Bytes'; Folder = $Folder; Snap = $snap; Tracker = $tracker }

            $onResult = {
                param($r)
                $it     = $r.Item
                $status = Get-SnapshotResultStatus $r
                $snapCount.Done++
                switch ($status) {
                    'Ok' {
                        $Paths[$it.Key] = $it.FilePath
                        $snapCount.Recv++
                        # Ligne de progression qui se met a jour : on voit l'action avancer sans noyer le journal
                        Write-ToolkitItemProgress ($script:T.EH_LogSnapOk -f $snapCount.Recv, $snapTotal, $it.Name) -Log $Log
                    }
                    'Recorder' { & $Log ($script:T.SNAP_LogSkipped -f $it.Name, $script:T.SNAP_RecorderDown) }
                    'Empty'    { & $Log ($script:T.EH_LogSnapEmpty -f $it.Name) }
                    default    { & $Log ($script:T.EH_LogSnapErr -f $it.Name, $r.Error) }
                }
                if ($status -ne 'Recorder' -and
                    (Add-SnapshotRecorderResult -Tracker $tracker -Recorder $it.Recorder -ElapsedSeconds $r.Seconds -Success ($status -eq 'Ok'))) {
                    & $Log ($script:T.SNAP_LogRecorderDown -f $it.Recorder, $tracker.MaxSlow)
                }
                & $ReportProgress $snapCount.Done $snapTotal
            }
            $onProgress = {
                param($done, $count)
                if (Test-ToolkitProgressStep -Done $done -Total $count) {
                    Write-ToolkitItemProgress ($script:T.PAR_LogProgress -f $done, $count, [int](100 * $done / [Math]::Max(1, $count))) -Log $Log
                }
            }
            $results = @(Invoke-ToolkitParallel -InputObject $work.ToArray() -ScriptBlock (Get-SnapshotWorkScript) -Arguments $shared `
                -ThrottleLimit $parallelism -Modules (Get-ToolkitParallelModulePath) `
                -Cancel $Cancel -OnResult $onResult -OnProgress $onProgress -Name 'Captures inventaire')
            if ((& $Cancel) -and $results.Count -lt $work.Count) {
                & $Log ($script:T.EH_LogSnapCancelled -f $snapCount.Done, $snapTotal)
            }
            & $Log ($script:T.EH_LogSnapsDone -f $Paths.Count, $snapTotal)
            Write-ToolkitPhaseDuration -Action 'Inventaire' -Phase ("captures " + $(if ($live) { 'live' } else { 'J-7' })) -Stopwatch $snapClock -Count $results.Count
        }

        $quality = $Config.snapshotQuality
        if ($includeSnapshots) {
            & $Log $script:T.EH_LogSnaps
            & $captureAll (Join-Path $workDir 'live') $null $snapPaths | Out-Null
        }

        if ($includeSnapshotsJ7 -and -not (& $Cancel)) {
            $j7Time = [datetime]::Now.AddDays(-7)
            & $Log ($script:T.EH_LogSnapsJ7 -f $j7Time.ToString('dd/MM/yyyy HH:mm'))
            & $captureAll (Join-Path $workDir 'j7') $j7Time $snapJ7Paths | Out-Null
        }

        if ($includeRefImages -and $refImagesFolder -and (Test-Path $refImagesFolder)) {
            & $Log ($script:T.EH_LogRefImages -f $refImagesFolder)
            $refExtensions = @('.jpg', '.jpeg', '.png', '.bmp', '.gif')
            $refFiles = @(Get-ChildItem -Path $refImagesFolder -File -ErrorAction SilentlyContinue |
                Where-Object { $refExtensions -contains $_.Extension.ToLowerInvariant() })
            $refTotal = $camReport.Count
            foreach ($cam in $camReport) {
                if (& $Cancel) { break }
                $key      = Resolve-CameraKey -Resolver $camResolver -Camera $cam
                $safeName = ConvertTo-SafeFileName $cam.Name
                $withId   = [System.IO.Path]::GetFileNameWithoutExtension((Get-CameraFileName -Name $cam.Name -Id $key))
                # 1. "Nom_<id court>..." (captures de cet outil, sans ambiguite entre homonymes)
                # 2. sinon "NomCamera.ext" ou "NomCamera_<suffixe>.ext" (anciens fichiers)
                $match = $refFiles | Where-Object {
                    $_.BaseName -eq $withId -or $_.BaseName.StartsWith("${withId}_", [System.StringComparison]::OrdinalIgnoreCase)
                } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
                if (-not $match) {
                    $match = $refFiles | Where-Object {
                        $_.BaseName -eq $safeName -or $_.BaseName.StartsWith("${safeName}_", [System.StringComparison]::OrdinalIgnoreCase)
                    } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
                }
                if ($match) {
                    $refImgPaths[$key] = $match.FullName
                    Write-ActivityLog ($script:T.EH_LogSnapOk -f $refImgPaths.Count, $refTotal, $cam.Name) -Level 'DEBUG'
                } else {
                    & $Log ($script:T.EH_LogRefImgMissing -f $cam.Name)
                }
            }
            & $Log ($script:T.EH_LogRefImagesDone -f $refImgPaths.Count, $refTotal)
        }

        $clockExcel = [System.Diagnostics.Stopwatch]::StartNew()
        $xlsxPath = New-OutputFilePath -Directory $Config.outputDirectory `
            -FileName $script:T.XL_FileName -Timestamp:([bool]$Config.timestampFiles)

        # Couleurs des groupes de colonnes — partagees entre le chemin COM et ImportExcel
        # Format COM : BGR (0xBBGGRR) — extrait en RGB pour System.Drawing / EPPlus
        $groupColors = @{
            'base'   = @{ Bg = 0x44413D; Fg = 0xF4D6CD }
            'stream' = @{ Bg = 0x1D3557; Fg = 0xA8DADC }
            'ret'    = @{ Bg = 0x1B4332; Fg = 0xA6E3A1 }
            'snap'   = @{ Bg = 0x2D2B55; Fg = 0xCBA6F7 }
        }

        function Get-ImportExcelModule {
            # Module already imported in this session (e.g. loaded from Dependencies/ at startup)
            if (Get-Module -Name ImportExcel) {
                return $true
            }

            if (Get-Module -ListAvailable -Name ImportExcel) {
                try {
                    Import-Module ImportExcel -Force -ErrorAction Stop
                    return $true
                }
                catch { Write-ActivityLog "Import de ImportExcel impossible : $($_.Exception.Message)" -Level 'DEBUG' }
            }

            # ImportExcel est embarque dans le projet et charge au demarrage : jamais de
            # telechargement depuis Internet en pleine action.
            return $false
        }

        # Valeurs de chaque camera, calculees une fois : Excel (ImportExcel) et CSV de secours
        $camValues = [System.Collections.Generic.List[pscustomobject]]::new()
        foreach ($cam in $camReport) {
            $epRow  = [ordered]@{}
            $key    = Resolve-CameraKey -Resolver $camResolver -Camera $cam
            $values = Get-CameraRowValues $cam $streamLookup $retentionLookup $includePassword $key
            foreach ($col in $activeColumns) {
                $v = $values[$col.Name]
                $epRow[$col.Name] = if ($null -ne $v) { $v } else { '' }
            }
            $epRow['__Snap']   = if ($snapColIndex   -gt 0 -and $snapPaths.ContainsKey($key))   { $snapPaths[$key]   } else { '' }
            $epRow['__SnapJ7'] = if ($snapJ7ColIndex -gt 0 -and $snapJ7Paths.ContainsKey($key)) { $snapJ7Paths[$key] } else { '' }
            $epRow['__RefImg'] = if ($refImgColIndex -gt 0 -and $refImgPaths.ContainsKey($key)) { $refImgPaths[$key] } else { '' }
            $camValues.Add([pscustomobject]$epRow)
        }
        # En-tetes uniques (Export-Excel refuse deux colonnes du meme nom)
        $uniqueHeaders = @(Get-ToolkitUniqueHeader -Header @($activeColumns | ForEach-Object { $_.Header }))
        for ($i = 0; $i -lt $activeColumns.Count; $i++) { $activeColumns[$i].Header = $uniqueHeaders[$i] }

        if ($activeColumns.Count -eq 0) {
            & $Log $script:T.EH_LogNoExcelNoData
            return   # le dossier temporaire est supprime par le finally
        }

        $xlsxOk    = $false
        $xlsxError = ''
        # Formats choisis (Parametres) : HTML livrable par defaut, Excel / CSV en option
        $formats = Get-ToolkitReportFormats -Config $Config
        # Choix fait dans la fenetre des colonnes : prioritaire sur les parametres
        if ($exportConfig.Formats) { $formats = $exportConfig.Formats }

        # Tenter Excel COM — echec silencieux, on bascule sur ImportExcel si absent
        $excel = $null
        if ($formats.Xlsx) {
        try { $excel = New-Object -ComObject Excel.Application -ErrorAction Stop }
        catch { & $Log $script:T.EH_LogNoExcel }

        # ---------------------------------------------------------------
        # CHEMIN IMPORTEXCEL (pas d'Excel sur le poste). Tout est fait dans un
        # powershell.exe separe : Export-Excel dans le processus de l'outil
        # (WPF + MilestonePSTools) provoque des erreurs internes d'EPPlus.
        # ---------------------------------------------------------------
        if (-not $excel) {
            if (-not (Get-ImportExcelModule)) {
                $xlsxError = $script:T.EH_XlsxNoModule
            }
            else {
                & $Log $script:T.EH_LogExcelFallback
                & $Log $script:T.EH_LogSubproc
                $spPayload = [ordered]@{
                    XlsxPath    = $xlsxPath
                    # Manifeste et non dossier : voir Get-ToolkitImportExcelPath (TableExport.ps1)
                    ImExPath    = Get-ToolkitImportExcelPath
                    SheetBase   = $script:T.XL_SheetName
                    RowsPerPage = $rowsPerPage
                    SnapCol     = $snapColIndex
                    SnapJ7Col   = $snapJ7ColIndex
                    RefImgCol   = $refImgColIndex
                    GroupColors = @{
                        base   = @{ Bg = $groupColors.base.Bg;   Fg = $groupColors.base.Fg }
                        stream = @{ Bg = $groupColors.stream.Bg; Fg = $groupColors.stream.Fg }
                        ret    = @{ Bg = $groupColors.ret.Bg;    Fg = $groupColors.ret.Fg }
                        snap   = @{ Bg = $groupColors.snap.Bg;   Fg = $groupColors.snap.Fg }
                    }
                    Columns     = @($activeColumns | ForEach-Object { [ordered]@{ Name = $_.Name; Group = $_.Group; Header = $_.Header } })
                    Cameras     = $camValues
                }
                # JSON dans le dossier dedie : il peut contenir les mots de passe des cameras
                try {
                    $res = Invoke-ToolkitXlsxProcess -ScriptText $script:ToolkitInventoryXlsxBuilder `
                        -Payload $spPayload -WorkDir $workDir -OutputPath $xlsxPath
                    $xlsxOk = $res.Ok; $xlsxError = $res.Error
                }
                catch {
                    Write-ToolkitErrorLog $_ -Context 'Inventaire / Excel (ImportExcel)' -Level 'WARN'
                    $xlsxError = $_.Exception.Message
                }
            }
        }

        if ($excel) {
            # ---------------------------------------------------------------
            # CHEMIN COM EXCEL
            # ---------------------------------------------------------------
            $excel.Visible       = $false
            $excel.DisplayAlerts = $false

            # Scriptblock : applique les en-tetes colores sur une feuille COM
            $addComHeaders = {
                param([object]$sh)
                for ($c = 0; $c -lt $activeColumns.Count; $c++) {
                    $col  = $activeColumns[$c]
                    $cell = $sh.Cells.Item(1, $c + 1)
                    $cell.Value2              = $col.Header
                    $cell.Font.Bold           = $true
                    $cell.Font.Size           = 11
                    $cell.HorizontalAlignment = -4108
                    $cell.Interior.Color      = $groupColors[$col.Group].Bg
                    $cell.Font.Color          = $groupColors[$col.Group].Fg
                }
                $sh.Rows.Item(2).Select() | Out-Null
                $sh.Application.ActiveWindow.FreezePanes = $true
            }

            # Scriptblock : finalise une feuille COM (largeurs, bordures)
            $finishComSheet = {
                param([object]$sh, [int]$lastRow)
                if ($snapColIndex   -gt 0) { $sh.Columns.Item($snapColIndex).ColumnWidth   = 28 }
                if ($snapJ7ColIndex -gt 0) { $sh.Columns.Item($snapJ7ColIndex).ColumnWidth = 28 }
                if ($refImgColIndex -gt 0) { $sh.Columns.Item($refImgColIndex).ColumnWidth = 28 }
                for ($c = 1; $c -le $activeColumns.Count; $c++) {
                    if ($c -ne $snapColIndex -and $c -ne $snapJ7ColIndex -and $c -ne $refImgColIndex) { $sh.Columns.Item($c).AutoFit() | Out-Null }
                }
                if ($lastRow -ge 2) {
                    $rng = $sh.Range($sh.Cells.Item(1, 1), $sh.Cells.Item($lastRow, $activeColumns.Count))
                    $rng.Borders.LineStyle = 1
                    $rng.Borders.Weight    = 2
                }
            }

            # Calcule le nom de feuille avec la plage de cameras : "Cameras 1-5"
            $getSheetName = {
                param([int]$from, [int]$rpp, [int]$totalCams)
                if ($rpp -le 0) { return $script:T.XL_SheetName }
                $camFrom = ($from - 1) * $rpp + 1
                $camTo   = [Math]::Min($from * $rpp, $totalCams)
                return "$($script:T.XL_SheetName) $camFrom-$camTo"
            }

            try {
                $workbook   = $excel.Workbooks.Add()
                $sheetNum   = 1
                $camOnSheet = 0
                $sheet      = $workbook.Sheets.Item(1)
                $sheet.Name = & $getSheetName 1 $rowsPerPage $total
                & $addComHeaders $sheet

                $row   = 2
                $count = 0
                & $Log $script:T.EH_LogBuilding

                foreach ($cam in $camReport) {
                    if (& $Cancel) {
                        & $Log ($script:T.EH_LogCancelled -f $count, $total)
                        break
                    }

                    # Nouvelle feuille si le quota de cameras est atteint
                    if ($rowsPerPage -gt 0 -and $camOnSheet -ge $rowsPerPage) {
                        & $finishComSheet $sheet ($row - 1)
                        $sheetNum++
                        $newSheet = $workbook.Sheets.Add([Type]::Missing, $workbook.Sheets.Item($workbook.Sheets.Count))
                        $newSheet.Name = & $getSheetName $sheetNum $rowsPerPage $total
                        $sheet = $newSheet
                        & $addComHeaders $sheet
                        $row        = 2
                        $camOnSheet = 0
                    }

                    $count++
                    $camOnSheet++
                    & $ReportProgress $count $total
                    # Ligne de progression qui se met a jour : on voit l'action avancer sans noyer le journal
                    Write-ToolkitItemProgress ($script:T.EH_LogCamRow -f $count, $total, $cam.Name) -Log $Log

                    $values = Get-CameraRowValues $cam $streamLookup $retentionLookup $includePassword (Resolve-CameraKey -Resolver $camResolver -Camera $cam)

                    for ($c = 0; $c -lt $activeColumns.Count; $c++) {
                        $colName = $activeColumns[$c].Name
                        if ($colName -in 'Snapshot','SnapshotJ7','ImagesRef') { continue }
                        $sheet.Cells.Item($row, $c + 1) = $values[$colName]
                    }

                    # Lignes alternees (couleurs resetees a chaque feuille car $row repart de 2)
                    $rowBg = if ($row % 2 -eq 0) { 0xF7EBDD } else { 0xEED7BD }
                    $sheet.Range(
                        $sheet.Cells.Item($row, 1),
                        $sheet.Cells.Item($row, $activeColumns.Count)
                    ).Interior.Color = $rowBg

                    # Images : reference, puis J-7, puis Live
                    if ($snapColIndex -gt 0 -or $snapJ7ColIndex -gt 0 -or $refImgColIndex -gt 0) {
                        $sheet.Rows.Item($row).RowHeight = 90
                    }
                    foreach ($snapDef in @(
                        @{ Idx = $refImgColIndex; Paths = $refImgPaths }
                        @{ Idx = $snapJ7ColIndex; Paths = $snapJ7Paths }
                        @{ Idx = $snapColIndex;   Paths = $snapPaths   }
                    )) {
                        if ($snapDef.Idx -gt 0) {
                            $sf = $snapDef.Paths[(Resolve-CameraKey -Resolver $camResolver -Camera $cam)]
                            if ($sf -and (Test-Path $sf)) {
                                try {
                                    $cell  = $sheet.Cells.Item($row, $snapDef.Idx)
                                    $shape = $sheet.Shapes.AddPicture(
                                        $sf, 0, -1,
                                        [double]$cell.Left, [double]$cell.Top,
                                        [double]$cell.Width, [double]$cell.Height
                                    )
                                    $shape.Placement = 1
                                } catch { & $Log ($script:T.EH_LogImgErr -f $cam.Name, $_) }
                            }
                        }
                    }

                    $row++
                }

                # Finaliser la derniere feuille
                & $finishComSheet $sheet ($row - 1)

                $workbook.SaveAs($xlsxPath, 51)
                $xlsxOk = $true
            }
            catch {
                Write-ToolkitErrorLog $_ -Context 'Inventaire / Excel (COM)' -Level 'WARN'
                $xlsxError = $_.Exception.Message
            }
            finally {
                try { $workbook.Close($false) } catch { Write-ActivityLog "Fermeture du classeur Excel : $($_.Exception.Message)" -Level 'DEBUG' }
                try { $excel.Quit() }           catch { Write-ActivityLog "Fermeture d'Excel : $($_.Exception.Message)" -Level 'DEBUG' }
                # Liberer TOUS les objets COM references (sheet + workbook + excel), puis
                # forcer le GC : sinon les RCW restants gardent un Excel.exe zombie en memoire.
                foreach ($com in @($sheet, $workbook, $excel)) {
                    if ($com) {
                        try { [System.Runtime.InteropServices.Marshal]::ReleaseComObject($com) | Out-Null }
                        catch { Write-ActivityLog "Liberation d'un objet COM : $($_.Exception.Message)" -Level 'DEBUG' }
                    }
                }
                $sheet = $null ; $workbook = $null ; $excel = $null
                [GC]::Collect()
                [GC]::WaitForPendingFinalizers()
                [GC]::Collect()
            }
        }

        }   # fin : if ($formats.Xlsx)

        # Resultat Excel, puis CSV (demande, ou secours si l'Excel demande a echoue)
        if ($xlsxOk) { & $Log ($script:T.EH_LogSaved -f $xlsxPath); Register-ActionOutput -Path $xlsxPath }
        elseif ($xlsxError) { & $Log ($script:T.EH_LogXlsxFailed -f $xlsxError) }

        $csvPath = [System.IO.Path]::ChangeExtension($xlsxPath, '.csv')
        $hasImages = ($snapColIndex + $snapJ7ColIndex + $refImgColIndex) -gt 0
        # Sans Excel, les images sont copiees a cote du CSV (sinon elles sont dans l'Excel)
        $imgDir = if (-not $xlsxOk -and $hasImages) {
            Join-Path (Split-Path -Parent $csvPath) ([System.IO.Path]::GetFileNameWithoutExtension($csvPath) + '_captures')
        } else { '' }
        if ($formats.Csv -or ($formats.Xlsx -and -not $xlsxOk -and -not $formats.Html)) {
        try {
            $csvEncoding  = if ($Config.csvEncoding)  { "$($Config.csvEncoding)" }  else { 'UTF8' }
            $csvDelimiter = if ($Config.csvDelimiter) { "$($Config.csvDelimiter)" } else { ';' }
            Export-ToolkitInventoryCsv -Columns $activeColumns -Rows $camValues.ToArray() -Path $csvPath `
                -Delimiter $csvDelimiter -Encoding $csvEncoding -ImageFolder $imgDir
            & $Log ($script:T.EH_LogCsvSaved -f $csvPath)
            if ($imgDir) { & $Log ($script:T.EH_LogCsvImages -f $imgDir) }
            if (-not $xlsxOk) { Register-ActionOutput -Path $csvPath }
        }
        catch { & $Log ($script:T.Err_ExportCsv -f $_) }
        }

        # Rapport HTML (images incluses dans le fichier) : ecrit en dernier, c'est lui
        # que "Ouvrir le resultat" ouvre. Avant la suppression du dossier temporaire.
        if ($formats.Html -and -not (& $Cancel)) {
            $htmlPath = [System.IO.Path]::ChangeExtension($xlsxPath, '.html')
            try {
                & $Log $script:T.EH_LogHtmlBuilding
                $html = ConvertTo-InventoryHtml -Columns $activeColumns -Rows $camValues.ToArray() `
                    -Title $script:T.Act_ExportHW -CompanyName "$($Config.companyName)" -ServerName (Get-ToolkitReportServerName) `
                    -AppVersion "$($Config.appVersion)" -Strings $script:T
                [System.IO.File]::WriteAllText($htmlPath, $html, [System.Text.UTF8Encoding]::new($true))
                & $Log ($script:T.HR_LogSaved -f $htmlPath)
                if ($includePassword) { & $Log ("AVERTISSEMENT: " + $script:T.EH_PasswordWarn) }
                Register-ActionOutput -Path $htmlPath
            }
            catch {
                Write-ToolkitErrorLog $_ -Context 'Inventaire / HTML' -Level 'WARN'
                & $Log ($script:T.HR_LogFailed -f $_.Exception.Message)
            }
        }
    }
    finally {
        if ($clockExcel) { Write-ToolkitPhaseDuration -Action 'Inventaire' -Phase 'Excel' -Stopwatch $clockExcel -Count $total }
        Write-ToolkitPhaseDuration -Action 'Inventaire' -Phase 'total' -Stopwatch $clockTotal -Count $total
        # Toujours execute (succes, erreur, annulation, arret force) : images et JSON
        # (mots de passe eventuels) ne doivent pas rester dans %TEMP%.
        if (-not (Remove-ToolkitTempFolder -Path $workDir)) {
            & $Log ($script:T.EH_LogTempLeft -f $workDir)
        }
    }
}

function ConvertTo-InventoryHtml {
    <#
    .SYNOPSIS
        Rapport HTML de l'inventaire : une ligne par camera, colonnes choisies dans le
        prereglage, captures incluses (reduites) dans le fichier. Cartes de synthese :
        cameras, peripheriques (adresses IP distinctes), modeles, serveurs.
    .PARAMETER Rows
        Valeurs par camera (Name des colonnes) + __Snap, __SnapJ7, __RefImg (chemins).
    #>
    param(
        [Parameter(Mandatory)] [object[]]$Columns,
        [Parameter(Mandatory)] [AllowEmptyCollection()] [object[]]$Rows,
        [string]$Title = 'Inventaire',
        [string]$CompanyName = '',
        [string]$ServerName = '',
        [string]$AppVersion = '',
        [hashtable]$Strings = @{},
        [scriptblock]$ImageConverter = { param($p) ConvertTo-ToolkitImageDataUri -Path $p }
    )
    $imageKey = @{ Snapshot = '__Snap'; SnapshotJ7 = '__SnapJ7'; ImagesRef = '__RefImg' }
    $out = foreach ($r in $Rows) {
        $o = [ordered]@{}
        foreach ($c in $Columns) {
            if ($imageKey.ContainsKey($c.Name)) { $o[$c.Header] = & $ImageConverter "$($r.($imageKey[$c.Name]))" }
            else { $v = $r.($c.Name); $o[$c.Header] = if ($null -eq $v) { '' } else { "$v" } }
        }
        [pscustomobject]$o
    }
    $count = { param($name) @($Rows | ForEach-Object { if ($_.PSObject.Properties[$name]) { "$($_.$name)" } } | Where-Object { $_ } | Sort-Object -Unique).Count }
    $t = { param($k, $d) if ($Strings[$k]) { $Strings[$k] } else { $d } }
    $kpis = @([pscustomobject]@{ Label = (& $t 'HR_KpiCameras' 'Cameras'); Value = "$(@($Rows).Count)"; Tone = '' })
    foreach ($pair in @(@('IP', 'HR_KpiDevices', 'Peripheriques'), @('Modele', 'HR_KpiModels', 'Modeles'), @('ServeurRec', 'HR_KpiServers', 'Serveurs'))) {
        if (@($Columns | Where-Object Name -eq $pair[0]).Count) {
            $kpis += [pscustomobject]@{ Label = (& $t $pair[1] $pair[2]); Value = "$(& $count $pair[0])"; Tone = '' }
        }
    }
    # Mot de passe : masque dans la page, revele par la case "Afficher les mots de passe"
    $sensitive = @($Columns | Where-Object Name -eq 'MotDePasse' | ForEach-Object { $_.Header })
    $section = [pscustomobject]@{ Title = $Title; Rows = @($out); Severity = @(); Note = ''; Sensitive = $sensitive }
    return (New-ToolkitHtmlReport -Title $Title -Sections @($section) -Kpis $kpis -CompanyName $CompanyName `
        -ServerName $ServerName -AppVersion $AppVersion -Strings $Strings)
}
