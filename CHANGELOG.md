# Release Notes

## v5.8.1
> Quatre corrections de l'audit : alarmes en masse, liste des caméras, statistiques d'usage, mots de passe exportés.

- **Alarmes en masse, alarme de test** : avant de créer les alarmes, l'outil en crée une temporaire pour vérifier l'événement choisi. Sa suppression demandait une confirmation que l'outil ne donnait pas. Elle est maintenant supprimée sans question, puis l'outil relit le serveur pour vérifier. Si elle est encore là, il vous donne son nom. À contrôler une fois sur vos serveurs : supprimez les définitions d'alarme dont le nom commence par `__mt_preflight_`.
- **Alarmes en masse, noms en double** : la confirmation signale les noms déjà présents sur le serveur ou répétés dans la liste. Vous restez libre de continuer.
- **Liste des caméras** : la colonne du nom est plus large. Un texte trop long se lit en entier au survol, et le nom reste visible quand on fait défiler le tableau sur un petit écran.
- **Statistiques d'usage** : l'envoi à Azure par le module MilestonePSTools est coupé, dans l'outil seulement.
- **Mots de passe exportés** : un avertissement s'affiche dès que la case est cochée. Ils sont lisibles dans le fichier HTML malgré le masque.

## v5.8.0
> L'outil a maintenant **son icône**, et un lanceur au nom simple : **`MilestoneXTool.bat`**.

- **Icône** : un objectif de caméra et un voyant orange « caméra active », sur le bleu de l'outil. Elle apparaît dans le coin des fenêtres, dans la barre des tâches (à la place de l'icône PowerShell) et sur l'écran de démarrage.
- **Raccourci `MilestoneXTool`** avec l'icône, créé automatiquement dans le dossier de l'outil au démarrage. Un `.bat` ne peut pas avoir d'icône (limite de Windows) : c'est le raccourci qui la porte.
- **Raccourci sur le Bureau** à la demande : ⚙ Paramètres → À propos → « Raccourci sur le Bureau ».
- Les raccourcis se **réparent tout seuls** : après une mise à jour, le dossier change de nom avec la version, et l'outil remet le raccourci à jour au démarrage suivant. Un raccourci du Bureau qui vise une autre installation toujours présente n'est jamais modifié.
- **Lanceur renommé** : `MilestoneXTool.bat` (au lieu de `Demarrer Milestone XTool.bat`).
- La vérification d'une archive de mise à jour accepte désormais n'importe quel lanceur `.bat` : un futur renommage n'empêchera plus la mise à jour automatique.
- ⚠️ **Installation à faire à la main** depuis une 5.7.x : télécharger `MilestoneXTool-5.8.0.zip`, le décompresser, recopier le dossier `UserData` (paramètres et préréglages). La mise à jour automatique d'une 5.7.x refusera cette version, à cause du nouveau nom du lanceur.

## v5.7.3
> Nettoyage après le renommage : plus de « Milestone Toolkit » dans les noms internes de l'outil.

- Journaux : `Logs/MilestoneXTool_AAAA-MM-JJ.log`. Les anciens journaux (`MilestoneToolkit_…`) restent dans le pack diagnostic et sont supprimés après 30 jours, comme avant.
- Serveurs mémorisés dans le profil Windows : `%LOCALAPPDATA%\MilestoneXTool`. L'ancienne liste est reprise automatiquement, rien n'est perdu.
- Dossiers temporaires, compte rendu de mise à jour et identifiant réseau de l'outil renommés.
- **Un seul lanceur** : `Demarrer Milestone XTool.bat`. L'ancien relais `Demarrer Milestone Toolkit.bat` est supprimé automatiquement au démarrage (refaites un raccourci qui pointait dessus).
- Les releases ne contiennent plus que `MilestoneXTool-<version>.zip`. Les versions 5.7.0 et antérieures ne peuvent plus se mettre à jour toutes seules : installez la dernière version à la main.

## v5.7.2
> Le dépôt GitHub s'appelle maintenant **MilestoneXTool** : l'outil utilise directement cette adresse.

- Vérification et téléchargement des mises à jour sur `github.com/tonym1109/MilestoneXTool`. L'ancienne adresse (`MilestonePSTools`) reste acceptée : GitHub la redirige vers la nouvelle.
- Lien « Projet » de la fenêtre À propos et liens du README mis à jour.

## v5.7.1
> L'outil s'appelle maintenant **Milestone XTool**. La version apparaît dans les noms de fichiers et suit les mises à jour.

### Nouveau nom
- **Milestone XTool** dans les fenêtres, les rapports et la documentation.
- Lanceur : **`Demarrer Milestone XTool.bat`**. L'ancien `Demarrer Milestone Toolkit.bat` reste livré et relaie vers le nouveau : les raccourcis existants continuent de fonctionner.
- Préparation du renommage du dépôt GitHub : l'outil accepte les mises à jour sous l'ancien et le nouveau nom.

### Version dans les noms
- Le ZIP de la release (`MilestoneXTool-5.7.1.zip`) contient un dossier **`MilestoneXTool-5.7.1`**.
- Rapports : `Inventaire_2026-12-16_1430_v5.7.1.html` : on sait avec quelle version un rapport client a été produit.
- Packs diagnostic : `Diagnostic_2026-12-16_1430_v5.7.1.zip`.
- Titre de la fenêtre : « Milestone XTool 5.7.1 ».
- **Après une mise à jour depuis l'outil**, un dossier nommé `…-5.7.1` est renommé avec la nouvelle version (s'il est ouvert ailleurs, il garde son nom, sans erreur). Un dossier nommé autrement n'est jamais renommé.
- Un dossier de sortie choisi **dans** le dossier de l'outil est enregistré en chemin relatif : il suit le dossier renommé.

## v5.7.0
> Nouvelle action : copier les paramètres de flux d'une caméra modèle vers une ou plusieurs caméras. Icône de copie à côté de chaque valeur des fiches.

### Copie des paramètres de flux
- Page **Caméras** : sélectionnez la caméra modèle, puis **Copier ses flux…** dans sa fiche. Un bandeau orange apparaît.
- Sélectionnez les caméras cibles dans la liste (Ctrl+clic, Maj+clic, Ctrl+A), choisissez quoi copier, puis **Appliquer à N caméra(s)**.
  - **Réglages des flux** : codec, résolution, images/s, débit, GOP… (onglet Paramètres du Management Client).
  - **Organisation des flux** : flux actifs, flux du direct par défaut, flux enregistré, mode du direct (onglet Flux).
- Caméras de modèles différents : seul ce qui est **compatible** est copié. Un réglage absent de la caméra cible, ou une valeur qu'elle ne propose pas (ex. résolution 4K sur une caméra 1080p), est ignoré et signalé.
- Jamais copiés : adresses multicast, identifiants, mots de passe, stockage embarqué (propres à chaque caméra).
- Confirmation obligatoire avant l'écriture, avec le nombre de caméras et de réglages ; le **mode simulation** montre ce qui changerait sans rien modifier.
- Après l'écriture, les flux sont **relus** : un réglage refusé ou arrondi par la caméra est marqué en erreur.
- **Rapport** (HTML par défaut) : une ligne par réglage, avec la valeur **avant** et **après**, et le résultat (appliqué, ignoré, erreur). La colonne « Avant » permet de revenir en arrière à la main.
- Page **Modifications** : nouvelle carte qui explique la marche à suivre et ouvre la page Caméras.

### Fiches caméra et périphérique
- Une petite **icône de copie** à côté de chaque valeur (nom, modèle, serveur, IP, MAC, périphérique, dates…) : un clic copie **cette valeur seule**, l'icône devient une coche verte un instant.
- Le bouton « Copier » (qui copiait toute la fiche) est retiré. Pas d'icône devant une valeur vide.

## v5.6.1
> Rapport HTML plus lisible, format choisi au moment de l'export, serveur pré-rempli à la connexion.

### Rapport HTML
- Le tableau défile horizontalement, avec l'en-tête et la première colonne figés. Les cellules restent sur une ligne (seuls les textes longs reviennent à la ligne), ce qui évite les lignes très hautes.
- Bouton **Colonnes** : masquer ou afficher des colonnes dans la page.
- Les **mots de passe** de l'inventaire sont masqués (••••••). La case « Afficher les mots de passe » les révèle. Ils restent présents dans le fichier : ne le transmettez qu'à des personnes autorisées.
- Bouton **Imprimer / PDF** (paysage), clic sur une capture pour l'agrandir, en-têtes lisibles (« Modèle », « Serveur d'enregistrement », « Mot de passe »).

