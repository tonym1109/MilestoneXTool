<#
.SYNOPSIS
    Choix des cameras par l'utilisateur, dans une fenetre de l'outil.
.DESCRIPTION
    Remplace Select-Camera (MilestonePSTools) dans les actions en arriere-plan. Pourquoi :
    Select-Camera ouvre la fenetre du SDK Milestone dans le fil qui l'appelle. Depuis le
    fil d'arriere-plan, elle pouvait ne jamais apparaitre : la tache restait "en cours",
    en attente d'un choix impossible a faire. Ici, l'action lit la liste des cameras, puis
    la fenetre principale affiche le choix sur SON fil (Invoke-ToolkitUiRequest).
#>

function ConvertTo-CameraPickerRow {
    <#
    .SYNOPSIS
        Pure : cameras -> lignes simples (Id, Name), triees par nom. Seules des donnees
        simples passent d'un fil a l'autre, jamais les objets Milestone.
    #>
    param([AllowNull()] [AllowEmptyCollection()] [object[]]$Cameras)
    $rows = foreach ($c in @($Cameras | Where-Object { $_ })) {
        [pscustomobject]@{ Id = "$($c.Id)"; Name = "$($c.Name)" }
    }
    @($rows | Sort-Object Name, Id)
}

function Get-CameraPickerDetailMap {
    <#
    .SYNOPSIS
        Pure : Id de camera (minuscules) -> "modele - adresse - serveur", d'apres la
        derniere analyse de sante. Sert a distinguer deux cameras du meme nom.
    #>
    param([AllowNull()] [AllowEmptyCollection()] [object[]]$CameraRows)
    $map = @{}
    foreach ($r in @($CameraRows | Where-Object { $_ })) {
        $map["$($r.Id)".ToLowerInvariant()] = (@($r.Model, $r.Address, $r.Server) | Where-Object { $_ }) -join '  -  '
    }
    return $map
}

function New-CameraPickerTable {
    # Pure : table affichee par la fenetre (case, nom, detail) et texte de recherche
    param([AllowNull()] [AllowEmptyCollection()] [object[]]$Rows, [hashtable]$Details = @{})
    $table = [System.Data.DataTable]::new('Cameras')
    [void]$table.Columns.Add('Selected', [bool])
    foreach ($c in 'Id', 'Name', 'Detail', 'Search') { [void]$table.Columns.Add($c, [string]) }
    foreach ($r in @($Rows | Where-Object { $_ })) {
        $detail = "$($Details["$($r.Id)".ToLowerInvariant()])"
        [void]$table.Rows.Add($false, "$($r.Id)", "$($r.Name)", $detail, "$($r.Name) $detail")
    }
    return , $table
}

