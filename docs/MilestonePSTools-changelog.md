# Suivi du module MilestonePSTools (dépendance de Milestone XTool)

> Aide-mémoire tenu à jour pour le développement. Source : https://milestonepstools.com/changelog/
> (relevé le 14/12/2026). Résumé en français des versions **23.2.1 → vNext**, avec, pour chaque point,
> l'impact sur Milestone XTool. Le changelog officiel fait foi.
> Dépôt officiel du module : https://github.com/milestonesys/MilestonePSTools (Apache 2.0).
> Catalogue de toutes les commandes et idées de fonctionnalités : [MilestonePSTools-capacites.md](MilestonePSTools-capacites.md).

## Où en est l'outil

| Élément | Valeur |
|---|---|
| Version **embarquée** (toujours chargée) | **25.2.61** — `Dependencies/packages/manifest.json` (source unique) |
| Dernière version publiée du module | **25.2.61** (14/05/2026) |
| Version en préparation (vNext) | correctif ImportExcel embarqué, `-ClientSecretType` sur les fournisseurs de connexion |
| Version minimale réelle pour toutes les actions | **24.2.12** (première version avec `*-VmsAlarmDefinition`) |

## Règle de montée de version du module embarqué

L'outil n'accepte plus de « fourchette » : il charge **une seule** version, celle du manifeste.
Pour en changer :

1. Lire ci-dessous (et le changelog officiel) tout ce qui change entre la version embarquée et la nouvelle, en particulier les lignes **Cassant**, renommages et changements de valeurs par défaut.
2. Lancer `tools/Update-BundledModules.ps1 -Name MilestonePSTools -Version <x.y.z>` : téléchargement, vérification de l'empreinte SHA-512 publiée par la Gallery, découpage en morceaux ≤ 45 Mo, réécriture du manifeste, suppression des anciens morceaux.
3. Tester **toutes** les actions sur un vrai serveur XProtect (au minimum : inventaire Excel, captures, alarmes en masse, tableau de bord), et la décompression au premier démarrage.
4. Mettre à jour le tableau « Où en est l'outil » ci-dessus, le README (section « Module embarqué ») et le CHANGELOG ; committer le manifeste **et** les morceaux ensemble.
5. Ne jamais monter de version majeure (26.x…) sans relire les changements cassants : c'est précisément ce que l'embarquement protège.

## Points qui concernent directement l'outil