### Format des rapports
- La fenêtre de l'inventaire propose maintenant **HTML / Excel / CSV**. Le choix est retenu pour les exports suivants.
- La page **Exports** affiche aussi ces cases, synchronisées avec Paramètres. Au moins un format reste toujours coché.

### Connexion
- La case « Serveur » n'est plus vide : serveurs déjà utilisés, sinon **localhost**.
- Le serveur choisi dans le **dialogue Milestone** est maintenant retenu.
- L'historique des serveurs est aussi gardé dans le profil Windows (%LOCALAPPDATA%\MilestoneToolkit). Il survit ainsi à une installation dans un nouveau dossier.
- Connexion automatique après **1 seconde** au lieu de 3.

## v5.6.0
> Rapports HTML livrables au client par défaut, vue Périphériques, état des caméras plus fiable, filtres En ligne / État inconnu.

### Rapports
- Toutes les actions qui produisaient un CSV ou un Excel créent maintenant par défaut un **rapport HTML** à remettre au client. C'est un seul fichier, qui s'ouvre dans un navigateur et s'imprime en PDF. Il contient l'en-tête (société, serveur, date), des cartes de synthèse, un tri par colonne, une recherche, une case « Problèmes uniquement » et des lignes colorées par gravité. Actions concernées : inventaire (captures incluses dans le fichier), état détaillé, rétention, dates et statistiques d'enregistrement, contenu des dossiers, « Exporter la liste ».
- **Paramètres > Formats des rapports** : cases HTML / Excel / CSV, plusieurs à la fois si besoin. HTML seul est coché par défaut.

### Caméras et périphériques
- Une caméra active absente de l'Event Server n'est plus affichée « État inconnu » si elle fonctionne. L'outil demande alors son état à son serveur d'enregistrement, comme « État détaillé ». La fiche précise « lu sur le serveur d'enregistrement » et, le cas échéant, « n'enregistre pas en ce moment ».
- Nouveaux **points d'attention** :
  - caméras restées à l'état inconnu (avec un lien vers la liste filtrée) ;
  - caméras absentes de l'Event Server, avec le nombre de celles qui n'enregistrent pas.
- Page Caméras : nouveaux filtres **En ligne** et **État inconnu**.
- Nouvelle vue **Périphériques** (« Boîtier » devient « Périphérique », le terme Milestone) :
  - une ligne par périphérique, avec son état calculé d'après ses caméras (en ligne, partiellement hors ligne, hors ligne, inconnu) ;
  - sa fiche donne le modèle, le serveur, l'IP, la MAC et la liste de ses caméras ;
  - la recherche trouve aussi un périphérique par le nom d'une de ses caméras ;
  - le lien d'un modèle dans la carte Matériel ouvre cette vue.

### Corrections
- **Groupes par modèle** : l'erreur « A device group with the name … already exist » laissait le classement incomplet. Le groupe existant n'était pas retrouvé quand le nom du modèle contenait `[ ]`, `*`, `?` ou des espaces en trop. La comparaison est maintenant exacte et, si le serveur signale que le groupe existe déjà, l'outil le relit et l'utilise.
- **Caméras traitées en même temps** : le texte d'aide précise les actions concernées (captures, statistiques, inventaire, MAC). Le réglage est aussi transmis explicitement aux actions.

## v5.5.2
> Mise à jour directe plus fiable : fichier joint à la release, reprise après coupure, progression en Mo.