function Get-CameraPickerFilter {
    # Pure : filtre DataView "contient ce texte" ; les caracteres speciaux sont neutralises
    param([AllowNull()] [AllowEmptyString()] [string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return '' }
    $safe = [regex]::Replace($Text.Trim(), '[\[\]%*]', { param($m) "[$($m.Value)]" }).Replace("'", "''")
    return "Search LIKE '%$safe%'"
}

function Get-CameraPickerSelection {
    # Pure : Id des cameras cochees (y compris celles masquees par la recherche)
    param([Parameter(Mandatory)] [System.Data.DataTable]$Table)
    @($Table.Rows | Where-Object { $_['Selected'] } | ForEach-Object { "$($_['Id'])" })
}

function Show-CameraPicker {
    <#
    .SYNOPSIS
        Fenetre de choix : liste des cameras a cocher, avec recherche.
        Retourne @{ Ids = [string[]] } ou $null (annule).
    .PARAMETER Intro
        Phrase d'explication en haut de la fenetre.
    #>
    param([Parameter(Mandatory)] [object[]]$Rows, [string]$Intro = $script:T.CP_Intro)

    # Textes proteges pour le XAML (un & ou un guillemet casserait le chargement)
    $t = @{ Intro = ConvertTo-XamlText $Intro }
    foreach ($k in @('CP_Title', 'CP_Search', 'CP_Capture', 'EH_BtnSelectAll', 'EH_BtnDeselAll', 'UI_Cancel')) {
        $t[$k] = ConvertTo-XamlText $script:T[$k]
    }
    $xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="$($t.CP_Title)"
        Width="640" Height="640" MinWidth="480" MinHeight="420" ShowInTaskbar="False"
        WindowStartupLocation="CenterOwner"
        Background="{DynamicResource LContent}" Foreground="{DynamicResource LText}"
        FontFamily="Segoe UI Variable, Segoe UI" FontSize="14">
    <DockPanel>
        <Border DockPanel.Dock="Bottom" Background="{DynamicResource LFooter}" BorderBrush="{DynamicResource LBorder}"
                BorderThickness="0,1,0,0" Padding="20,12">
            <DockPanel LastChildFill="False">
                <TextBlock x:Name="TxtCount" DockPanel.Dock="Left" VerticalAlignment="Center" Foreground="{DynamicResource LTextMuted}"/>
                <Button x:Name="BtnCancel" DockPanel.Dock="Right" Content="$($t.UI_Cancel)" IsCancel="True" MinWidth="110"
                        Style="{DynamicResource LSecondaryButton}" MinHeight="36"/>
                <Button x:Name="BtnOk" DockPanel.Dock="Right" Content="$($t.CP_Capture)" IsDefault="True" IsEnabled="False" MinWidth="110"
                        Style="{DynamicResource LPrimaryButton}" MinHeight="36" Margin="0,0,8,0"/>
            </DockPanel>
        </Border>
        <DockPanel Margin="20,16,20,16">
            <TextBlock DockPanel.Dock="Top" Text="$($t.Intro)" TextWrapping="Wrap" Margin="0,0,0,10"/>
            <StackPanel DockPanel.Dock="Top" Margin="0,0,0,8">
                <TextBlock x:Name="LblSearch" Text="$($t.CP_Search)" Style="{DynamicResource LFieldLabel}"/>
                <TextBox x:Name="TxtSearch" Style="{DynamicResource LTextBox}"
                         AutomationProperties.LabeledBy="{Binding ElementName=LblSearch}"/>
            </StackPanel>
            <StackPanel DockPanel.Dock="Top" Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,0,0,8">
                <Button x:Name="BtnSelectAll" Content="$($t.EH_BtnSelectAll)" Style="{DynamicResource LLinkButton}" Margin="0,0,14,0"/>
                <Button x:Name="BtnDeselectAll" Content="$($t.EH_BtnDeselAll)" Style="{DynamicResource LLinkButton}"/>
            </StackPanel>
            <Border Style="{DynamicResource LCardBorder}" Padding="6">
                <ListBox x:Name="LstCameras" BorderThickness="0" Background="Transparent" HorizontalContentAlignment="Stretch"
                         ScrollViewer.HorizontalScrollBarVisibility="Disabled" AutomationProperties.Name="$($t.CP_Title)">
                    <ListBox.ItemContainerStyle>
                        <Style TargetType="ListBoxItem">
                            <Setter Property="Focusable" Value="False"/>
                            <Setter Property="HorizontalContentAlignment" Value="Stretch"/>
                            <Setter Property="Padding" Value="4,3"/>
                        </Style>
                    </ListBox.ItemContainerStyle>
                    <ListBox.ItemTemplate>
                        <DataTemplate>
                            <CheckBox Style="{DynamicResource LCheckBox}" HorizontalContentAlignment="Stretch"
                                      IsChecked="{Binding Selected, Mode=TwoWay, UpdateSourceTrigger=PropertyChanged}"
                                      AutomationProperties.Name="{Binding Name}">
                                <StackPanel>
                                    <TextBlock Text="{Binding Name}" TextTrimming="CharacterEllipsis" ToolTip="{Binding Name}"/>
                                    <TextBlock Text="{Binding Detail}" FontSize="12" TextTrimming="CharacterEllipsis" Foreground="{DynamicResource LTextMuted}">
                                        <TextBlock.Style>
                                            <Style TargetType="TextBlock">
                                                <Style.Triggers>
                                                    <DataTrigger Binding="{Binding Detail}" Value="">
                                                        <Setter Property="Visibility" Value="Collapsed"/>
                                                    </DataTrigger>
                                                </Style.Triggers>
                                            </Style>
                                        </TextBlock.Style>
                                    </TextBlock>
                                </StackPanel>
                            </CheckBox>
                        </DataTemplate>
                    </ListBox.ItemTemplate>
                </ListBox>
            </Border>
        </DockPanel>
    </DockPanel>
</Window>
"@

    $ui     = Import-ToolkitXaml -Xaml $xaml
    $window = $ui.Window
    $ctl    = $ui.Controls
    Set-ToolkitDialogOwner -Window $window

    # La fenetre s'ouvre sur le fil principal : les lignes de la derniere analyse y sont connues
    $table = New-CameraPickerTable -Rows $Rows -Details (Get-CameraPickerDetailMap -CameraRows $script:CameraRows)
    $view  = $table.DefaultView
    $ctl.LstCameras.ItemsSource = $view

    $updateCount = {
        $n = @(Get-CameraPickerSelection -Table $table).Count
        $ctl.TxtCount.Text = $script:T.CP_Count -f $n, $table.Rows.Count
        $ctl.BtnOk.IsEnabled = ($n -gt 0)
    }
    & $updateCount

    $ctl.LstCameras.AddHandler([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent,
        [System.Windows.RoutedEventHandler]{ & $updateCount })
    $ctl.TxtSearch.Add_TextChanged({ $view.RowFilter = Get-CameraPickerFilter -Text $ctl.TxtSearch.Text })
    # Tout cocher / decocher : seulement les cameras visibles (respecte la recherche)
    $ctl.BtnSelectAll.Add_Click({   foreach ($r in @($view)) { $r.Row['Selected'] = $true };  & $updateCount })
    $ctl.BtnDeselectAll.Add_Click({ foreach ($r in @($view)) { $r.Row['Selected'] = $false }; & $updateCount })
    $ctl.BtnOk.Add_Click({
        $window.Tag = @{ Ids = [string[]]@(Get-CameraPickerSelection -Table $table) }
        $window.DialogResult = $true
    })

    [void]$ctl.TxtSearch.Focus()
    if ($window.ShowDialog() -eq $true) { return $window.Tag }
    return $null
}

function Select-ToolkitCamera {
    <#
    .SYNOPSIS
        Demande a l'utilisateur de choisir des cameras actives et retourne les objets
        Milestone choisis (rien si la fenetre est annulee). Utilisable en arriere-plan.
    #>
    param([string]$Intro)
    $cameras = @(Measure-VmsCall 'Choix des cameras / Get-VmsCamera' { Get-VmsCamera -ErrorAction Stop })
    if ($cameras.Count -eq 0) { return }
    $arguments = @{ Rows = @(ConvertTo-CameraPickerRow -Cameras $cameras) }
    if ($Intro) { $arguments['Intro'] = $Intro }
    $choice = Invoke-ToolkitUiRequest -Command 'Show-CameraPicker' -Arguments $arguments
    if ($null -eq $choice) { return }
    $ids = [System.Collections.Generic.HashSet[string]]::new([string[]]@($choice.Ids), [System.StringComparer]::OrdinalIgnoreCase)
    $cameras | Where-Object { $ids.Contains("$($_.Id)") }
}