| Version | Changement | Impact pour Milestone XTool |
|---|---|---|
| 25.2.61 | `Get-VmsCameraReport` : correction d'une *race condition* qui vidait au hasard `MediaDatabaseBegin/End`, `ActualRetentionDays` et les mots de passe (`-IncludePlainTextPasswords`) | Inventaire Excel : colonnes parfois vides avec les versions antérieures → 25.2.61 embarquée |
| 25.2.61 | `Get-VmsCameraReport` : `ConfiguredRecordedResolution/Codec/FPS` étaient vides ; `Get-VmsCameraStream` : `RecordingTrack`, `Recorded` vides et `PlaybackDefault` toujours faux | Colonnes de flux de l'inventaire fiables seulement à partir de 25.2.61 |
| 25.2.61 | `-IncludeRetentionInfo` tient compte des *Evidence Locks* ; nouvelles colonnes `HasEvidenceLock`, `OldestVideoInRetentionWindow` | Rétention plus juste ; colonnes à proposer dans l'inventaire |
| 25.2.38 | `Get-VmsCameraStream` / `Set-VmsCameraStream` réécrits : **nettement plus rapides** | Inventaire plus rapide avec cette version |
| 25.2.38 | `Get-ItemState` : paramètre **`-Timeout`** (1 min par défaut), ajoute `Name`, `ItemType`, `Id`, n'inclut plus les événements | État des caméras : plus de blocage si l'Event Server ne répond pas ; noms disponibles directement |
| 25.2.21 | `Get-VmsHardware` : nouveau `-EnableFilter`, **par défaut seulement le matériel activé** | Le tableau de bord doit passer `-EnableFilter All` pour garder modèle/IP des caméras désactivées |
| 25.2.16 | `New-VmsAlarmDefinition` / `Set-VmsAlarmDefinition` : `EnabledBy`/`DisabledBy` corrigés, `SmartMap`/`RelatedMap` plus obligatoires | Alarmes en masse plus fiables à partir de 25.2.16 |
| 25.2.1 | `-AcceptEula` de `Connect-ManagementServer` / `Connect-Vms` ne fait plus rien ; `Get-MipSdkEula` et `Invoke-MipSdkEula` supprimés | Ne jamais appeler ces deux commandes ; garder `-AcceptEula` est sans danger |
| 25.1.50 | Télémétrie : nom de commande envoyé une fois par session si activée (voir `about_Telemetry`) | Coupée par l'outil depuis la 5.8.1 (`Disable-ModuleTelemetry`) |
| 25.1.50 | `Get-AlarmDefinition` devient un alias de `Get-VmsAlarmDefinition` | Utiliser le nom `Vms` |
| 25.1.39 | **Renommages** (anciens noms = alias avec avertissement) : `Get-LicenseDetails` → `Get-VmsLicenseDetails`, `Get-LicensedProducts` → `Get-VmsLicensedProducts`, `Get-LicenseInfo` → `Get-VmsLicenseInfo`, `Get-LicenseOverview` → `Get-VmsLicenseOverview` | L'outil doit appeler les noms `Vms` (repli sur l'ancien nom avant 25.1.39) |
| 25.1.39 | **Cassant** : `Invoke-LicenseActivation` et `Get-ValueDisplayName` supprimés | Non utilisés par l'outil |
| 25.1.39 | `Get-CameraSetting` & co obsolètes → `Get-VmsDeviceGeneralSetting` / `Get-VmsDeviceStreamSetting` | Ne pas les utiliser dans le nouveau code |
| 25.1.3 | **Cassant** : alias `Add-User`, `Get-Role`, `Get-User`, `Remove-User`, `Get-Metadata` supprimés | Non utilisés |
| 25.1.3 | Délais de connexion OAuth configurables (`[MilestonePSTools.Connection.ChannelSettings+Timeouts]`) | Piste si les connexions SSO expirent |
| 24.2.12 | **Nouvelles commandes** `New/Get/Set/Remove-VmsAlarmDefinition` | **Minimum absolu** pour l'action « Alarmes en masse » |
| 24.2.1 | `Get-Snapshot -LocalTimeStamp` corrigé (heure locale dans les noms de fichier) | — |
| 24.1.30 | `-IncludeChildSites` corrigé (architecture fédérée) | Préalable au support multi-sites |
| 24.1.9 / 24.1.27 | `Export-VmsHardware` / `Import-VmsHardware` réécrits (CSV propre, `.xlsx` détaillé, `-UpdateExisting`) | Alternative possible à une partie de l'inventaire maison |
| 24.1.6 | `Get-VmsDevice` / `Set-VmsDevice` (tous types d'équipements), `Get-VmsParentItem` | Utile pour simplifier les parcours matériel → caméra |
| 24.1.5 | `Get-Vms<Type>` pour tous les équipements ; `Get-Camera` & co deviennent des alias | Utiliser `Get-VmsCamera` (fait pour l'action PTZ) |
| 23.3.51 | Télémétrie activée par défaut | Voir 25.1.50 |
| 23.3.33 | Journaux MIP SDK dans `C:\ProgramData\Milestone\MIPSDK\MilestonePSTools<date>.log` | **À joindre au pack diagnostic** en cas de problème de connexion |
| 23.3.33 | `Get-VmsCameraReport` : `PrivacyMaskEnabled` corrigé | — |
| 23.3.4 | `Get-Snapshot` échouait sur du H.265 sans décodage matériel | Captures noires/échouées sur caméras H.265 avec les versions plus anciennes |
| 23.3.1 | `Select-Camera` et `-ShowDialog` lèvent une erreur hors session interactive | Ne jamais les appeler depuis le moteur d'arrière-plan |
| 23.2.2 | `Connect-Vms` et profils de connexion (`Get/Set/Remove-VmsConnectionProfile`) | Piste pour les « serveurs récents » |
| 23.2.1 | `Get-VmsCameraReport` plantait avec un serveur d'enregistrement sans caméra | Minimum historique |

## Pistes pour plus tard

- **ImportExcel embarqué** : la version vNext mentionne un module ImportExcel *embarqué* dans MilestonePSTools. À vérifier à sa sortie : l'outil pourrait ne plus avoir à l'installer séparément.
- **Nouvelles versions du module** : à chaque nouvelle version, relire ce fichier et appliquer la « Règle de montée de version » ci-dessus.
- **`Get-VmsLicenseOverview`** : une seule commande pourrait remplacer `Get-VmsLicensedProducts` + `Get-VmsLicenseDetails`.