- Corrigé : la mise à jour directe échouait si la connexion était coupée pendant le téléchargement (« connexion fermée par l'hôte distant »). Elle téléchargeait l'archive générée à la volée par GitHub, sans taille annoncée et sans reprise, en une seule tentative.
- Chaque release contient maintenant un fichier `MilestoneToolkit-<version>.zip` avec sa propre empreinte (`sha256-asset`). L'outil le télécharge en 4 tentatives au plus, en reprenant là où la coupure a eu lieu, puis en secours via BITS (service de transfert de Windows). L'empreinte SHA256 reste obligatoire.
- Le bouton affiche la progression (« Téléchargement : 45 / 118 Mo »). Après un échec, il propose « Réessayer » ; après un deuxième, le lien de téléchargement. Le détail (Mo reçus, serveur, erreur) est dans « Voir les détails » et dans le journal.
- Les versions 5.5.0 et 5.5.1 ont encore l'ancien téléchargement : installez cette 5.5.2 à la main.

## v5.5.1
> Inventaire Excel beaucoup plus rapide, et le fichier Excel est de nouveau créé sur un poste sans Excel.

- Inventaire : les colonnes de base (nom, fabricant, modèle, IP, MAC, firmware, serveur, utilisateur, mot de passe) sont lues directement, plusieurs boîtiers à la fois, avec une ligne de progression « Lecture des boîtiers : X / Y ». Avant, l'outil passait par une fonction du module Milestone qui chargeait toute la configuration et lisait les flux caméra par caméra : 4 minutes pour 439 caméras. L'ancienne méthode reste en secours.
- Corrigé : sur un poste sans Excel, le fichier .xlsx n'était pas créé (« aucun fichier de module valide ») : le module ImportExcel fourni avec l'outil était désigné par son dossier de version au lieu de son manifeste. Concerne l'inventaire, « Contenu des groupes » et « Exporter la liste » de la page Caméras.

## v5.5.0
> Carte « Matériel » par modèle, fiche caméra avec IP / modèle / MAC, et mise à jour directe depuis l'outil.

### Accueil
- Nouvelle carte **Matériel** : nombre de boîtiers actifs et de modèles. Un clic ouvre le détail par modèle (boîtiers, caméras actives, hors ligne, serveurs) avec un lien « Voir les caméras » qui filtre la page Caméras sur ce modèle.
- Le rapport HTML de l'analyse contient la même section « Matériel par modèle ».
- L'analyse lit l'**adresse MAC** de chaque boîtier actif (plusieurs à la fois). Case « Adresses MAC » à côté de « Rétention » pour une analyse plus rapide sans les MAC.

### Page Caméras
- Seules les caméras **actives** sont affichées par défaut (filtre « Actives ») ; les désactivées restent dans leur filtre.
- Nouvelle colonne **Adresse IP**. La fiche de la caméra sélectionnée montre l'adresse MAC et le nom du boîtier, avec un bouton **Copier** (pratique pour un ticket ou le service réseau).
- Bouton **Exporter la liste** (CSV + Excel) : caméras affichées, filtre et recherche appliqués.

### Actions
- Retrait de « État caméras » : il faisait doublon avec l'analyse (même source). « État détaillé » reste et sa description dit ce qu'il apporte en plus.

### Mise à jour directe
- Quand une nouvelle version est publiée, le bouton devient **« Installer la version X »**. Après confirmation, l'outil télécharge la mise à jour, vérifie son empreinte SHA256, se ferme, remplace ses fichiers et redémarre. Paramètres (UserData), journaux et exports sont conservés.
- Refusée tant qu'une action est en cours. En cas d'échec, l'ancienne version est restaurée, un message l'explique au lancement suivant et le lien de téléchargement reste disponible.
- Les PC en 5.4.x doivent installer cette version 5.5.0 à la main une dernière fois.

## v5.4.3
> Correctif : les fenêtres de choix s'ouvrent de nouveau.

- Corrigé : depuis la 5.4.1, les fenêtres de choix (colonnes de l'inventaire Excel, dossiers de caméras, création d'alarmes en masse) ne s'ouvraient plus et la tâche attendait sans fin. La demande d'ouverture était placée après un point de sortie de la minuterie et n'était donc jamais exécutée.
- Accueil : le sous-titre du site compte seulement les caméras actives (les caméras désactivées ne sont plus incluses).

## v5.4.2
> Les modules fournis avec l'outil sont utilisés dès le premier lancement ; l'annulation d'une tâche bloquée aboutit toujours.

### Premier lancement
- Corrigé : juste après la décompression des modules, l'outil affichait « Paquet du module endommagé » (avec un détail vide) et utilisait les versions installées sur le PC (ex. MilestonePSTools 23.3.1) au lieu de celles fournies (25.2.61). Cause : une valeur vide renvoyée par la fonction de rafraîchissement de la fenêtre était prise pour une erreur. Il fallait relancer l'outil pour avoir les bonnes versions.
- Si le module fourni est bien présent sur le disque, il est désormais toujours chargé avant de se rabattre sur la version du PC.
- L'avertissement indique toujours une raison (ou renvoie au journal), jamais un détail vide.

### Analyse et annulation
- Corrigé : après « Annuler », le compte à rebours pouvait se figer et l'arrêt forcé ne jamais arriver. L'arrêt forcé est maintenant assuré par une minuterie de surveillance séparée, qui relance aussi l'affichage des tâches s'il ne se met plus à jour.
- Les fenêtres de choix demandées par une action ne retiennent plus la minuterie des tâches pendant qu'elles sont ouvertes.
- L'analyse bloquée sur « Get-ItemState » venait surtout de l'ancien module chargé par erreur (sans délai maximal) : avec le module fourni, l'état temps réel abandonne au bout de 30 s si l'Event Server ne répond pas. Avec un module ancien, un avertissement l'indique dans le journal.

### À propos
- MipSdkRedist n'est plus signalé en orange : il n'est plus nécessaire (inclus dans MilestonePSTools 25). Il n'apparaît que s'il est installé sur le PC, avec la mention « non requis ».

## v5.4.1
> Fenêtres de choix fiables (plus de tâche « en cours » sans fin), annulation visible, journal plus lisible, inventaire sans Excel réparé, « À propos » enrichi.

### Fenêtres de choix et annulation
- Les fenêtres ouvertes par une action (choix des colonnes de l'inventaire, choix des dossiers caméras, création d'alarmes) s'ouvrent désormais depuis la fenêtre principale, et non plus depuis la tâche en arrière-plan. En les fermant, la tâche se termine normalement au lieu de rester « en cours » indéfiniment.
- Pendant que la fenêtre est ouverte, le panneau des tâches indique « En attente de votre choix ».
- Annuler : une ligne « Annulation demandée » apparaît dans le journal, et le panneau affiche le compte à rebours avant l'arrêt forcé (15 s au lieu de 30) si l'action ne s'arrête pas d'elle-même.

### Journal
- Une seule ligne qui se met à jour (⟳ [37/250] Caméra…) au lieu d'une ligne par caméra : inventaire, captures, préréglages PTZ, statistiques. Avertissements et erreurs restent en lignes complètes. Le détail caméra par caméra reste dans le fichier journal en mode « Journal détaillé ».

### Inventaire Excel sur un PC sans Excel
- La raison exacte d'un échec du fichier Excel est maintenant écrite dans le journal (au lieu de « Sous-processus Excel code N »).
- Un fichier CSV est toujours écrit à côté de l'Excel. Si l'Excel n'a pas pu être créé, les captures sont copiées dans un dossier `…_captures` et le CSV donne le nom de chaque image ; « Ouvrir le résultat » ouvre alors le CSV.
- Création de l'Excel sans Excel testée automatiquement sur Windows (3 feuilles, images, en-têtes accentués) ; corrections : lettres de colonnes au-delà de Z, en-têtes en double, lancement sans profil PowerShell.

### À propos (Paramètres)
- Bouton « Rechercher une mise à jour » : indique si vous avez la dernière version, sinon propose « Télécharger la version X » (lien GitHub) et « Voir les nouveautés ». Pas d'installation automatique.
- Versions des modules PowerShell utilisés (MilestonePSTools, MipSdkRedist, ImportExcel, Windows PowerShell) avec leur origine, en orange si la version diffère de celle fournie avec l'outil. Bouton « Copier » pour un ticket de support.

## v5.4.0
> Accueil plus détaillé : les cartes « Serveurs » et « Licences » s'ouvrent sur un panneau de détail.

### Serveurs d'enregistrement
- Un clic sur la carte **Serveurs** ouvre, sous les cartes, une fiche par serveur : état (en ligne, ne répond pas, désactivé), nom d'hôte, caméras en ligne / actives, nombre de boîtiers, rétention minimale observée.
- Stockages de chaque serveur : espace utilisé / taille maximale avec barre d'occupation (orange à 85 %, rouge à 95 %), rétention configurée, archives.
- Lien **« Voir les caméras »** : ouvre la page Caméras filtrée sur ce serveur.
- La carte affiche « x hors ligne » en rouge si un serveur ne répond pas.
- L'état des serveurs est lu dans le même appel que celui des caméras (aucune attente en plus).

### Licences
- Un clic sur la carte **Licences** affiche : produit (ex. XProtect Corporate 2025 R1), SLC, niveau et fin du contrat Care ; pour chaque type de licence, licences utilisées / total avec barre colorée, en grâce, grâce expirée, sans licence, changements sans activation ; liste des produits avec leur expiration.

### Points d'attention
- Nouveaux : serveur d'enregistrement qui ne répond pas (critique), serveur désactivé (info), appareils en grâce expirée (critique), type de licence utilisé à 90 % ou plus (attention), fin du contrat Care proche (info). Chacun avec son conseil.
- Les points « serveur » et « licence » ont un lien « Détail » qui ouvre le panneau correspondant.

### Rapport client
- Le rapport HTML contient deux nouvelles sections : « Serveurs d'enregistrement » et « Licences ».

## v5.3.2
> Voir en direct ce que fait l'outil ; premier lancement et actions en parallèle plus rapides ; textes de l'accueil qui ne sont plus coupés.

### Suivi en direct
- Panneau « Tâches en cours » : durée écoulée, étape en cours (par exemple « Interrogation du serveur : Get-VmsCamera (25 s) »), progression avec temps restant estimé.
- Si l'action ne donne plus de nouvelles depuis 20 s, le panneau l'indique en orange (« attente de réponse du serveur, l'outil n'est pas figé ») : on sait sur quel appel il attend et depuis quand.
- Journal : une ligne par caméra pour les captures et l'inventaire, une ligne par lot pour les statistiques, une ligne par serveur d'enregistrement pour l'analyse de santé.
- Une action cliquée pendant la préparation du moteur d'arrière-plan l'annonce tout de suite au journal, puis « Moteur prêt (x s) ».
- Le journal défile en bas une fois par lot de lignes (plus fluide) et quand on revient sur la page Journal.

### Vitesse
- Traitement parallèle : les fils (qui chargent chacun MilestonePSTools) sont créés une fois puis réutilisés par toutes les actions, au lieu d'être recréés à chaque action. Moins de 8 caméras : traitement direct.
- Premier lancement : après la décompression, les DLL du module sont lues une fois (« Préparation (première fois) ») : l'analyse antivirus des fichiers neufs se fait là, et non pendant la première analyse de santé.
- Analyse de santé avec rétention : interrogation des caméras en un seul appel (le parallélisme du module est vraiment utilisé) ; une caméra en erreur ne fait plus échouer toute la section.
- Durées visibles dans le journal sans mode détaillé : décompression, import du module, préparation du moteur, ouverture du traitement parallèle.

### Accueil
- Plus de texte coupé : retour à la ligne sur la présentation de l'analyse, les titres, les sous-titres, les cartes de chiffres et la date de dernière analyse (passée sous le titre). Un test automatique empêche la récidive.

## v5.3.1
> Branche `main` = version livrable ; mise à jour par simple lien de téléchargement.

### Mise à jour de l'outil
- Plus d'installation automatique depuis l'outil (désactivée pour le moment, le code est conservé pour plus tard).
- Au démarrage, l'outil compare sa version avec celle de la branche `main` sur GitHub. Si une version plus récente existe, l'accueil affiche **« Télécharger sur GitHub »** (archive zip de `main`) et **« Voir les nouveautés »**.
- Pour mettre à jour : fermer l'outil, décompresser l'archive, remplacer le dossier de l'outil **en conservant le dossier `UserData`** (paramètres et préréglages). Le dossier `Dependencies` peut aussi être conservé (modules déjà décompressés).

### Organisation du dépôt
- Branche de développement : contient aussi les tests, la documentation technique et les outils du mainteneur.
- Branche `main` : uniquement les fichiers utiles sur site (`Demarrer Milestone Toolkit.bat`, `src`, `Dependencies/packages`, `README.md`, `CHANGELOG.md`, `LICENSE`). Liste dans `release-files.txt`, publication avec `tools/Publish-ToMain.sh`.

## v5.3.0
> Module MilestonePSTools embarqué, actions plus rapides sur les grands sites, trois nouvelles actions en lecture seule.

### Nouvelles actions (lecture seule)
- **Contenu des dossiers caméra** : arborescence des groupes de caméras à cocher (recherche, sous-dossiers), export CSV + Excel (un onglet par dossier) avec modèle, IP et serveur d'enregistrement.
- **État détaillé des caméras** : interroge chaque serveur d'enregistrement ; distingue boîtier injoignable et caméra sans flux, indique enregistrement et mouvement. Excel coloré.
- **Contrôle de la rétention** : jours d'images disponibles comparés à la rétention configurée (ou au minimum du nouveau paramètre `retentionRequiredDays`) ; Conforme / Insuffisante / Aucun enregistrement / Inconnue.

### Optimisations
- Traitement de plusieurs caméras en parallèle (paramètre `parallelism`, 4 par défaut, 1 = une par une ; repli automatique) : captures, statistiques d'enregistrement, flux de l'inventaire.
- Statistiques d'enregistrement demandées par lots ; rétention en un seul appel (l'ancien `-Parallel` n'était jamais réellement parallèle).
- Inventaire Excel : n'interroge le serveur que pour les colonnes choisies ; une caméra en échec ne vide plus les autres.
- Tableau de bord, état des caméras, groupes par modèle et licences : moins d'appels au serveur, noms de commandes modernes (plus d'avertissement « obsolète »), délai maximum sur l'état des caméras.
- Journal : une ligne par caméra seulement en mode détaillé ; durées de chaque étape journalisées (niveau DEBUG). Pack diagnostic : journaux du module Milestone inclus.

