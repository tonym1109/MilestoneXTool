# Tests des modules embarques (src/Core/BundledModules.ps1 et Initialize-Modules.ps1) :
# manifeste, ordre et recollage des morceaux, refus si empreinte fausse, metadonnees
# NuGet ignorees, choix de la version, chargement par chemin complet et secours.
# Les paquets de test sont de minuscules .nupkg (zip) generes ici.

BeforeDiscovery {
    $root = Split-Path -Parent $PSScriptRoot
    $pk = Join-Path $root 'Dependencies/packages'
    $script:RealPartsPresent = (Test-Path (Join-Path $pk 'milestonepstools.25.2.61.nupkg.part01')) -and
        (Test-Path (Join-Path $pk 'milestonepstools.25.2.61.nupkg.part03'))
    $script:IsWin = [System.Environment]::OSVersion.Platform -eq 'Win32NT'
}

BeforeAll {
    . (Join-Path $PSScriptRoot '..\src\Core\RequiredModules.ps1')
    . (Join-Path $PSScriptRoot '..\src\Core\Initialize-Modules.ps1')
    Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem

    function New-FakeNupkg {
        # Petit paquet NuGet : module "Name" + metadonnees NuGet + entrees supplementaires
        param([string]$Path, [string]$Name = 'Fake', [string]$Version = '1.2.3', [hashtable]$Extra = @{})
        $files = [ordered]@{
            '_rels/.rels'                                      = '<rels/>'
            '[Content_Types].xml'                              = '<types/>'
            'package/services/metadata/core-properties/a.psmdcp' = '<meta/>'
            "$Name.nuspec"                                     = "<?xml version=`"1.0`"?><package><metadata><id>$Name</id><version>$Version</version></metadata></package>"
            "$Name.psd1"                                       = "@{ ModuleVersion = '$Version'; RootModule = '$Name.psm1'; FunctionsToExport = @('Get-$Name') }"
            "$Name.psm1"                                       = "function Get-$Name { '$Version' }"
            'Public/Un%20Fichier.ps1'                          = ('# contenu ' + ('x' * 400))
        }
        foreach ($k in $Extra.Keys) { $files[$k] = $Extra[$k] }
        if (Test-Path $Path) { Remove-Item $Path -Force }
        New-Item -ItemType Directory -Path (Split-Path $Path) -Force | Out-Null
        $zip = [System.IO.Compression.ZipFile]::Open($Path, 'Create')
        try {
            foreach ($k in $files.Keys) {
                $e = $zip.CreateEntry($k, [System.IO.Compression.CompressionLevel]::NoCompression)
                $w = [System.IO.StreamWriter]::new($e.Open())
                try { $w.Write($files[$k]) } finally { $w.Dispose() }
            }
        }
        finally { $zip.Dispose() }
    }

    function New-FakeDependencies {
        # Dependencies/ de test avec un paquet embarque (coupe en morceaux si PartSize est petit)
        param([string]$Root, [string]$Name = 'Fake', [string]$Version = '1.2.3', [long]$PartSize = 400, [string]$Sha512)
        $deps = Join-Path $Root 'Dependencies'
        $pk = Join-Path $deps 'packages'
        $nupkg = Join-Path $Root "src/$Name.$Version.nupkg"
        New-FakeNupkg -Path $nupkg -Name $Name -Version $Version
        $parts = Split-BundledPackage -Path $nupkg -Destination $pk -BaseName "$($Name.ToLowerInvariant()).$Version" -PartSize $PartSize
        $hash = if ($Sha512) { $Sha512 } else { Get-FileSha512Base64 -Path $nupkg }
        $entry = [pscustomobject]@{ Name = $Name; Version = $Version; Sha512 = $hash; Size = (Get-Item $nupkg).Length; Parts = $parts }
        $json = ConvertTo-BundledPackageManifestJson -Packages @($entry)
        [System.IO.File]::WriteAllText((Join-Path $pk 'manifest.json'), $json)
        return $deps
    }

    $script:GoodHash = [Convert]::ToBase64String((New-Object byte[] 64))
}

Describe 'Manifeste des paquets' {
    It 'lit un manifeste valide' {
        $json = '{"packages":[{"name":"Fake","version":"1.2.3","sha512":"' + $script:GoodHash + '","size":10,"parts":["fake.1.2.3.nupkg"]}]}'
        $e = @(ConvertFrom-BundledPackageManifest -Json $json)
        $e.Count | Should -Be 1
        $e[0].Name | Should -Be 'Fake'
        $e[0].Version | Should -Be '1.2.3'
        $e[0].Parts | Should -Be @('fake.1.2.3.nupkg')
    }
    It 'refuse un JSON illisible, sans liste ou vide' {
        { ConvertFrom-BundledPackageManifest -Json '{pas du json' } | Should -Throw '*illisible*'
        { ConvertFrom-BundledPackageManifest -Json '{"autre":1}' } | Should -Throw "*packages*"
        { ConvertFrom-BundledPackageManifest -Json '' } | Should -Throw '*vide*'
    }
    It 'refuse une empreinte, une version ou une taille invalide' {
        { ConvertFrom-BundledPackageManifest -Json '{"packages":[{"name":"F","version":"1.0","sha512":"abc","size":1,"parts":["f.nupkg"]}]}' } |
            Should -Throw '*SHA512*'
        { ConvertFrom-BundledPackageManifest -Json ('{"packages":[{"name":"F","version":"x","sha512":"' + $script:GoodHash + '","size":1,"parts":["f.nupkg"]}]}') } |
            Should -Throw '*version*'
        { ConvertFrom-BundledPackageManifest -Json ('{"packages":[{"name":"F","version":"1.0","sha512":"' + $script:GoodHash + '","size":0,"parts":["f.nupkg"]}]}') } |
            Should -Throw '*taille*'
    }
    It 'refuse un nom de fichier qui sortirait du dossier' {
        foreach ($bad in @('..\\x.nupkg', '../x.nupkg', 'sub/x.nupkg', 'C:x.nupkg')) {
            { ConvertFrom-BundledPackageManifest -Json ('{"packages":[{"name":"F","version":"1.0","sha512":"' + $script:GoodHash + '","size":1,"parts":["' + $bad + '"]}]}') } |
                Should -Throw '*refuse*' -Because $bad
        }
    }
    It 'manifeste absent : aucun paquet' {
        @(Read-BundledPackageManifest -PackagesPath (Join-Path $TestDrive 'rien')).Count | Should -Be 0
    }
}

Describe 'Manifeste reel du projet' {
    It 'embarque MilestonePSTools 25.2.61 et ImportExcel 7.8.10' {
        $m = Get-RequiredModuleSpec -Name 'MilestonePSTools'
        $m.Version | Should -Be '25.2.61'
        (Get-RequiredModuleSpec -Name 'ImportExcel').Version | Should -Be '7.8.10'
    }
    It 'decrit des fichiers aux noms attendus, chacun sous 45 Mo' {
        $pk = Join-Path (Split-Path -Parent $PSScriptRoot) 'Dependencies/packages'
        $e = @(Read-BundledPackageManifest -PackagesPath $pk)
        ($e | Where-Object Name -eq 'MilestonePSTools').Parts |
            Should -Be @('milestonepstools.25.2.61.nupkg.part01', 'milestonepstools.25.2.61.nupkg.part02', 'milestonepstools.25.2.61.nupkg.part03')
        ($e | Where-Object Name -eq 'ImportExcel').Parts | Should -Be @('importexcel.7.8.10.nupkg')
        foreach ($p in $e) {
            $p.Size | Should -BeLessOrEqual ($p.Parts.Count * 45MB) -Because $p.Name
        }
    }
}

Describe 'Ordre des morceaux' {
    It 'trie par numero et non par ordre alphabetique' {
        $names = 1..11 | ForEach-Object { 'm.nupkg.part{0:D2}' -f $_ }
        $shuffled = @($names[10], $names[1], $names[0]) + $names[2..9]
        Get-BundledPartOrder -Parts $shuffled | Should -Be $names
        Get-BundledPartOrder -Parts @('m.nupkg.part2', 'm.nupkg.part10', 'm.nupkg.part1', 'm.nupkg.part3', 'm.nupkg.part4',
            'm.nupkg.part5', 'm.nupkg.part6', 'm.nupkg.part7', 'm.nupkg.part8', 'm.nupkg.part9') |
            Select-Object -Last 1 | Should -Be 'm.nupkg.part10'
    }
    It 'refuse un morceau manquant, en double ou sans numero' {
        { Get-BundledPartOrder -Parts @('m.nupkg.part01', 'm.nupkg.part03') } | Should -Throw
        { Get-BundledPartOrder -Parts @('m.nupkg.part01', 'm.nupkg.part01') } | Should -Throw
        { Get-BundledPartOrder -Parts @('m.nupkg.part01', 'm.nupkg') } | Should -Throw
    }
    It 'accepte un fichier unique' {
        Get-BundledPartOrder -Parts @('m.1.0.nupkg') | Should -Be 'm.1.0.nupkg'
    }
}

Describe 'Decoupage et recollage' {
    It 'recolle exactement le fichier d origine et calcule son SHA512' {
        $src = Join-Path $TestDrive 'split/src.nupkg'
        New-FakeNupkg -Path $src
        $out = Join-Path $TestDrive 'split/out'
        $parts = Split-BundledPackage -Path $src -Destination $out -BaseName 'fake.1.2.3' -PartSize 300
        $parts.Count | Should -BeGreaterThan 2
        $parts[0] | Should -Be 'fake.1.2.3.nupkg.part01'
        foreach ($p in $parts) { (Get-Item (Join-Path $out $p)).Length | Should -BeLessOrEqual 300 }
        $joined = Join-Path $TestDrive 'split/joined.nupkg'
        $hash = Join-BundledPackageParts -Paths @($parts | ForEach-Object { Join-Path $out $_ }) -Destination $joined
        $hash | Should -Be (Get-FileSha512Base64 -Path $src)
        (Get-FileHash $joined).Hash | Should -Be (Get-FileHash $src).Hash
    }
    It 'petit paquet : un seul fichier sans numero' {
        $src = Join-Path $TestDrive 'split2/src.nupkg'
        New-FakeNupkg -Path $src
        $parts = Split-BundledPackage -Path $src -Destination (Join-Path $TestDrive 'split2/out') -BaseName 'fake.1.2.3' -PartSize 10MB
        $parts | Should -Be @('fake.1.2.3.nupkg')
    }
}

Describe 'Metadonnees NuGet et noms encodes' {
    It 'ignore les fichiers propres a NuGet' {
        foreach ($n in @('_rels/.rels', '[Content_Types].xml', 'package/services/metadata/core-properties/a.psmdcp', 'Fake.nuspec')) {
            Test-NupkgMetadataEntry -EntryName $n | Should -BeTrue -Because $n
        }
        foreach ($n in @('Fake.psd1', 'bin/x.dll', 'Public/package.ps1', 'docs/a.nuspec')) {
            Test-NupkgMetadataEntry -EntryName $n | Should -BeFalse -Because $n
        }
    }
    It 'decode les noms encodes sans toucher au +' {
        ConvertFrom-NupkgEntryName -EntryName 'Public/Un%20Fichier.ps1' | Should -Be 'Public/Un Fichier.ps1'
        ConvertFrom-NupkgEntryName -EntryName 'a+b.txt' | Should -Be 'a+b.txt'
    }
    It 'refuse une entree qui sortirait du dossier (zip slip)' {
        $src = Join-Path $TestDrive 'slip/evil.nupkg'
        New-FakeNupkg -Path $src -Extra @{ '../evil.txt' = 'x' }
        { Expand-NupkgModule -Path $src -Destination (Join-Path $TestDrive 'slip/out') } | Should -Throw '*hors du dossier*'
        Test-Path (Join-Path $TestDrive 'slip/evil.txt') | Should -BeFalse
    }
}

Describe 'Test-BundledExtractionNeeded' {
    It 'decompresse si rien n est decompresse ou si la version differe' {
        Test-BundledExtractionNeeded -ExtractedVersion '' -PackageVersion '25.2.61' | Should -BeTrue
        Test-BundledExtractionNeeded -ExtractedVersion 'abc' -PackageVersion '25.2.61' | Should -BeTrue
        Test-BundledExtractionNeeded -ExtractedVersion '25.2.38' -PackageVersion '25.2.61' | Should -BeTrue
        Test-BundledExtractionNeeded -ExtractedVersion '25.3.0' -PackageVersion '25.2.61' | Should -BeTrue -Because 'toujours la version embarquee'
    }
    It 'ne refait rien si la bonne version est deja decompressee' {
        Test-BundledExtractionNeeded -ExtractedVersion '25.2.61' -PackageVersion '25.2.61' | Should -BeFalse
        Test-BundledExtractionNeeded -ExtractedVersion '1.0' -PackageVersion 'illisible' | Should -BeFalse
    }
}

Describe 'Install-BundledPackage' {
    It 'recolle, verifie et decompresse sans les metadonnees, une seule fois' {
        $deps = New-FakeDependencies -Root (Join-Path $TestDrive 'ok')
        Test-BundledPackageAvailable -PackagesPath (Join-Path $deps 'packages') -Name 'Fake' | Should -BeTrue
        @(Get-BundledPackagesToExtract -DependenciesPath $deps -Names 'Fake').Count | Should -Be 1
        $psd1 = Install-BundledPackage -DependenciesPath $deps -Name 'Fake'
        $psd1 | Should -Be (Join-Path $deps 'Fake/1.2.3/Fake.psd1')
        $dir = Join-Path $deps 'Fake/1.2.3'
        Test-Path (Join-Path $dir 'Public/Un Fichier.ps1') | Should -BeTrue
        foreach ($meta in @('_rels', '[Content_Types].xml', 'package', 'Fake.nuspec')) {
            Test-Path -LiteralPath (Join-Path $dir $meta) | Should -BeFalse -Because $meta
        }
        @(Get-ChildItem (Join-Path $deps 'Fake') -Force).Name | Should -Be @('1.2.3') -Because 'aucun dossier .partial'
        @(Get-BundledPackagesToExtract -DependenciesPath $deps -Names 'Fake').Count | Should -Be 0
    }
    It 'REFUSE un paquet dont l empreinte ne correspond pas (rien n est decompresse)' {
        $deps = New-FakeDependencies -Root (Join-Path $TestDrive 'bad') -Sha512 $script:GoodHash
        { Install-BundledPackage -DependenciesPath $deps -Name 'Fake' } | Should -Throw '*REFUSE*'
        Test-Path (Join-Path $deps 'Fake/1.2.3') | Should -BeFalse
        @(Get-ChildItem (Join-Path $deps 'Fake') -Force -ErrorAction SilentlyContinue).Count | Should -Be 0
    }
    It 'REFUSE un morceau abime' {
        $deps = New-FakeDependencies -Root (Join-Path $TestDrive 'corrupt')
        $part = Join-Path $deps 'packages/fake.1.2.3.nupkg.part02'
        $bytes = [System.IO.File]::ReadAllBytes($part); $bytes[0] = $bytes[0] -bxor 0xFF
        [System.IO.File]::WriteAllBytes($part, $bytes)
        { Install-BundledPackage -DependenciesPath $deps -Name 'Fake' } | Should -Throw '*REFUSE*'
    }
    It 'morceau manquant : paquet indisponible' {
        $deps = New-FakeDependencies -Root (Join-Path $TestDrive 'missing')
        Remove-Item (Join-Path $deps 'packages/fake.1.2.3.nupkg.part02')
        Test-BundledPackageAvailable -PackagesPath (Join-Path $deps 'packages') -Name 'Fake' | Should -BeFalse
        { Install-BundledPackage -DependenciesPath $deps -Name 'Fake' } | Should -Throw '*manquant*'
    }
    It 'nouvelle version livree : redecompresse et supprime l ancienne' {
        $root = Join-Path $TestDrive 'upgrade'
        $deps = New-FakeDependencies -Root $root -Version '1.0.0'
        $null = Install-BundledPackage -DependenciesPath $deps -Name 'Fake'
        Remove-Item (Join-Path $deps 'packages') -Recurse -Force
        $deps = New-FakeDependencies -Root $root -Version '2.0.0'
        @(Get-BundledPackagesToExtract -DependenciesPath $deps -Names 'Fake').Version | Should -Be '2.0.0'
        $null = Install-BundledPackage -DependenciesPath $deps -Name 'Fake'
        @(Get-ChildItem (Join-Path $deps 'Fake') -Force).Name | Should -Be @('2.0.0')
    }
    It 'decompresse aussi en arriere-plan (runspace) avec progression' {
        $deps = New-FakeDependencies -Root (Join-Path $TestDrive 'async')
        $job = Start-BundledPackageInstallAsync -DependenciesPath $deps -Name 'Fake'
        try {
            $null = $job.Handle.AsyncWaitHandle.WaitOne(30000)
            $out = @($job.Ps.EndInvoke($job.Handle))
            $job.Ps.Streams.Error.Count | Should -Be 0
            $out[-1] | Should -Be (Join-Path $deps 'Fake/1.2.3/Fake.psd1')
            $job.Sync.Percent | Should -Be 100
            @($job.Sync.Messages).Count | Should -BeGreaterThan 0
        }
        finally { $job.Ps.Dispose() }
    }
}

Describe 'Chargement des modules embarques' {
    AfterEach { Remove-Module Fake -Force -ErrorAction SilentlyContinue }

    It 'place Dependencies en tete de PSModulePath sans doublon' {
        $sep = [System.IO.Path]::PathSeparator
        $r = Get-PrefixedModulePath -Current ('/opt/a' + $sep + '/outil/Deps/' + $sep + '/opt/b') -Prefix '/outil/Deps'
        $r | Should -Be ('/outil/Deps' + $sep + '/opt/a' + $sep + '/opt/b')
        Get-PrefixedModulePath -Current '' -Prefix '/outil/Deps' | Should -Be '/outil/Deps'
    }
    It 'charge la version embarquee par chemin complet' {
        $deps = New-FakeDependencies -Root (Join-Path $TestDrive 'load')
        $r = Import-BundledModule -Name 'Fake' -Version '1.2.3' -DependenciesPath $deps
        $r.Source | Should -Be 'bundled'
        $r.Version | Should -Be '1.2.3'
        $r.Path | Should -Be (Join-Path $deps 'Fake/1.2.3/Fake.psd1')
        (Get-Module Fake).ModuleBase | Should -Be (Join-Path $deps 'Fake/1.2.3')
    }
    It 'avec -NoExtract, ne decompresse pas et passe au secours' {
        $deps = New-FakeDependencies -Root (Join-Path $TestDrive 'noextract')
        Mock Get-Module -ParameterFilter { $ListAvailable } { }
        $r = Import-BundledModule -Name 'Fake' -Version '1.2.3' -DependenciesPath $deps -NoExtract
        $r.Source | Should -Be 'none'
        $r.PackageError | Should -Match 'non decompressee'
        Test-Path (Join-Path $deps 'Fake/1.2.3') | Should -BeFalse
    }
    It 'paquet abime : secours sur la version du PC, signale' {
        $deps = New-FakeDependencies -Root (Join-Path $TestDrive 'fallback') -Sha512 $script:GoodHash
        # Module "installe sur le PC" (hors du dossier Dependencies)
        $sysDir = Join-Path $TestDrive 'pc/Fake/0.9.0'
        New-Item -ItemType Directory -Path $sysDir -Force | Out-Null
        "@{ ModuleVersion = '0.9.0'; RootModule = 'Fake.psm1' }" | Set-Content (Join-Path $sysDir 'Fake.psd1')
        "function Get-Fake { '0.9.0' }" | Set-Content (Join-Path $sysDir 'Fake.psm1')
        $sysPath = Join-Path $sysDir 'Fake.psd1'
        Mock Get-Module -ParameterFilter { $ListAvailable } {
            [pscustomobject]@{ Name = 'Fake'; Version = [version]'0.9.0'; ModuleBase = (Split-Path $sysPath); Path = $sysPath }
        }
        $messages = [System.Collections.Generic.List[string]]::new()
        $r = Import-BundledModule -Name 'Fake' -Version '1.2.3' -DependenciesPath $deps -Log { param($Message, $Level) $messages.Add("$Level $Message") }
        $r.Source | Should -Be 'system'
        $r.Version | Should -Be '0.9.0'
        $r.PackageError | Should -Match 'REFUSE'
        ($messages -join "`n") | Should -Match "ERROR Paquet du module Fake endommage"
        ($messages -join "`n") | Should -Match 'WARN'
    }
    It 'erreur faite d''espaces (valeur parasite) : charge quand meme le projet' {
        $deps = New-FakeDependencies -Root (Join-Path $TestDrive 'blank')
        Install-BundledPackage -DependenciesPath $deps -Name 'Fake' | Out-Null
        $r = Import-BundledModule -Name 'Fake' -Version '1.2.3' -DependenciesPath $deps -NoExtract -KnownPackageError '   '
        $r.Source | Should -Be 'bundled'
        $r.PackageError | Should -BeNullOrEmpty
    }
    It 'erreur signalee mais bonne version sur le disque : charge le projet' {
        $deps = New-FakeDependencies -Root (Join-Path $TestDrive 'known')
        Install-BundledPackage -DependenciesPath $deps -Name 'Fake' | Out-Null
        $messages = [System.Collections.Generic.List[string]]::new()
        $r = Import-BundledModule -Name 'Fake' -Version '1.2.3' -DependenciesPath $deps -NoExtract `
            -KnownPackageError 'prechauffage interrompu' -Log { param($Message, $Level) $messages.Add("$Level $Message") }
        $r.Source | Should -Be 'bundled'
        ($messages -join "`n") | Should -Match 'WARN .*prechauffage interrompu'
    }
    It 'erreur signalee et rien sur le disque : secours avec un detail non vide' {
        $deps = New-FakeDependencies -Root (Join-Path $TestDrive 'knownmissing')
        Mock Get-Module -ParameterFilter { $ListAvailable } { }
        $r = Import-BundledModule -Name 'Fake' -Version '1.2.3' -DependenciesPath $deps -NoExtract -KnownPackageError 'Paquet REFUSE'
        $r.Source | Should -Be 'none'
        $r.PackageError | Should -Be 'Paquet REFUSE'
    }
    It 'ni paquet ni version du PC : echec explicite' {
        $deps = Join-Path $TestDrive 'vide/Dependencies'
        New-Item -ItemType Directory -Path $deps -Force | Out-Null
        Mock Get-Module -ParameterFilter { $ListAvailable } { }
        $r = Import-BundledModule -Name 'Fake' -Version '' -DependenciesPath $deps
        $r.Source | Should -Be 'none'
        $r.Error | Should -Match 'Re-telechargez'
    }
}

Describe 'Module MilestonePSTools reel (Windows)' {
    It 'decompresse le vrai paquet du depot et charge la version 25.2.61' -Skip:(-not ($script:IsWin -and $script:RealPartsPresent)) {
        $repoDeps = Join-Path (Split-Path -Parent $PSScriptRoot) 'Dependencies'
        # Hors de $TestDrive : une fois le module charge, Windows verrouille ses DLL
        # (impossible de les decharger), et Pester echouerait en vidant $TestDrive.
        $root = Join-Path ([IO.Path]::GetTempPath()) ("MT_RealModule_" + [guid]::NewGuid().ToString('N'))
        $deps = Join-Path $root 'Dependencies'
        New-Item -ItemType Directory -Path $deps -Force | Out-Null
        try {
            Copy-Item -Path (Join-Path $repoDeps 'packages') -Destination $deps -Recurse
            $r = Import-BundledModule -Name 'MilestonePSTools' -Version '25.2.61' -DependenciesPath $deps
            $r.Source | Should -Be 'bundled'
            "$((Get-Module MilestonePSTools).Version)" | Should -Be '25.2.61'
            # v5.8.1 : statistiques d'usage coupees, verifie sur le vrai module
            (Get-VmsModuleConfig).ApplicationInsights.Enabled | Should -BeFalse
        }
        finally {
            Remove-Module MilestonePSTools -Force -ErrorAction SilentlyContinue
            # Nettoyage au mieux : les DLL chargees restent verrouillees jusqu'a la fin du processus
            Remove-Item $root -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

Describe 'Invoke-BundledModuleWarmup' {
    It 'lit toutes les DLL du module et signale la progression' {
        $dir = Join-Path $TestDrive 'warm'
        New-Item -ItemType Directory -Path (Join-Path $dir 'bin') -Force | Out-Null
        [System.IO.File]::WriteAllBytes((Join-Path $dir 'a.dll'), (New-Object byte[] 2048))
        [System.IO.File]::WriteAllBytes((Join-Path $dir 'bin/b.dll'), (New-Object byte[] 4096))
        Set-Content -Path (Join-Path $dir 'readme.txt') -Value 'x'
        $script:WarmSteps = [System.Collections.Generic.List[int]]::new()
        $n = Invoke-BundledModuleWarmup -Path $dir -Progress { param($s, $p) $script:WarmSteps.Add($p) }
        $n | Should -Be 2
        $script:WarmSteps[-1] | Should -Be 100
    }
}
