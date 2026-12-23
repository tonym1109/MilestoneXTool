<#
.SYNOPSIS
    Creation d'alarmes Milestone en masse, ou par duplication d'une alarme existante.
.DESCRIPTION
    Ouvre une fenetre de configuration :
      - Mode "Nouvelle"   : choix du type d'evenement / priorite / categorie (listes
                            peuplees dynamiquement depuis le serveur).
      - Mode "Dupliquer"  : reprend les reglages d'une alarme existante.
    Portee : toutes les cameras, une selection, en une seule alarme globale ou une
    alarme par camera (modele de nom avec {camera}).
    Les definitions sont creees via New-VmsAlarmDefinition (reversibles via
    Remove-VmsAlarmDefinition).
#>

# Extrait le GUID nu d'un item de configuration. Selon le type d'item, le GUID
# se trouve dans .Id OU dans .Path (format "EventTypeGroup[guid]" / "EventType[guid]").
# On teste les deux et on renvoie le premier GUID valide, sinon chaine vide.
function Get-AlarmGuid {
    param([object]$Item)
    $candidates = if ($Item -is [string]) { @($Item) } else { @("$($Item.Id)", "$($Item.Path)") }
    foreach ($candidate in $candidates) {
        if ($candidate -match '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})') {
            return $Matches[1]
        }
    }
    return ''
}

# Normalise un GUID en minuscules, sans accolades.
function Get-NormGuid {
    param([string]$G)
    try { return ([guid]$G).ToString().ToLowerInvariant() } catch { return $G.ToLowerInvariant() }
}

# Correspondance entre les groupes d'evenement d'ALARME (GUID = constantes systeme
# Milestone, identiques sur toutes les installations) et les groupes de la hierarchie
# de configuration (dont les DisplayName sont en anglais/invariants). Les types
# d'evenement — avec leurs GUID valides pour les alarmes — sont lus dans ces groupes
# folder. Cle = GUID d'alarme (minuscules) ; valeur = prefixes de DisplayName folder.
$script:AlarmGroupFolderMap = @{
    '1eacbcad-d566-4375-834b-cfbe3d937caa' = @('Device')                       # Peripheriques
    '6b90aee7-e6a5-4b5c-82aa-1686c19afe19' = @('Hardware')                     # Materiel
    'b1ca6710-f244-4ce2-8daf-662e342c405a' = @('System events')               # Systeme
    '64d2c24b-a92f-48a0-b9ca-707af7828d67' = @('Recorder')                     # Serveurs d'enregistrement
    '5946b6fa-44d9-4f4c-82bb-46a17b924265' = @('External')                     # Externes
    '2fb8e979-188e-44cc-b1b7-a7ed9c91e5c0' = @('System monitor')              # Moniteur systeme
    'a96692c8-51b1-4f87-b12c-0d3d9cbfc5a4' = @('Analytics')                    # Analytique
    '921f36dc-8d7a-4895-bb9b-265d44f9e784' = @('Access control - Categories')  # Controle d'acces (categories)
    '69d5a520-576c-4040-9fcc-f4442aa21438' = @('Transaction')                  # Transaction
}

function Get-AlarmNameConflicts {
    <#
    .SYNOPSIS
        Pure : noms a creer qui existent deja sur le serveur, ou qui reviennent plusieurs
        fois dans la liste (deux cameras du meme nom). Sans doublon, casse ignoree :
        XProtect accepte plusieurs alarmes du meme nom, d'ou l'avertissement.
    #>
    param(
        [AllowEmptyCollection()] [string[]]$Planned = @(),
        [AllowEmptyCollection()] [string[]]$Existing = @()
    )
    $known = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($e in $Existing) { if ($e) { [void]$known.Add($e.Trim()) } }
    $reported = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($p in $Planned) {
        if (-not $p) { continue }
        # Add renvoie $false si le nom est deja connu : serveur, ou plus haut dans la liste
        if (-not $known.Add($p.Trim()) -and $reported.Add($p.Trim())) { $p.Trim() }
    }
}