### Documentation
- `docs/MilestonePSTools-changelog.md` (versions du module et impacts) et `docs/MilestonePSTools-capacites.md` (catalogue des 291 commandes et idées).

### Module MilestonePSTools embarqué
- Les paquets officiels **MilestonePSTools 25.2.61** et **ImportExcel 7.8.10** sont inclus dans l'outil (`Dependencies/packages`, empreinte SHA-512 vérifiée). L'outil fonctionne sans Internet et charge **toujours** cette version, même si une autre est installée sur le PC.
- Premier démarrage : décompression unique en arrière-plan, avec progression. Paquet endommagé : message clair, puis secours sur la version du PC avec avertissement.
- Suppression du mode en ligne / hors ligne, de l'installation depuis PowerShell Gallery et du bouton « Préparer le cache hors ligne ». `Save-Dependencies.ps1` est remplacé par `tools/Update-BundledModules.ps1` (mainteneur).
- Mise à jour de l'outil : les paquets sont remplacés en miroir, les modules déjà décompressés sont conservés ; l'archive est préparée sans figer la fenêtre.
- Pack diagnostic : version chargée, origine (projet ou PC) et version embarquée.

## v5.2.0
> Suite de l'audit : mise a jour securisee, robustesse sur les grands sites, interface harmonisee (thème clair partout, accents, vraies confirmations).

### Securite et fiabilite
- **Mise a jour** : l'empreinte SHA256 est obligatoire ; seules les adresses exactes du depot GitHub sont acceptees (redirections verifiees une a une) ; l'archive doit contenir les fichiers de l'outil. Le programme de mise a jour ne demarre qu'apres la fermeture definitive de la fenetre, attend la fin du processus (60 s max) et restaure a l'identique en cas d'echec.
- **Fichiers temporaires** de l'inventaire Excel : un dossier dedie (nom aleatoire) supprime a la fin, meme en cas d'erreur (il peut contenir des mots de passe). Chemins entre guillemets (profils Windows avec espace).
- **Lanceur .bat** : fonctionne avec une apostrophe dans le chemin du dossier.
- **Journal** : une ligne ERREUR n'est plus accompagnee d'une erreur ancienne sans rapport.
- **Pack diagnostic** : masque aussi IPv6, adresses MAC, URL, noms des serveurs d'enregistrement et des cameras, dernier utilisateur et serveurs recents.
- **Modules** : fourchette de versions testees (MilestonePSTools 23.2.0 a 25.x, ImportExcel 7.1.0 a 7.x) ; une version hors fourchette affiche un avertissement sans bloquer.

### Grands sites
- **Duree maximale par tache** (parametre, 60 min par defaut, 0 = illimitee) avec arret force 30 s apres la demande d'annulation ; la file continue. Meme arret force quand une tache ignore "Annuler".
- **Fermeture** : les taches sont arretees avant la deconnexion du serveur.
- **Captures** : cameras desactivees ignorees, cameras hors ligne ignorees en direct, serveur d'enregistrement lent ignore apres 3 echecs, progression affichee.
- Les cameras sont identifiees par leur **identifiant** (deux cameras de meme nom ne se melangent plus). Les fichiers de capture sont nommes `Nom_<id court>`.
- Un serveur d'enregistrement injoignable ne vide plus les details de toutes les cameras.

### Interface
- Parametres et dialogues (choix des colonnes, alarmes) au **style clair** ; textes d'aide plus lisibles (contraste 4,5:1).
- **Fenetres de confirmation** maison : boutons explicites ("Creer les 12 groupes" / "Annuler"), Annuler par defaut pour les actions qui modifient le serveur, toujours devant la fenetre principale, "Voir les details" pour les erreurs.
- **Textes francais accentues** et vocabulaire harmonise, une phrase d'aide sous chaque titre de page.
- La fenetre **memorise** sa taille, sa position et la derniere page.
- Raccourcis **F5** (analyser), **Ctrl+F** (rechercher), **Ctrl+,** (parametres) ; noms accessibles traduits.
- Le bouton de la barre des taches **clignote** a la fin d'une tache si la fenetre n'est pas active.
- Section **A propos** dans les parametres ; demarrage et page Cameras adaptes aux petits ecrans.

### Methode
- Formulaires GitHub de signalement de bug (avec pack diagnostic) et de suggestion.
- 136 tests supplementaires (376 au total) ; avertissements de l'analyse du code affiches dans la CI.

## v5.1.0
> Nouvelle interface (style Windows 11), une seule fenetre de demarrage avec connexion integree, actions en arriere-plan (la fenetre ne se fige plus), analyse de sante a la demande.

### Nouveautes
- **Nouvelle fenetre principale** (style clair Windows 11, comme le demarrage) : navigation a gauche (Accueil, Cameras, Exports et captures, Modifications, Journal, Parametres), ligne du haut avec le serveur, la pastille de connexion et la puce "Mode essai".
- **Accueil guide** : sante du parc en deux etats (pas encore analyse / anneau de pourcentage, cartes, points d'attention), un **conseil** par type de point d'attention (cles `HS_Advice_*`), boutons "Relancer l'analyse" et "Rapport client", puis tuiles "Taches courantes" marquees "Lecture seule" ou "Modifie le serveur".
- **Page Cameras** : tableau triable (etat, modele, serveur, retention), filtre texte (nom, modele, IP), pastilles Toutes / Hors ligne / Desactivees, volet de details et badge du nombre de cameras hors ligne dans la navigation. La collecte du tableau de bord recupere aussi modele, adresse et serveur d'enregistrement.
- **Panneau "Taches en cours"** (en bas a droite) : progression de chaque tache, Annuler (y compris une tache en attente) et Ouvrir le resultat. Il remplace la barre de statut.
- **Mise a jour** : le dialogue modal est remplace par un bandeau sur l'accueil ("Voir les nouveautes", "Installer", masquer).
- Pages **Exports et captures** (mode live / date, dossier de sortie) et **Modifications** (avertissement et rappel du mode essai).
- Fenetre : taille mini 1000 x 680, taille par defaut 1280 x 800.

- **Fenetre de demarrage unique** (Launcher) : remplace le choix de langue, l'ecran de verification des dependances et le dialogue de connexion Milestone. Les modules sont verifies et installes automatiquement (si Internet), sans clic sur "Lancer".
- **Connexion integree** : serveur (liste des 10 derniers serveurs, saisie libre, "srv01" devient "http://srv01"), compte Windows courant, autre compte Windows ou utilisateur Milestone, option "se connecter automatiquement la prochaine fois" (compte Windows courant uniquement, annulable pendant 3 secondes). Les erreurs restent affichees sous le bouton, avec nouvelle tentative possible. Le dialogue de connexion Milestone reste accessible par un lien.
- **Mise a jour non bloquante** : la recherche se fait en arriere-plan ; la mise a jour est proposee dans la fenetre principale, une fois connecte.
- **Langue** : selecteur dans le pied de la fenetre (changement immediat) ; au premier lancement, langue de Windows (fr, sinon en).
- **Options de demarrage** : preparation du cache hors ligne, nouvelle verification.
- Lancement sans fenetre console quand rien ne doit etre extrait.

### Parametres
- Nouveaux : `recentServers`, `lastServer`, `authMode`, `lastUser` (jamais de mot de passe), `autoConnect` (remplace `autoLogin`, migre automatiquement).

### Interne
- `CameraView.ps1` (lignes et filtres de la page Cameras, teste), `Get-HealthAdvice` et `Get-LicenseMinDays` dans `HealthSummary.ps1`. Nouveaux styles `LNavItem`, `LChip`, `LTile`, `LGrid*` dans `Theme.xaml`.
- Suppression de `Show-StartupCheck.ps1` et `Show-LanguagePicker.ps1` ; logique decoupee en `ModuleSetup.ps1`, `UpdateCheck.ps1`, `ServerConnection.ps1` (testees) et `Show-Launcher.ps1` (interface). Styles clairs du Launcher dans `Theme.xaml` (cles `L*`).
- `App.ps1` : parametres `-Preconnected` et `-PendingUpdate` ; `Connect-Toolkit` conserve pour le bouton "Changer de serveur".

## v5.0.0
> Refonte : tableau de bord sante, parametres dans l'interface, prereglages d'export, mode simulation.

### Nouveautes
- **La fenetre ne se fige plus pendant une action** : les actions s'executent en arriere-plan, dans une file d'attente (une a la fois ; cliquer une autre action la met en attente). Le bouton Annuler arrete l'action en cours. Si l'execution en arriere-plan est impossible, l'application repasse automatiquement en mode classique (option Parametres > Diagnostic pour forcer ce mode).
- **Tableau de bord sante** (nouvel onglet, analyse a la demande ; option pour analyser a la connexion) : cameras en ligne / hors ligne, serveurs d'enregistrement, licences expirees ou proches de l'expiration, licences en periode de grace, retention minimale (option). Les points d'attention sont classes par gravite.
- **Rapport de sante HTML** : autonome, imprimable en PDF, avec le nom de la societe.
- **Fenetre Parametres** : langue, nom de la societe, dossier de sortie, horodatage, qualite JPEG, CSV, mode simulation, seuils d'alerte, mises a jour. Plus besoin d'editer un fichier JSON.
- **Prereglages d'export Excel** : 4 integres (Standard, Inventaire materiel, Flux video, Audit complet) + prereglages personnels. Le dernier utilise est retenu. Le mot de passe n'est jamais memorise dans un prereglage.
- **Changer de serveur** sans redemarrer l'application ; proposition de reessayer si la connexion echoue.
- **Bouton "Ouvrir le resultat"** a la fin de chaque action (option : ouverture automatique).
- **Aide contextuelle** (infobulle) sur chaque action, badge **MODIFIE** sur les actions qui ecrivent sur le serveur.
- **Journaux de diagnostic** : date complete, identifiant de session, en-tete de session (versions de l'application, de PowerShell, de Windows et des modules, parametres), duree de chaque action, detail technique de chaque erreur (type, fichier et ligne, pile d'appels). Les erreurs du demarrage sont aussi enregistrees.
- **Journal detaille** (Parametres > Diagnostic) : etapes internes, durees du tableau de bord et transcription PowerShell complete (Logs/Transcript_*.txt).
- **Pack diagnostic** (onglet Journal) : archive .zip anonymisee (poste, utilisateur, domaine, serveur et adresses IP remplaces par des reperes) avec les journaux des 7 derniers jours, a envoyer pour analyse.
- Une erreur non prevue dans l'interface est journalisee au lieu de fermer l'application.
- Licence **MIT**, auteur : Tony MATTINA.

### Securite
- **Mode simulation** : "Grouper par modele" et "Creer des alarmes" journalisent ce qu'elles feraient, sans rien ecrire (y compris l'alarme de test du pre-vol).
- **Confirmation obligatoire** decrivant l'impact avant toute modification du serveur.
- Le depot de mise a jour est desormais `tonym1109/MilestonePSTools` (fige dans le code).

### Corrections
- **Mode hors ligne force pour tout le monde** : le dossier `Dependencies/` etait livre dans le depot ; sa simple presence activait le mode hors ligne et MilestonePSTools n'etait jamais installe automatiquement. Le mode hors ligne s'active maintenant uniquement si *tous* les modules sont en cache.
- **Une mise a jour ecrasait les reglages du client** (`config.json` faisait partie de l'archive). Les reglages sont desormais dans `UserData/`, jamais livre ni ecrase. L'ancien `config.json` est migre automatiquement.
- **Exports ecrases** : chaque export remplacait le precedent. Les noms de fichiers sont maintenant horodates (desactivable).
- **Encodage** : les scripts contenant des caracteres non ASCII sont enregistres en UTF-8 avec BOM, indispensable a PowerShell 5.1.
- Refus de reessayer la connexion : l'application se ferme proprement au lieu de rester bloquee sur une console masquee.

### Architecture
- `src/Core/` : services sans dependance a l'interface (`Settings`, `ExportPresets`, `HealthSummary`), testables independamment.
- `src/UI/Theme.xaml` : couleurs et styles partages ; `src/Core/UiHelpers.ps1` : chargement des fenetres, garde-fou `Confirm-ServerChange`.
- `src/App.ps1` reorganise en sections (parametres, connexion, journal, tableau de bord, evenements).

### Qualite
- **118 tests automatiques** (Pester) : logique des parametres, prereglages, analyse de sante, parite des traductions FR/EN, coherence entre code et fenetres XAML, syntaxe et encodage de chaque script.
- **Integration continue** GitHub Actions sous Windows PowerShell 5.1 : analyse statique + tests + chargement reel des fenetres WPF.

---
## v4.9.11
> Nouveau : creation d'alarmes en masse. + Export Hardware : detection fiable du flux enregistre vs live.

### Nouveautes
- **Creation d'alarmes en masse** (nouveau bouton dans Gestion). Une fenetre permet de :
  - creer une **nouvelle alarme** en choisissant le type d'evenement, la priorite et la categorie — les listes sont **peuplees dynamiquement depuis le serveur** (pas de valeurs codees en dur, chaque installation voit ses propres options) ;
  - ou **dupliquer une alarme existante** (reprend type / priorite / categorie) ;
  - avec une **portee** au choix : toutes les cameras, une selection, en **une seule alarme globale** ou **une alarme par camera** (nom via un modele `{camera}`).
  - Groupes d'evenement lus via `EventTypeGroupValues` (GUID attendus par le serveur) et types d'evenement via la hierarchie de configuration — contourne `ValidateItem` (non supporte sur certains SDK).
  - **Test prealable** : avant toute creation en masse, une alarme jetable valide le type d'evenement choisi. Si le serveur le refuse (evenement non declencheur d'alarme), l'utilisateur est prevenu clairement AVANT de creer des alarmes en echec.
  - Progression et annulation gerees ; les alarmes sont creees via `New-VmsAlarmDefinition` (reversibles dans le Management Client ou via `Remove-VmsAlarmDefinition`).

### Corrections
- **Export-HardwareReport.ps1** : l'identification des flux enregistrement / live etait faussee par un `if/elseif` qui ne classait chaque flux que dans UNE seule categorie. Un flux a la fois enregistre ET live par defaut (cas le plus courant) etait compte uniquement comme "enregistre", laissant les colonnes live vides ou decalees ; en multi-track, le 2e flux enregistre etait compte comme "supplementaire".
- Nouvelle logique : les flux sont d'abord regroupes **par camera**, puis l'enregistre et le live sont identifies **independamment** via les vrais drapeaux de configuration (`Recorded`, `LiveDefault`), avec preference pour la piste d'enregistrement primaire en multi-track. Un meme flux peut legitimement etre a la fois enregistre et live.
- La comparaison "meme flux physique" se base desormais sur `StreamReferenceId` (au lieu du nom).

Resultat : les colonnes Codec / Resolution / FPS (enregistrement et live) refletent la configuration reelle de chaque camera, y compris mono-flux, bi-flux et multi-track.

---