function Remove-PreflightAlarm {
    <#
    .SYNOPSIS
        Supprime l'alarme de test, puis RELIT le serveur pour verifier.
        Renvoie $true seulement si elle n'y est plus.
    .DESCRIPTION
        -Confirm:$false est indispensable : Remove-VmsAlarmDefinition demande sinon une
        confirmation dans la console, impossible en arriere-plan (l'alarme restait).
    #>
    param([Parameter(Mandatory)] [string]$Name)
    try {
        Get-VmsAlarmDefinition -ErrorAction Stop | Where-Object { $_.Name -eq $Name } | ForEach-Object {
            Remove-VmsAlarmDefinition -AlarmDefinition $_ -Confirm:$false -ErrorAction Stop
        }
    }
    catch { Write-ActivityLog "Suppression de l'alarme de test $Name : $($_.Exception.Message)" -Level WARN }
    try {
        # Les listes du kit sont gardees en memoire : on force une relecture du serveur
        (Get-VmsManagementServer).AlarmDefinitionFolder.ClearChildrenCache()
        return (@(Get-VmsAlarmDefinition -ErrorAction Stop | Where-Object { $_.Name -eq $Name }).Count -eq 0)
    }
    catch {
        Write-ActivityLog "Verification de l'alarme de test $Name impossible : $($_.Exception.Message)" -Level WARN
        return $false
    }
}

function Show-AlarmBuilderDialog {
    [CmdletBinding()]
    # Ouverte sur le fil de la fenetre principale : par defaut, journal de la fenetre
    param([scriptblock]$Log = {
        param($m)
        if (Get-Command Write-UILog -ErrorAction SilentlyContinue) { Write-UILog $m } else { Write-ActivityLog -Message $m -Level 'INFO' }
    })

    Add-Type -AssemblyName PresentationFramework -ErrorAction SilentlyContinue
    Add-Type -AssemblyName System.Windows.Forms      -ErrorAction SilentlyContinue

    # --- Interrogation du serveur : options reellement disponibles ---
    try {
        $ms = Get-VmsManagementServer

        # Priorites / categories : lisibles sur une definition en attente (SANS ValidateItem)
        $probe = $ms.AlarmDefinitionFolder.AddAlarmDefinition()
        $probe.Name = '__mt_probe__'
        $priorities = @($probe.PriorityValues.Keys | Sort-Object)
        $categories = @($probe.CategoryValues.Keys | Sort-Object)

        # Groupes d'alarme : noms (localises) + GUID attendus par le serveur, lus dans
        # EventTypeGroupValues (fiable, sans ValidateItem).
        $script:_AL_GroupMap = [ordered]@{}      # nom localise -> GUID d'alarme
        foreach ($k in $probe.EventTypeGroupValues.Keys) {
            $script:_AL_GroupMap[$k] = (Get-NormGuid "$($probe.EventTypeGroupValues[$k])")
        }

        # Groupes de la hierarchie de config : source des types d'evenement et de leurs
        # GUID (valides pour les alarmes). On les garde pour resoudre les evenements a la
        # selection du groupe. On EVITE ValidateItem (non supporte sur ce SDK).
        $script:_AL_FolderGroups = @($ms.EventTypeGroupFolder.EventTypeGroups | Where-Object { $_ })
    }
    catch {
        Show-ToolkitError -Message ($script:T.AL_ErrOptions -f $_.Exception.Message) -Title $script:T.AL_Title
        return $null
    }

    $script:_AL_Existing = @()
    try { $script:_AL_Existing = @(Get-VmsAlarmDefinition | Sort-Object Name) }
    catch { Write-ActivityLog "Alarmes existantes illisibles : $($_.Exception.Message)" -Level DEBUG }

    $script:_AL_EventMap    = @{}
    $script:_AL_SelCameras  = @()
    $script:_AL_Result      = $null

    # Textes proteges pour le XAML (un & ou un guillemet casserait le chargement)
    $t = @{}
    foreach ($k in @('AL_Title', 'AL_Header', 'AL_Subtitle', 'AL_ModeLabel', 'AL_ModeNew', 'AL_ModeDup', 'AL_GroupLabel',
                     'AL_EventLabel', 'AL_PriorityLabel', 'AL_CategoryLabel', 'AL_InstrLabel', 'AL_DupLabel', 'AL_ScopeLabel',
                     'AL_ScopeAll', 'AL_ScopeSel', 'AL_PickBtn', 'AL_GranLabel', 'AL_GranGlobal', 'AL_GranPer',
                     'AL_NameLabel', 'AL_BtnCancel', 'AL_BtnCreate')) {
        $t[$k] = ConvertTo-XamlText $script:T[$k]
    }

    # Style clair commun (cles L* de src/UI/Theme.xaml, fusionne par Import-ToolkitXaml).
    # Pas de StaticResource vers le theme : il est fusionne APRES la lecture du XAML.
    $xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="$($t.AL_Title)"
        Width="600" SizeToContent="Height" ResizeMode="NoResize" ShowInTaskbar="False"
        WindowStartupLocation="CenterOwner"
        Background="{DynamicResource LContent}" Foreground="{DynamicResource LText}"
        FontFamily="Segoe UI Variable, Segoe UI" FontSize="14">
    <Window.Resources>
        <Style x:Key="Lbl" TargetType="TextBlock">
            <Setter Property="Foreground" Value="{DynamicResource LTextSoft}"/>
            <Setter Property="FontSize"   Value="13"/>
            <Setter Property="Margin"     Value="0,10,0,4"/>
        </Style>
        <Style x:Key="Section" TargetType="TextBlock">
            <Setter Property="FontSize"   Value="15"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Margin"     Value="0,0,0,6"/>
        </Style>
    </Window.Resources>

    <DockPanel>
        <Border DockPanel.Dock="Bottom" Background="{DynamicResource LFooter}" BorderBrush="{DynamicResource LBorder}"
                BorderThickness="0,1,0,0" Padding="20,12">
            <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
                <Button x:Name="BtnCreate" Content="$($t.AL_BtnCreate)" IsDefault="True" MinWidth="110"
                        Style="{DynamicResource LPrimaryButton}" MinHeight="36" Margin="0,0,8,0"/>
                <Button x:Name="BtnCancel" Content="$($t.AL_BtnCancel)" IsCancel="True" MinWidth="110"
                        Style="{DynamicResource LSecondaryButton}" MinHeight="36"/>
            </StackPanel>
        </Border>

        <ScrollViewer VerticalScrollBarVisibility="Auto">
            <StackPanel Margin="22,18,22,18">
                <TextBlock Text="$($t.AL_Header)" FontSize="20" FontWeight="SemiBold" Margin="0,0,0,4"/>
                <TextBlock Text="$($t.AL_Subtitle)" Style="{DynamicResource LHint}" Margin="0,0,0,12"/>

                <Border Style="{DynamicResource LCardBorder}" Padding="16,12" Margin="0,0,0,10">
                    <StackPanel>
                        <TextBlock Text="$($t.AL_ModeLabel)" Style="{StaticResource Section}"/>
                        <StackPanel Orientation="Horizontal">
                            <RadioButton x:Name="RbNew" GroupName="Mode" IsChecked="True" Content="$($t.AL_ModeNew)"
                                         Style="{DynamicResource LRadioButton}" Margin="0,0,20,0"/>
                            <RadioButton x:Name="RbDup" GroupName="Mode" Content="$($t.AL_ModeDup)"
                                         Style="{DynamicResource LRadioButton}"/>
                        </StackPanel>

                        <StackPanel x:Name="PanelNew">
                            <TextBlock x:Name="LblGroup" Text="$($t.AL_GroupLabel)" Style="{StaticResource Lbl}"/>
                            <ComboBox x:Name="CboGroup" Style="{DynamicResource LComboBox}"
                                      AutomationProperties.LabeledBy="{Binding ElementName=LblGroup}"/>
                            <TextBlock x:Name="LblEvent" Text="$($t.AL_EventLabel)" Style="{StaticResource Lbl}"/>
                            <ComboBox x:Name="CboEvent" Style="{DynamicResource LComboBox}"
                                      AutomationProperties.LabeledBy="{Binding ElementName=LblEvent}"/>
                            <Grid>
                                <Grid.ColumnDefinitions>
                                    <ColumnDefinition Width="*"/>
                                    <ColumnDefinition Width="12"/>
                                    <ColumnDefinition Width="*"/>
                                </Grid.ColumnDefinitions>
                                <StackPanel Grid.Column="0">
                                    <TextBlock x:Name="LblPriority" Text="$($t.AL_PriorityLabel)" Style="{StaticResource Lbl}"/>
                                    <ComboBox x:Name="CboPriority" Style="{DynamicResource LComboBox}"
                                              AutomationProperties.LabeledBy="{Binding ElementName=LblPriority}"/>
                                </StackPanel>
                                <StackPanel Grid.Column="2">
                                    <TextBlock x:Name="LblCategory" Text="$($t.AL_CategoryLabel)" Style="{StaticResource Lbl}"/>
                                    <ComboBox x:Name="CboCategory" Style="{DynamicResource LComboBox}"
                                              AutomationProperties.LabeledBy="{Binding ElementName=LblCategory}"/>
                                </StackPanel>
                            </Grid>
                            <TextBlock x:Name="LblInstr" Text="$($t.AL_InstrLabel)" Style="{StaticResource Lbl}"/>
                            <TextBox x:Name="TxtInstr" Height="56" TextWrapping="Wrap" AcceptsReturn="True"
                                     VerticalContentAlignment="Top" Padding="8,6" Style="{DynamicResource LTextBox}"
                                     AutomationProperties.LabeledBy="{Binding ElementName=LblInstr}"/>
                        </StackPanel>

                        <StackPanel x:Name="PanelDup" Visibility="Collapsed">
                            <TextBlock x:Name="LblDup" Text="$($t.AL_DupLabel)" Style="{StaticResource Lbl}"/>
                            <ComboBox x:Name="CboExisting" Style="{DynamicResource LComboBox}"
                                      AutomationProperties.LabeledBy="{Binding ElementName=LblDup}"/>
                            <TextBlock x:Name="LblDupInfo" Text="" Style="{DynamicResource LHint}" Margin="0,6,0,0"/>
                        </StackPanel>
                    </StackPanel>
                </Border>

                <Border Style="{DynamicResource LCardBorder}" Padding="16,12" Margin="0,0,0,10">
                    <StackPanel>
                        <TextBlock Text="$($t.AL_ScopeLabel)" Style="{StaticResource Section}"/>
                        <StackPanel Orientation="Horizontal">
                            <RadioButton x:Name="RbAll" GroupName="Scope" IsChecked="True" Content="$($t.AL_ScopeAll)"
                                         Style="{DynamicResource LRadioButton}" Margin="0,0,20,0"/>
                            <RadioButton x:Name="RbSel" GroupName="Scope" Content="$($t.AL_ScopeSel)"
                                         Style="{DynamicResource LRadioButton}"/>
                        </StackPanel>
                        <StackPanel Orientation="Horizontal" Margin="0,8,0,0">
                            <Button x:Name="BtnPick" Content="$($t.AL_PickBtn)" IsEnabled="False"
                                    Style="{DynamicResource LSecondaryButton}"/>
                            <TextBlock x:Name="LblSel" Text="" Style="{DynamicResource LHint}"
                                       VerticalAlignment="Center" Margin="10,0,0,0"/>
                        </StackPanel>
                        <TextBlock Text="$($t.AL_GranLabel)" Style="{StaticResource Section}" Margin="0,14,0,6"/>
                        <StackPanel Orientation="Horizontal">
                            <RadioButton x:Name="RbGlobal" GroupName="Gran" IsChecked="True" Content="$($t.AL_GranGlobal)"
                                         Style="{DynamicResource LRadioButton}" Margin="0,0,20,0"/>
                            <RadioButton x:Name="RbPer" GroupName="Gran" Content="$($t.AL_GranPer)"
                                         Style="{DynamicResource LRadioButton}"/>
                        </StackPanel>
                    </StackPanel>
                </Border>

                <Border Style="{DynamicResource LCardBorder}" Padding="16,12">
                    <StackPanel>
                        <TextBlock x:Name="LblName" Text="$($t.AL_NameLabel)" Style="{StaticResource Lbl}" Margin="0,0,0,4"/>
                        <TextBox x:Name="TxtName" Style="{DynamicResource LTextBox}"
                                 AutomationProperties.LabeledBy="{Binding ElementName=LblName}"/>
                        <TextBlock x:Name="LblNameHint" Text="" Style="{DynamicResource LHint}" Margin="0,4,0,0"/>
                    </StackPanel>
                </Border>
            </StackPanel>
        </ScrollViewer>
    </DockPanel>
</Window>
"@

    $win = (Import-ToolkitXaml -Xaml $xaml).Window
    # Toujours devant la fenetre principale, hauteur limitee a l'ecran
    Set-ToolkitDialogOwner -Window $win

    $ctl = {param($n) $win.FindName($n)}
    $RbNew=&$ctl RbNew; $RbDup=&$ctl RbDup; $PanelNew=&$ctl PanelNew; $PanelDup=&$ctl PanelDup
    $CboGroup=&$ctl CboGroup; $CboEvent=&$ctl CboEvent; $CboPriority=&$ctl CboPriority
    $CboCategory=&$ctl CboCategory; $TxtInstr=&$ctl TxtInstr; $CboExisting=&$ctl CboExisting
    $LblDupInfo=&$ctl LblDupInfo; $RbAll=&$ctl RbAll; $RbSel=&$ctl RbSel; $BtnPick=&$ctl BtnPick
    $LblSel=&$ctl LblSel; $RbGlobal=&$ctl RbGlobal; $RbPer=&$ctl RbPer
    $LblName=&$ctl LblName; $TxtName=&$ctl TxtName; $LblNameHint=&$ctl LblNameHint
    $BtnCreate=&$ctl BtnCreate

    # Remplissage des listes
    foreach ($g in $script:_AL_GroupMap.Keys) { [void]$CboGroup.Items.Add($g) }
    [void]$CboPriority.Items.Add($script:T.AL_DefaultOpt)
    foreach ($p in $priorities) { [void]$CboPriority.Items.Add($p) }
    $CboPriority.SelectedIndex = 0
    [void]$CboCategory.Items.Add($script:T.AL_NoneOpt)
    foreach ($c in $categories) { [void]$CboCategory.Items.Add($c) }
    $CboCategory.SelectedIndex = 0
    foreach ($a in $script:_AL_Existing) { [void]$CboExisting.Items.Add($a.Name) }

    # Cascade groupe -> types d'evenement.
    # On mappe le GUID (constant) du groupe d'alarme vers les groupes folder anglais
    # correspondants, et on agrege leurs types d'evenement (nom + GUID via .Path).
    $CboGroup.Add_SelectionChanged({
        $CboEvent.Items.Clear()
        $script:_AL_EventMap = [ordered]@{}
        $g = $CboGroup.SelectedItem
        if (-not $g) { return }
        try {
            $alarmGuid = $script:_AL_GroupMap[$g]
            $patterns  = $script:AlarmGroupFolderMap[$alarmGuid]
            if ($patterns) {
                foreach ($fg in $script:_AL_FolderGroups) {
                    $dn = "$($fg.DisplayName)"
                    $isMatch = $false
                    foreach ($p in $patterns) { if ($dn -like "$p*") { $isMatch = $true; break } }
                    if (-not $isMatch) { continue }
                    foreach ($et in $fg.EventTypeFolder.EventTypes) {
                        if ($null -eq $et) { continue }
                        $guid = Get-AlarmGuid $et
                        if (-not $guid) { continue }
                        $en = if ($et.DisplayName) { $et.DisplayName } else { $et.Name }
                        if (-not $script:_AL_EventMap.Contains($en)) { $script:_AL_EventMap[$en] = $guid }
                    }
                }
            }
            foreach ($en in ($script:_AL_EventMap.Keys | Sort-Object)) { [void]$CboEvent.Items.Add($en) }
            if ($CboEvent.Items.Count -gt 0) {
                $CboEvent.SelectedIndex = 0
            } else {
                # Groupe sans correspondance connue : on informe plutot que d'echouer en silence
                $LblNameHint.Text = $script:T.AL_NoEventsForGroup
            }
        } catch {
            Show-ToolkitMessage -Text ($script:T.AL_ErrEvents -f $_.Exception.Message) -Title $script:T.AL_Title -Icon Warning -Owner $win | Out-Null
        }
    })

    # Bascule Nouvelle / Dupliquer
    $updateMode = {
        if ($RbDup.IsChecked) {
            $PanelNew.Visibility = 'Collapsed'; $PanelDup.Visibility = 'Visible'
        } else {
            $PanelNew.Visibility = 'Visible'; $PanelDup.Visibility = 'Collapsed'
        }
    }
    $RbNew.Add_Checked($updateMode)
    $RbDup.Add_Checked($updateMode)

    $CboExisting.Add_SelectionChanged({
        $i = $CboExisting.SelectedIndex
        if ($i -lt 0) { return }
        $a = $script:_AL_Existing[$i]
        $LblDupInfo.Text = $script:T.AL_DupInfo -f $a.Name
    })

    # Portee : activer le choix des cameras
    $updateScope = {
        $BtnPick.IsEnabled = [bool]$RbSel.IsChecked
        if ($RbAll.IsChecked) { $LblSel.Text = '' }
    }
    $RbAll.Add_Checked($updateScope)
    $RbSel.Add_Checked($updateScope)

    $BtnPick.Add_Click({
        $cams = @(Select-Camera -Title $script:T.AL_PickTitle -RemoveDuplicates)
        if ($cams.Count -gt 0) {
            $script:_AL_SelCameras = $cams
            $LblSel.Text = $script:T.AL_SelCount -f $cams.Count
        }
    })

    # Indice du champ nom selon la granularite
    $updateName = {
        if ($RbPer.IsChecked) {
            $LblName.Text     = $script:T.AL_NameTemplateLabel
            $LblNameHint.Text = $script:T.AL_NameHint
        } else {
            $LblName.Text     = $script:T.AL_NameLabel
            $LblNameHint.Text = ''
        }
    }
    $RbGlobal.Add_Checked($updateName)
    $RbPer.Add_Checked($updateName)

    $BtnCreate.Add_Click({
        # Validation portee
        if ($RbSel.IsChecked -and $script:_AL_SelCameras.Count -eq 0) {
            Show-ToolkitMessage -Text $script:T.AL_ValNoCams -Title $script:T.AL_Title -Icon Warning -Owner $win | Out-Null
            return
        }
        if ([string]::IsNullOrWhiteSpace($TxtName.Text)) {
            Show-ToolkitMessage -Text $script:T.AL_ValNoName -Title $script:T.AL_Title -Icon Warning -Owner $win | Out-Null
            return
        }

        $groupId = $null; $eventId = $null; $priority = $null; $category = $null; $instr = ''

        if ($RbDup.IsChecked) {
            $i = $CboExisting.SelectedIndex
            if ($i -lt 0) {
                Show-ToolkitMessage -Text $script:T.AL_ValNoDup -Title $script:T.AL_Title -Icon Warning -Owner $win | Out-Null
                return
            }
            $src = $script:_AL_Existing[$i]
            $groupId = Get-AlarmGuid $src.EventTypeGroup
            $eventId = Get-AlarmGuid $src.EventType
            $priority = ($src.PriorityValues.GetEnumerator() | Where-Object { $_.Value -eq $src.Priority } | Select-Object -First 1).Key
            $category = ($src.CategoryValues.GetEnumerator() | Where-Object { $_.Value -eq $src.Category } | Select-Object -First 1).Key
            $instr = $src.Description
        }
        else {
            $g = $CboGroup.SelectedItem
            $e = $CboEvent.SelectedItem
            if (-not $g -or -not $e) {
                Show-ToolkitMessage -Text $script:T.AL_ValNoEvent -Title $script:T.AL_Title -Icon Warning -Owner $win | Out-Null
                return
            }
            $groupId = $script:_AL_GroupMap[$g]
            $eventId = $script:_AL_EventMap[$e]
            if ($CboPriority.SelectedIndex -gt 0) { $priority = $CboPriority.SelectedItem }
            if ($CboCategory.SelectedIndex -gt 0) { $category = $CboCategory.SelectedItem }
            $instr = $TxtInstr.Text
        }

        if ([string]::IsNullOrWhiteSpace($groupId) -or [string]::IsNullOrWhiteSpace($eventId)) {
            Show-ToolkitMessage -Text $script:T.AL_ErrNoGuid -Title $script:T.AL_Title -Icon Warning -Owner $win | Out-Null
            return
        }

        $script:_AL_Result = @{
            GroupId      = "$groupId"
            EventId      = "$eventId"
            Priority     = $priority
            Category     = $category
            Instructions = $instr
            Scope        = if ($RbSel.IsChecked) { 'Selection' } else { 'AllCameras' }
            Cameras      = $script:_AL_SelCameras
            PerCamera    = [bool]$RbPer.IsChecked
            Name         = $TxtName.Text
        }
        $win.DialogResult = $true
    })

    if ($CboGroup.Items.Count -gt 0) { $CboGroup.SelectedIndex = 0 }
    & $updateName

    if ($win.ShowDialog() -eq $true) { return $script:_AL_Result }
    return $null
}


function New-BulkAlarm {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [hashtable]$Config,
        [Parameter(Mandatory)] [scriptblock]$Log,
        [Parameter()] [scriptblock]$Cancel = { $false },
        [Parameter()] [scriptblock]$ReportProgress = {}
    )

    # Fenetre ouverte par la fenetre principale : son journal y est ecrit directement
    $cfg = Invoke-ToolkitUiRequest -Command 'Show-AlarmBuilderDialog'
    if (-not $cfg) { & $Log $script:T.AL_Cancelled ; return }

    function New-OneAlarm {
        param([string]$AlarmName, [string[]]$SourcePaths, $RelatedCams)
        $p = @{
            Name           = $AlarmName
            EventTypeGroup = $cfg.GroupId
            EventType      = $cfg.EventId
            Source         = $SourcePaths
            ErrorAction    = 'Stop'
        }
        if ($cfg.Priority)                              { $p.Priority       = $cfg.Priority }
        if ($cfg.Category)                              { $p.Category       = $cfg.Category }
        if (-not [string]::IsNullOrWhiteSpace($cfg.Instructions)) { $p.Instructions = $cfg.Instructions }
        if ($RelatedCams)                               { $p.RelatedCameras = $RelatedCams }
        New-VmsAlarmDefinition @p | Out-Null
    }

    # --- Liste des alarmes a creer (nom + cameras sources), calculee AVANT toute ecriture
    $plan = [System.Collections.Generic.List[object]]::new()
    if ($cfg.PerCamera) {
        $cams = if ($cfg.Scope -eq 'AllCameras') { @(Get-VmsCamera) } else { @($cfg.Cameras) }
        foreach ($cam in $cams) {
            $name = if ($cfg.Name -match '\{camera\}') { $cfg.Name -replace '\{camera\}', $cam.Name }
                    else { "$($cfg.Name) - $($cam.Name)" }
            $plan.Add(@{ Name = $name; Sources = @($cam.Path); Related = @($cam) })
        }
    }
    elseif ($cfg.Scope -eq 'AllCameras') {
        $plan.Add(@{ Name = $cfg.Name; Sources = @('AllCameras'); Related = $null })
    }
    else {
        $plan.Add(@{ Name = $cfg.Name; Sources = @($cfg.Cameras | ForEach-Object { $_.Path }); Related = @($cfg.Cameras) })
    }

    # --- Noms deja pris : on previent, l'utilisateur decide
    $message = $script:T.SF_AlarmConfirm -f $plan.Count
    try {
        $existingNames = @(Get-VmsAlarmDefinition -ErrorAction Stop | ForEach-Object { "$($_.Name)" })
        $conflicts = @(Get-AlarmNameConflicts -Planned @($plan | ForEach-Object { "$($_.Name)" }) -Existing $existingNames)
        if ($conflicts.Count -gt 0) {
            $sample = @($conflicts | Select-Object -First 5 | ForEach-Object { "  - $_" })
            if ($conflicts.Count -gt 5) { $sample += '  ...' }
            $message = ($script:T.AL_DupWarning -f $conflicts.Count, ($sample -join "`n")) + "`n`n" + $message
            & $Log ("AVERTISSEMENT: " + ($script:T.AL_LogDupNames -f $conflicts.Count, ($conflicts -join ', ')))
        }
    }
    catch {
        $message = $script:T.AL_DupUnknown + "`n`n" + $message
        & $Log ("AVERTISSEMENT: " + $script:T.AL_DupUnknown)
        Write-ActivityLog "Lecture des alarmes existantes : $($_.Exception.Message)" -Level WARN
    }

    # --- Garde-fou : confirmation (ou simulation) AVANT toute ecriture
    $write = Confirm-ServerChange -Config $Config -Message $message `
        -ConfirmLabel ($script:T.SF_BtnAlarmConfirm -f $plan.Count)
    if (-not $write) {
        foreach ($p in $plan) { & $Log ($script:T.SF_Simulated -f ($script:T.SF_SimAlarm -f $p.Name)) }
        & $Log $script:T.SF_SimDone
        return
    }

    # --- Pre-vol : certains types d'evenement ne sont pas des declencheurs d'alarme
    # valides (le serveur repond "Triggering event type is out of range"). On ne peut
    # pas connaitre la liste valide a l'avance (EventTypeValues indisponible sur ce SDK),
    # donc on cree une alarme jetable pour valider le choix AVANT la creation en masse.
    $preflightName = "__mt_preflight_$([guid]::NewGuid().ToString('N').Substring(0,8))"
    try {
        New-OneAlarm -AlarmName $preflightName -SourcePaths @('AllCameras') -RelatedCams $null
    }
    catch {
        & $Log ($script:T.AL_PreflightFail -f $_.Exception.Message)
        return
    }
    finally {
        # Nettoyage de l'alarme de test (qu'elle ait reussi ou non) : si elle reste, on le dit
        if (-not (Remove-PreflightAlarm -Name $preflightName)) {
            & $Log ("AVERTISSEMENT: " + ($script:T.AL_PreflightLeft -f $preflightName))
            Show-ToolkitMessage -Text ($script:T.AL_PreflightLeft -f $preflightName) -Title $script:T.AL_Title -Icon Warning | Out-Null
        }
    }

    # --- Creation, a partir du plan calcule plus haut
    $total = $plan.Count
    if ($cfg.PerCamera) { & $Log ($script:T.AL_LogPerCam -f $total) }

    $done = 0; $ok = 0; $err = 0
    foreach ($p in $plan) {
        if (& $Cancel) { & $Log ($script:T.AL_LogCancelled -f $done, $total) ; break }
        $done++
        & $ReportProgress $done $total
        try {
            New-OneAlarm -AlarmName $p.Name -SourcePaths $p.Sources -RelatedCams $p.Related
            $ok++
            & $Log ($script:T.AL_LogOk -f $p.Name)
        }
        catch { $err++ ; & $Log ($script:T.AL_LogErr -f $p.Name, $_.Exception.Message) }
    }

    if ($cfg.PerCamera) { & $Log ($script:T.AL_LogDonePer -f $ok, $err) }
    elseif ($ok -gt 0)  { & $Log $script:T.AL_LogDoneGlobal }
}