## v4.9.10
> Connexion : auto-login du dialogue Milestone desactive par defaut

### Corrections
- **App.ps1** : le dialogue de connexion Milestone est desormais ouvert avec `-DisableAutoLogin`. Si un ancien serveur (inaccessible) avait ete memorise avec "Auto login", le dialogue se connectait tout seul et l'application plantait au demarrage sans laisser changer de serveur. Le dialogue s'affiche maintenant normalement (adresse pre-remplie) et attend la validation. Reactivable via `"autoLogin": true` dans `config.json`.

---

## v4.9.9
> Quatrieme audit — bugs PTZ et stats video, demarrage plus rapide, README a jour

### Corrections
- **Get-RecordingStats.ps1** : les colonnes FPS/Bitrate/Resolution etaient TOUJOURS 'N/A' — `$cam | Get-VideoDeviceStatistics` liait l'Id de la camera au parametre `RecordingServerId` (aucun resultat). Remplace par un appel groupe unique (parallelise par serveur d'enregistrement) avec lookup par `DeviceId` : le bug est corrige ET l'action est beaucoup plus rapide.
- **Invoke-PtzPreset.ps1** : les echecs (`Write-Error` non-terminant) etaient invisibles — la console est masquee et le `catch` de l'appelant ne se declenchait jamais. Remplace par `throw` : les erreurs PTZ apparaissent desormais dans le journal.
- **Invoke-PtzPreset.ps1** : la verification de position comparait `Abs(Abs(a)-Abs(b))` — une camera a pan -0.5 etait jugee arrivee sur un preset a +0.5. Corrige en `Abs(a-b)`.
- **Export-HardwareReport.ps1** : liberation COM complete (sheet + workbook + excel) suivie d'un GC force — evite les processus Excel.exe zombies apres export.
- **Export-HardwareReport.ps1** : plus de `Install-Module` silencieux en pleine action — le telechargement d'ImportExcel est annonce dans le journal et refuse en mode Offline.

### Ameliorations
- **Demarrer Milestone Toolkit.bat** : le deblocage des fichiers (`Unblock-File` recursif sur tout le projet, y compris le SDK) ne s'execute plus qu'une seule fois (fichier temoin `.unblocked`, efface par l'updater apres mise a jour). Demarrage nettement plus rapide.
- **Write-ActivityLog.ps1** : purge automatique des logs de plus de 30 jours au demarrage (`Remove-OldLogs`).
- **CI** : le workflow de release refuse desormais la publication si `src/Version.ps1` ne correspond pas au tag (protege l'auto-updater).
- **Export-HardwareReport.ps1** : le calcul des valeurs de colonnes est factorise (`Get-CameraRowValues`), source unique pour les chemins COM et ImportExcel (2 regex IP divergentes unifiees).
- **Core/ConsoleWindow.ps1** (nouveau) : P/Invoke console mutualise (`Hide-Console`/`Show-Console`), fin de la duplication Bootstrap/App.
- Libelles : ImportExcel n'est plus presente comme "optionnel" ; le message d'installation automatique annonce le telechargement et sa duree.

### Documentation
- **README** : structure du projet reelle (Bootstrap, Lang/, Version.ps1, Updater...), pretendu parallelisme des snapshots retire, Excel indique facultatif (fallback ImportExcel), sections langues / mise a jour automatique / SHA256 ajoutees, `config.json` documente en entier.

---

## v4.9.8
> Audit securite et robustesse — mises a jour verifiees, erreurs visibles, refactor

### Securite
- **Show-StartupCheck.ps1** : le depot de mise a jour est desormais **code en dur**. Toute valeur `autoUpdate.repo` differente dans `config.json` est rejetee — un fichier local altere ne peut plus rediriger les mises a jour vers un depot tiers (execution de code arbitraire).
- **Show-StartupCheck.ps1** : avant tout telechargement, l'URL de l'archive est validee (HTTPS, hote `github.com`, chemin du depot de confiance). Verification **SHA256** optionnelle si une ligne `sha256: <hash>` figure dans les notes de release.

### Corrections
- **Updater.ps1** : **sauvegarde du code avant ecrasement + restauration automatique** si la copie de la mise a jour echoue (plus de risque d'installation cassee).
- **Bootstrap.ps1 / App.ps1** : les erreurs fatales et l'echec de connexion au serveur s'affichent en `MessageBox`. La console etant masquee, un `Read-Host` restait invisible et l'app semblait se figer.
- **Initialize-Modules.ps1** : `Join-Path` a 3 arguments (casse en PS 5.1) corrige dans le chemin d'extraction nupkg a sous-dossier unique.

### Ameliorations
- **App.ps1** : le bouton Annuler est desormais rendu et cliquable avant le lancement du travail. Pump du journal UI limite a ~50 ms au lieu d'un rendu synchrone par ligne (actions verbeuses plus fluides).
- **src/Version.ps1** (nouveau) : version centralisee, dot-sourcee par Bootstrap et App — fin de la duplication du numero.
- **src/Core/RequiredModules.ps1** (nouveau) : liste des modules requis centralisee (`Get-RequiredModules`), utilisee par Initialize-Modules, Show-StartupCheck et Save-Dependencies.
- **Initialize-Modules.ps1** : suppression des branches "module optionnel" mortes (tous les modules sont requis).
- Retrait d'un fichier de log commite par erreur (fuite de chemin local).

---

## v4.9.7
> Troisieme audit qualite — annulation, erreurs cachees et traductions manquantes

### Corrections
- **Get-SnapshotAll.ps1** : le bloc `catch` utilisait `SA_LogFailed` qui n'affichait que le nom de la camera, sans le motif de l'echec. Remplace par `SA_LogError` (cle `"{0}": {1}` deja definie mais jamais utilisee) — l'erreur exacte est maintenant visible dans le journal.
- **fr.ps1 / en.ps1** : suppression de la cle `SA_LogFailed` devenue inutilisee apres le correctif ci-dessus.
- **Export-HardwareReport.ps1** : deux messages log etaient hardcodes en francais dans le chemin ImportExcel (`'Creation du fichier Excel via sous-processus...'` et `"ATTENTION: Impossible de supprimer l'ancien fichier Excel..."`). Remplaces par les nouvelles cles `EH_LogSubproc` et `EH_LogExcelLocked` (ajoutees dans fr.ps1 et en.ps1).
- **Export-HardwareReport.ps1** : les trois boucles de pre-capture du chemin ImportExcel (snapshot live, snapshot J-7, images de reference) n'appelaient jamais `$Cancel`. L'utilisateur pouvait cliquer "Annuler" sans effet pendant le telechargement des images. Ajout de `if (& $Cancel) { break }` en tete de chaque boucle — comportement coherent avec le chemin COM.
- **Get-PlaybackReport.ps1** : `Get-PlaybackInfo -Parallel` est un appel bloquant (30-60 s sur de grands systemes). Aucun message n'etait affiche pendant ce temps. Ajout d'un log apres le retour de l'appel (`PR_LogDataReceived`) pour signaler la fin de l'attente et le debut du traitement par camera. Cle ajoutee dans fr.ps1 et en.ps1.

---

## v4.9.6
> Deuxieme audit qualite — nettoyage de code mort, performance, UX et robustesse

### Corrections
- **fr.ps1** : trois apostrophes manquantes corrigees — `App_Closing` (`l'application`), `Act_Playback` (`Dates d'enregistrement`), `PR_LogFound` (`plages d'enregistrement`). Ces clés etaient differentes des corrections du tour precedent.
- **Updater.ps1** : le `catch {}` silencieux sur `Copy-Item` est remplace par un log dans `%TEMP%\MilestoneToolkitUpdate_error.txt`. Si la copie des fichiers de mise a jour echoue (fichier verrouille, droits insuffisants), l'erreur est maintenant tracee au lieu de passer inapercue.
- **Initialize-Modules.ps1 line 53** : `(Join-Path ...)\*` remplace par `(Join-Path ... '*')` — forme idiomatique et coherente avec la ligne 56 du meme fichier.

### Nettoyage de code mort
- **Bootstrap.ps1** : suppression des fonctions `Invoke-AutoUpdate`, `Get-GitHubLatestRelease` et `Get-ComparableVersion` (77 lignes) — jamais appelees depuis Bootstrap.ps1 ; la verification de mise a jour est assuree par Show-StartupCheck.
- **Show-StartupCheck.ps1** : suppression du scriptblock `$script:_SC_DownloadModuleNuGet` (54 lignes) — defini mais jamais reference nulle part dans le projet.

### Ameliorations
- **Bootstrap.ps1** — persistence de la langue : la langue choisie au selecteur est sauvegardee dans `config.json` (cle `language`). Aux prochains demarrages, le selecteur est ignore et la langue sauvegardee est utilisee directement.
- **Set-CameraGroupByModel.ps1** — complexite O(n×m) -> O(n+m) : `Get-VmsDeviceGroupMember` est desormais appele une seule fois par groupe (et non une fois par camera). Les IDs existants sont charges dans un `HashSet` avant la boucle — irrelevant sur les petits systemes, significatif sur les grandes installations.
- **Invoke-PtzPreset.ps1** — l'attente de 2 500 ms apres repositionnement PTZ ne bloque plus le thread UI. Remplace par une boucle de 50 ms pompant le `Dispatcher` WPF, ce qui maintient l'interface reactive pendant la stabilisation de la camera.
- **Save-Dependencies.ps1** : TLS 1.2 force en debut de script — requis par PowerShell Gallery sous PS 5.1.

---

## v4.9.5
> Correctifs qualite et robustesse — audit complet du code

### Corrections

- **Bootstrap.ps1** : ajout de `-TimeoutSec 10` sur `Invoke-RestMethod` pour eviter un blocage indefini si l'API GitHub ne repond pas.
- **Show-StartupCheck.ps1** : meme correctif sur `Invoke-RestMethod` pour la verification de mise a jour au demarrage.
- **Show-StartupCheck.ps1** : suppression d'une branche morte (`elseif ($allOk -and $anyUpdate ...)`) — la propriete `UpdateAvailable` n'etait jamais definie sur les objets module, rendant cette branche inatteignable.
- **Write-ActivityLog.ps1** : remplacement de `Add-Content -Encoding UTF8` (ecrit UTF-8 avec BOM sous PowerShell 5.1) par `[System.IO.File]::AppendAllText` avec `UTF8Encoding($false)` — les fichiers de log sont desormais UTF-8 sans BOM.
- **App.ps1** — logCallback : ajout de `.TrimStart()` avant le matching regex `^ERREUR` / `^AVERTISSEMENT`. Les messages indentes (ex : `  ERREUR: ...`) etaient incorrectement classes comme INFO et affiches en blanc au lieu du rouge/jaune attendu.
- **App.ps1** — Write-UILog : limitation du journal a 2 000 entrees. Au-dela, la plus ancienne ligne est supprimee pour eviter l'accumulation memoire sur les longues sessions.
- **Get-RecordingStats.ps1** : le bloc `catch {}` silencieux sur `Get-VideoDeviceStatistics` est remplace par un log AVERTISSEMENT (`RS_LogLiveWarn`) — coherent avec les blocs catch des stats enregistrement et mouvement.
- **Get-PtzPresetSnapshot.ps1** : sanitisation du nom de fichier des snapshots PTZ — les noms de camera et de preset contenant des caracteres invalides (`\ / : * ? " < > |`) sont maintenant remplaces par `_` avant construction du nom de fichier.
- **fr.ps1 / en.ps1** — `EH_LogNoExcel` : corrige le prefixe `ERREUR:` en `AVERTISSEMENT:` — Excel absent n'est pas une erreur fatale puisque le fallback ImportExcel suit immediatement.
- **fr.ps1 / en.ps1** : ajout de la cle `RS_LogLiveWarn` utilisee par le correctif Get-RecordingStats.

---

## v4.9.4

### Nouveautes
- Export Hardware : nouvelle option "Images de référence" dans le groupe Options. Permet de sélectionner un dossier sur le poste contenant une image par caméra (fichier nommé `NomCamera.ext` ou `NomCamera_<suffixe>.ext`, ex. snapshots horodatés — le plus récent est utilisé en cas de doublon). Ces images sont insérées dans une colonne dédiée du rapport Excel, selon le même fonctionnement que les colonnes Snapshot J-7 et Snapshot Live.


## v4.7.1
> Correctifs de compatibilite PSTools et export Excel sans Office

### Corrections
- Détection de `MilestonePSTools` améliorée : l'application prévient maintenant l'utilisateur si une version déjà installée est présente et indique si une mise à jour est disponible.
- L'outil inclut désormais `ImportExcel` comme dépendance de base.
- Export Hardware : si Excel n'est pas installé, l'application tente désormais d'utiliser le module PowerShell `ImportExcel` pour produire le fichier `.xlsx`.
- Export sans Excel : les snapshots ne sont plus inclus dans l'export en fallback `ImportExcel`, afin d'éviter des erreurs de génération.

### Ameliorations
- Ajout d'une vérification de mise à jour GitHub au démarrage via `config.json`.
- `ImportExcel` est pris en charge comme module optionnel et installé automatiquement si nécessaire.
- Messages de fallback et d'erreur clarifiés dans l'UI et le journal.

## v4.7
- `ImportExcel` est pris en charge comme module optionnel et installé automatiquement si nécessaire.
- Messages de fallback et d'erreur clarifiés dans l'UI et le journal.

## v4.7
> Correctifs telechargement offline, robustesse globale et audit qualite

### Corrections — telechargement offline
- **Preparer offline** : `Save-Module` remplace par un telechargement direct via `WebClient` + `Expand-Archive`. Aucune dependance sur PowerShellGet ou NuGet provider — fonctionne sur toute installation fraiche de Windows.
- **TLS 1.2** force des le demarrage de Bootstrap.ps1 (avant tout chargement de module).
- Nom de fichier temp unique par run (GUID) pour eviter les conflits d'extraction entre deux tentatives consecutives.

### Corrections — robustesse
- **Fuite de ressources** : `WebClient` desormais dispose dans un bloc `try/finally`.
- **Fuite de threads** : pool de runspaces (snapshots paralleles) ferme dans un `try/finally` dans `Get-SnapshotAll` et `Export-HardwareReport`.
- **Timeout snapshots** : les operations de capture en parallele s'interrompent apres 10 minutes si une camera ne repond pas, au lieu de bloquer indefiniment.
- **Get-SnapshotDateTime** : retourne desormais `@{ Ok; Time }` au lieu de trois types differents (`$null`, `$false`, `[datetime]`) — comparaisons fiables dans tous les cas.
- **Export CSV** : `Export-Csv` entoure d'un `try/catch` dans Get-CameraStatus, Get-PlaybackReport et Get-RecordingStats — echec visible plutot que silencieux.
- **Set-CameraGroupByModel** : `New-VmsDeviceGroup` et `Add-VmsDeviceGroupMember` dans un `try/catch` — erreur par modele loggee sans interrompre les autres.
- **Get-LicenseInfo** : proprietes `CarePlus`/`CarePremium` utilisent desormais `$script:T` pour respecter la langue selectionnee.

### Ameliorations
- **Version centralisee** : `$script:AppVersion` defini une seule fois dans `Bootstrap.ps1` et `App.ps1`, reference partout via `$ver` dans les fichiers de langue — une seule ligne a modifier pour changer de version.
- **Nouvelles cles de traduction** : `SA_LogTimeout`, `EH_LogSnapTimeout`, `GM_LogModelError`, `LI_LogCareProp`.

---

## v4.5.1
> Packaging Inno Setup — installeur Windows natif

### Nouveautes
- **Installeur EXE** : Inno Setup compile deux variantes publiees automatiquement sur chaque release GitHub :
  - `*-Online-Setup.exe` (~500 Ko) : leger, telecharge MilestonePSTools au premier lancement.
  - `*-Offline-Setup.exe` (~80 Mo) : module MilestonePSTools bundle dans l'EXE, fonctionne sans Internet.
- **Raccourci Menu Demarrer** et optionnellement Bureau. Lance l'application sans aucune fenetre console (via `Start.vbs`).
- **Pas d'UAC requis** : installation dans `AppData\Local` par defaut. Option "Pour tous les utilisateurs" disponible pour les admins.
- **Deblocage automatique** : `Unblock-File` applique sur tous les scripts lors de l'installation — le flag Zone.Identifier n'est plus un probleme.
- **Mise a jour silencieuse** : reinstaller un EXE plus recent met a jour l'installation existante (meme AppId Inno Setup).
- **Desinstallation propre** : entree dans Programmes & fonctionnalites, suppression des dossiers `Output/`, `Logs/`, `Dependencies/`.
- **GitHub Actions** (`.github/workflows/release.yml`) : push d'un tag `vX.X` → build automatique des deux EXE → publication sur la page Releases.
- **Build local** : `installer\build.ps1 -Mode Online` ou `-Mode Offline` pour compiler sans passer par CI.

---

## v4.5
> Support multilingue FR / EN

### Nouveautes
- **Selecteur de langue au demarrage** : une fenetre de choix FR / EN s'affiche avant la verification des dependances. La langue selectionnee s'applique a toute l'application pour la session.
- **Interface entierement traduite** : tous les textes de l'UI sont traduits — fenetre de demarrage, fenetre principale (categories, boutons, statuts, combo mode capture), fenetre de selection des colonnes Export Hardware.
- **Excel traduit** : les en-tetes de colonnes du fichier Excel suivent la langue choisie. Le nom du fichier change egalement (`Liste_des_Cameras.xlsx` en francais, `Camera_List.xlsx` en anglais).
- **CSV traduits** : les noms de colonnes et les noms de fichiers CSV s'adaptent a la langue (`Etat_Cameras.csv` / `Camera_Status.csv`, `Dates_Enregistrement.csv` / `Recording_Dates.csv`, `Stats_Enregistrement.csv` / `Recording_Stats.csv`).
- **Logs traduits** : tous les messages de journal d'activite (progression, erreurs, avertissements) sont emis dans la langue selectionnee.
- **Architecture i18n** : fichiers `src/Lang/fr.ps1` et `src/Lang/en.ps1` centralisant ~200 cles de traduction. Extensible a d'autres langues sans modifier le code applicatif.

---

## v4.4
> Export Hardware — selection des colonnes et securite mot de passe

### Ameliorations
- **Export Hardware — Fenetre de selection des colonnes** : remplacement des dialogues MessageBox par une fenetre WPF avec cases a cocher groupees par categorie (Informations hardware, Flux video, Retention, Options). Seules les colonnes cochees apparaissent dans le fichier Excel.
- **Export Hardware — Mots de passe exclus par defaut** : la colonne `Mot de passe` est desormais decochee par defaut. Elle doit etre activee explicitement. L'appel `Get-VmsCameraReport -IncludePlainTextPassword` n'est effectue que si la colonne est selectionnee.
- **Export Hardware — Optimisation des appels API** : `Get-VmsCameraStream` et `Get-PlaybackInfo` ne sont appeles que si les colonnes flux video ou retention sont selectionnees, evitant des requetes inutiles.
- **Export Hardware — Boutons Tout cocher / Tout decocher** : selection rapide de toutes les colonnes ou remise a zero en un clic.
- **Export Hardware — Suppression de l'avertissement mot de passe** : la fenetre de confirmation redondante est supprimee, la case `Mot de passe (!)` marquee en orange suffit comme signal d'intention.

---

## v4.3
> Enrichissement de l'export Hardware

### Ameliorations
- **Export Hardware — Flux video** : ajout de 7 nouvelles colonnes groupees par couleur dans le fichier Excel : `Codec (Enreg.)`, `Resolution (Enreg.)`, `FPS (Enreg.)`, `Codec (Live)`, `Resolution (Live)`, `FPS (Live)`, `Flux supplementaires`. Si le flux live et le flux enregistre sont identiques, les colonnes Live restent vides pour eviter la redondance.
- **Export Hardware — Retention disponible** : nouvelle colonne `Retention disponible` indiquant la duree totale d'archive accessible par camera, calculee via `Get-PlaybackInfo`.
- **Export Hardware — Adresse IP** : suppression automatique du protocole (`http://`) et du port (`:8000`) — seule l'adresse IP pure (4 blocs) est affichee.
- **En-tetes Excel colores par groupe** : hardware (sable), flux video (bleu marine), retention (vert), snapshot (violet) pour une lecture rapide.

---

## v4.2
> Nouvelle categorie Monitoring

### Nouveautes
- **Etat des cameras** (`Get-ItemState`) : etat temps reel de chaque camera via l'Event Server. Les cameras Responding sont affichees en vert, les erreurs en rouge, les cameras desactivees sont automatiquement ignorees. Export CSV `Etat_Cameras.csv`.
- **Dates d'enregistrement** (`Get-PlaybackInfo`) : premier et dernier enregistrement disponible par camera avec la duree de retention calculee. Utilise le mode parallele natif du SDK pour les grands systemes. Export CSV `Dates_Enregistrement.csv`.
- **Nouvelle categorie MONITORING** dans la sidebar (couleur cyan) separee de DIAGNOSTIC pour distinguer les donnees temps reel des analyses historiques.

---

## v4.1
> Optimisation des performances

### Ameliorations
- **Snapshot - Toutes les cameras** : les snapshots sont desormais recuperes en parallele via un pool de threads (jusqu'a 12 simultanees). Le temps de capture est divise par le nombre de cameras actives simultanement au lieu d'etre sequentiel.
- **Export Hardware - Snapshots** : meme amelioration — les snapshots sont pre-telecharges en parallele avant la construction du fichier Excel. Le log affiche chaque snapshot des qu'il est recu, dans l'ordre d'arrivee.
- **Configuration** : suppression du parametre `installMode` dans `config.json` — le mode Online/Offline est toujours auto-detecte (presence du dossier `Dependencies/`).

---

## v4.0
> Refonte de l'export hardware + nouvelles fonctions de diagnostic + mode capture historique

### Nouveautes

#### Export Hardware
- Format de sortie change de **CSV vers Excel (.xlsx)** avec mise en forme (en-tete colore, bordures, colonne figee)
- Option d'inclure un **snapshot integre dans la cellule** de chaque camera (ancre, redimensionne automatiquement)
- Suppression des colonnes GPS et Activation (inutiles)
- Demande de confirmation avant l'inclusion des snapshots (operation longue)

#### Mode capture historique
- Nouveau selecteur **Live / Image historique** dans la sidebar
- En mode historique : choix de la date et de l'heure (hh:mm)
- Applicable aux trois actions snapshot : Selection, Toutes les cameras, Presets PTZ
- Utilise `Get-Snapshot -Behavior GetNearest` pour trouver l'image la plus proche

#### Diagnostic (nouvelle categorie)
- **Stats Enregistrement (7j)** : sequences, pourcentage de temps enregistre, duree totale, detection de mouvement et statistiques live (FPS, bitrate, resolution) par camera. Export CSV.
- **Informations Licence** : produits licencies, date d'expiration avec alerte si < 30 jours, canaux utilises/total avec alerte si >= 90 %. Utilise `Get-VmsLicensedProducts`.

### Corrections
- Rapport Stockage supprime (les donnees d'espace disque ne sont pas accessibles sans droits WMI sur le serveur distant)
- `Get-VmsLicensedProducts` : gestion correcte des valeurs d'expiration non-date (`"Unrestricted"`)
- Proprietes internes du SDK Milestone filtrees de l'affichage licence (Path, ParentPath, ServerId, etc.)

---

## v3.0
> Fork initial — refonte UX complete

### Nouveautes
- **Journal d'activite colore** : remplacement du TextBox monochrome par un RichTextBox avec codes couleur par niveau (erreur, avertissement, succes, action)
- **Bouton Annuler** : toutes les actions longues peuvent etre interrompues entre chaque iteration
- **Barre de progression** : deterministe (avancement reel) pour les actions iteratives
- **Selecteur de dossier de sortie** : changement du repertoire sans modifier `config.json`
- **Snapshot - Presets PTZ** : progression basee sur le nombre total de presets toutes cameras confondues
- **Grouper par Modele** : verification des doublons avant ajout au groupe

### Corrections
- Encodage du titre de fenetre corrige (`—` affiché correctement via entite XML `&#x2014;`)
- Banniere de demarrage : distinction correcte entre mode hors ligne (cache local) et connexion Internet disponible
- ComboBox mode capture : template sombre complet pour etre lisible sur fond sombre
- `Get-CameraRecordingStats` : parametres corriges (`-StartTime`/`-EndTime`, proprietes `PercentRecorded`/`TimeRecorded`)
- `Get-VmsStorageRetention` : retourne un `[TimeSpan]` directement, `.TotalDays` utilise
- Confirmation avant inclusion des mots de passe en clair dans l'export hardware
