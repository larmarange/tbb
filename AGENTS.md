# AGENTS.md

## Projet

**TBB — Tableau de Bord Budgétaire** : outil de suivi des conventions de recherche
de l'UMR 196 Ceped. Le dépôt héberge **deux versions** de l'application — **v1**
(flexdashboard, stable) et **v2** (bslib, en refonte au chantier D) — sans base de
données : toutes les données proviennent de fichiers Excel chargés par l'utilisateur
dans la sidebar. Tout le contenu (UI, commentaires, noms de variables, commits) est
**en français**.

## Règle absolue : aucune donnée conservée sur le serveur

Les données importées (Excel) et les résultats calculés ne doivent **jamais** être
conservées sur le serveur Shiny : elles doivent disparaître en fin de session.
Contrainte valable pour tout le code (y compris `v1/index_dev.Rmd` et, le cas
échéant, `v2/app.R`).

- **Autorisé** : mémoire R de la session (reactives) et répertoire temporaire de
  session `tempdir()` (fichiers uploadés par Shiny, copie de `rapport.Rmd`,
  fichiers intermédiaires LaTeX, cibles des `downloadHandler`) — nettoyés
  automatiquement par Shiny à la fin de chaque session.
- **Interdits** : `saveRDS`/`readRDS`/`save`, écriture de données utilisateur sur
  le disque en dehors des `tempdir()`/`downloadHandler`, bookmarks Shiny
  (`enableBookmarking`), cookies / `localStorage` / `sessionStorage` contenant des
  données, bases de données, journalisation (log) des données importées.
- `exemples_donnees/` ne doit jamais être inclus dans le déploiement (le
  `manifest.json` ne contient que le code et les gabarits — vérifié).
- État vérifié (déc. 2026) : `v1/index.Rmd` est **conforme** — aucun mécanisme de
  persistance ; les seules écritures disque sont les `downloadHandler` et la copie
  temporaire de `rapport.Rmd`.

## Workflow de développement

> **Périmètre.** Ce workflow décrit la paire `_dev` de l'application
> **flexdashboard**, qui vit dans **`v1/`** (version stable, gelée le temps du
> chantier D). La nouvelle version **bslib** (`v2/`) **n'a pas de paire
> `_dev`** : la promotion v06 a été faite le 26/12/2026 (`app_dev.R` →
> `app.R`, servi par Shiny Server) — le développement de la v2 se fait
> directement dans `app.R` (lancement local : `v2/dev_run.R`). Sous la
> nouvelle arborescence, les archives sont placées dans **`archives/`**.

Le développement se fait dans une **paire** de fichiers `_dev`, parallèle aux
fichiers de production (chemins relatifs à `v1/`) :

| Production (`v1/`) | Développement (`v1/`) | Rôle                              |
|--------------------|-----------------------|-----------------------------------|
| `index.Rmd`        | `index_dev.Rmd`       | application Shiny flexdashboard   |
| `rapport.Rmd`      | `rapport_dev.Rmd`     | gabarit du rapport PDF            |
| `styles.css`       | `styles_dev.css`      | feuille de style personnalisée    |

`index_dev.Rmd` est branché sur `rapport_dev.Rmd` via la constante `rapport_gabarit`
(définie en tête du chunk setup) et sur `styles_dev.css` via le YAML
(`css: styles_dev.css`).

1. Créer `index_dev.Rmd`, `rapport_dev.Rmd` et `styles_dev.css` à partir des
   versions de production.
2. Développer et tester dans les fichiers `_dev` (jeux de données de
   `exemples_donnees/`).
3. Une fois les fonctionnalités stabilisées **et validées** :
   - archiver `index.Rmd` → `index_vNN.Rmd`, `rapport.Rmd` → `rapport_vNN.Rmd`
     **et** `styles.css` → `styles_vNN.css` (**même numéro** `NN`, incrémental,
     ex. `v03`) — les 3 archives sont créées **avant** la promotion (les
     fichiers de production sont ensuite écrasés) ;
   - **rerouter `index_vNN.Rmd` archivé** vers ses versions archivées
     (`css: styles_vNN.css`, `rapport_gabarit <- "rapport_vNN.Rmd"`) pour
     qu'il reste autoportant et ne pointe plus vers les fichiers de
     production remplacés par la promotion (migration des archives v01–v04
     faite le 25/12/2026 ; `styles_v01`–`v04.css` extraites de l'historique
     git) ;
   - promouvoir `index_dev.Rmd` → `index.Rmd`, `rapport_dev.Rmd` → `rapport.Rmd`
     **et** `styles_dev.css` → `styles.css` ;
   - **rebrancher** la constante `rapport_gabarit` de `index.Rmd` sur
     `"rapport.Rmd"` (elle pointait sur `"rapport_dev.Rmd"`, qui n'existe plus
     après la promotion) **et** le YAML de `index.Rmd` sur `css: styles.css`
     (même raison : les références `_dev` n'ont plus d'objet après promotion) ;
   - recréer le couple `_dev` (recopié des versions promues, références `_dev`
     rétablies : `css: styles_dev.css` + commentaires/constante
     `rapport_gabarit <- "rapport_dev.Rmd"`) pour le chantier suivant.

## Documentation : maintenir à jour

Toute modification de l'application qui affecte le comportement visible, les formats
attendus ou la procédure d'usage doit être accompagnée, **dans le même commit**, de
la mise à jour de la documentation correspondante :

- `AGENTS.md` — structure du dépôt, workflow, formats Excel attendus, architecture
  des données.
- `README.md` — description du projet, URL de production.
- Page « Aide » de l'application (section `#Aide` dans `v1/index.Rmd`/`v1/index_dev.Rmd`)
  — mode d'emploi utilisateur : fichiers attendus, explications des options
  (simplification des dépenses, exclusion des dépenses nulles, exercices à prendre
  en compte, exports SIFAC). Les listes de colonnes MAP/SIFAC y sont générées depuis
  `cols_map_requises`, `cols_map_optionnelles_toutes` et `cols_sifac_requises` :
  conserver ces constantes comme source unique de vérité.
- `TBB_fiche_procedure.pdf` — guide / mode d'emploi référencé par la page Aide
  (lien GitHub raw) : à mettre à jour lorsque la procédure d'usage change.
- `metadonnees_modele.xlsx` — modèle Excel lié depuis la page Aide : doit rester
  synchronisé avec les formats attendus (feuilles, offsets `skip`, colonnes) ; toute
  modification du modèle impose de vérifier/mettre à jour les fonctions `lecture_*`.

## Structure du dépôt

Le dépôt héberge **deux versions** de l'application (v1 stable, v2 en refonte)
ainsi que les **archives**. Sur le serveur Shiny (analytics.huma-num.fr), chaque
version vit dans son **sous-répertoire** ; la racine du dépôt est une **page
d'accueil** statique (`index.html`) qui pointe vers les deux. C'est l'absence
d'application à la racine qui permet à Shiny Server de servir chaque
sous-répertoire indépendamment (un `app.R`/`index.Rmd` à la racine prendrait le
pas sur les sous-répertoires).

```
tbb/
├── index.html     ← page d'accueil : « TBB v1 » → v1/,
│                    « Version de développement » → v2/
├── v1/            ← version stable (flexdashboard)   → …/tbb/v1/
├── v2/            ← version de développement (bslib) → …/tbb/v2/
├── archives/      ← versions archivées               → …/tbb/archives/index_vNN.Rmd
├── scripts/       ← scripts de build (get_fonts.R : polices auto-hébergées)
└── (docs, tests et ressources partagées à la racine)
```

### Racine (partagé entre les deux versions)

- `index.html` — page d'accueil statique (routeur vers `v1/` et `v2/`). Le
  libellé de la v1 est « TBB v1 » partout (page d'accueil, navbar de la v2,
  pied de la page Aide — décision utilisateur du 26/12/2026) ; le libellé de
  la v2 (« Version de développement ») passera à « Version moderne » une fois
  la v2 finalisée.
- `metadonnees_modele.xlsx` — modèle du fichier principal de métadonnées (lié
  depuis la page Aide via **GitHub raw** — les liens sont absolus, le déplacement
  des Rmd dans `v1/` ne les casse pas). Son jumeau **ODS**
  (`metadonnees_modele.ods`, même structure — la v2 importe les métadonnées
  dans les deux formats, note ODS du PLAN.md) doit rester **synchronisé** avec
  le XLSX. Attention : les conversions ODS (LibreOffice) transforment les
  cellules datées en chaînes formatées « jj/mm/aaaa » — le repli ODS de
  `recoder_dates_excel()` (v2 uniquement) les reconvertit.
   **Copie embarquée pour la v2** : `v2/www/modele/metadonnees_modele.{xlsx,ods}`
   (décision onboarding O3 — l'onglet « Aide » de la v2 les sert en liens
   relatifs, fonctionnement hors ligne / déploiement). Cette copie **duplique**
   les fichiers de la racine : à **recopier** à chaque modification du modèle
   de la racine, sinon la v2 servirait un modèle périmé.
- `TBB_fiche_procedure.pdf` — document de procédure (référentiel métier, lié
  depuis la page Aide via GitHub raw).
- `exemples_donnees/` — jeux de données permettant de **tester l'application**
  (**ignorés par git**, présents localement) :
  - **PRINCESSE** : `metadonnees_PRINCESSE.xlsx` (+ version **ODS**
    `metadonnees_PRINCESSE.ods`, conversion LibreOffice — sert à tester
    l'import ODS et le repli dates formatées),
    `depenses_MAP_PRINCESSE_septembre_2025.xlsx`,
    `ventilation_budgetaire_PRINCESSE.xlsx` (un seul fichier MAP) ;
  - **`dotation_ceped/`** : `metadonnees_dotations_IRD-INSERM-UPC_2026.xlsx`,
    **deux fichiers MAP** `depenses_MAP_196R02_v2026-12-11.xlsx` et
    `depenses_MAP_8144A2_v2026-12-11.xlsx` (à charger **ensemble** — ils
    partagent 2 numéros de commande, testent la fusion multi-fichiers),
    `depenses_sifac_H02R196_v2026-12-07.xlsx` (plusieurs lignes par n° de
    flux), `ventilation_budgetaire_v2026-12-11.xlsx`.
  À charger dans l'app pour valider les modifications (métadonnées + dépenses
  MAP/SIFAC + ventilation).
- `tests/` — suite de tests **testthat** (chantier B.0) : caractérisation des
  fonctions pures de l'application. Lancer depuis la racine :
  `Rscript tests/testthat.R`. Le harnais (`tests/testthat/helper-app.R`) extrait
  les chunks R de `v1/index_dev.Rmd` (à défaut `v1/index.Rmd`) et les évalue sans
  session Shiny ; `d_exemples()` pointe vers `exemples_donnees/` **à la racine** ;
  les tests utilisant les jeux locaux sont sautés si ceux-ci sont absents.
- `install_packages.R` — installation rapide des paquets R requis (dépendances
  directes ; voir `README.md`).
- `README.md`, `AGENTS.md`, `PLAN.md`, `LICENSE`, `tbb.Rproj` — documentation et
  projet RStudio.
- `manifest.json` — manifest rsconnect. **Périmé** depuis la réorganisation (il
  cible l'ancien `index.Rmd` à la racine) ; à régénérer pour `v2/app.R` à la
  promotion v06 (déploiement Connect Cloud). Ne pas éditer à la main.

### `v1/` — version stable (flexdashboard)

L'application en production, en mono-fichier Rmd. Le couple `_dev` (voir le
workflow de développement) vit ici.

- `index.Rmd` — l'application en production (~2600 lignes : YAML flexdashboard +
  chunks R de calcul + sections markdown). **Ne pas modifier directement pour les
  nouvelles fonctionnalités** (voir workflow de développement).
- `index_dev.Rmd` — copie de travail pour le développement des nouvelles
  fonctionnalités/versions. Organisé en zones marquées par des bannières de
  commentaires R (« `# Titre ---…` », jusqu'à la 80e colonne) avec sommaire en
  tête du chunk setup ; les sous-commentaires indentés dans les fonctions ne sont
  pas des bannières.
- `rapport.Rmd` — gabarit du rapport PDF (production), rendu par le
  `downloadHandler` « Exporter en PDF » avec une liste de `params`. Nécessite
  LaTeX (pdfLaTeX, format landscape).
- `rapport_dev.Rmd` — copie de développement du gabarit PDF ; `index_dev.Rmd` y
  est branché via la constante `rapport_gabarit`.
- `styles.css` — CSS personnalisé du dashboard (**production**) ; archivé en
  `archives/styles_vNN.css` à chaque promotion.
- `styles_dev.css` — copie de développement de `styles.css` ; référencée par le
  YAML de `index_dev.Rmd` (`css: styles_dev.css`).

### `v2/` — version de développement (bslib, chantier D)

La nouvelle application, migrée de flexdashboard vers **Shiny bslib** (décisions
consignées dans `PLAN.md`, chantier D).

- `app.R` — application Shiny bslib du socle D.0 (**production depuis la
  promotion v06 du 26/12/2026** — ex-`app_dev.R`, renommé pour que Shiny
  Server la serve ; le harnais testthat et `dev_run.R` s'y sont
  recâblés) : thème aux couleurs Ceped, polices auto-hébergées (RGPD), navbar +
  sidebar repliable + tiroir d'aide. **Découpage en plusieurs fichiers .R
  possible si pertinent** (modules, `R/`) — la contrainte « mono-fichier »
  héritée de flexdashboard ne s'applique plus à la v2 (décision du
  25/12/2026 ; PLAN.md D.5). Une future version majeure irait dans un
  sous-répertoire `v3/` (convention analogue).
  **Import par « chips » harmonisés (onboarding, décision PLAN.md O1)** :
  les 4 sources (métadonnées, MAP, SIFAC, ventilation) partagent le même
  mécanisme — sections numérotées de la sidebar, bouton « + Ajouter »
  (MAP/SIFAC, multi-fichiers) ou « Charger » (métadonnées/ventilation,
  mono-fichier, remplacé à l'ajout), puce retirable par fichier avec
  statut ✔/✖, liste d'erreurs par fichier invalide (fond rouge clair —
  lisible sur le pétrole). Validation par source : fonctions pures
  `valider_*` → `list(ok, raison, donnees)` (chip ✔/✖ + pipelines
  partagent la même validation mémoïsée). La lecture/vérification SIFAC
  (`cols_sifac_requises`, `lire_sifac`, `verifier_sifac`) est portée de
  la v1 ; **le pipeline de données SIFAC est branché** (fusion
  `fusionner_sifac` → `depenses_sifac_brutes()` → branche SIFAC de
  `tableau_intermediaire()` — décisions S2–S7 : `engage` = Σ engagé −
  Σ payé, `reserve` = `bloque` = 0, nature « Fonctionnement », `ae`/`cp`
  auxiliaires, `bf` = `sr` = NA, année par ligne + `min` à la dépense) —
  les dépenses SIFAC alimentent donc le tableau des dépenses, la vue
  annuelle et la modale de détail. **Validation de la ventilation** :
  `valider_ventilation` vérifie la structure du fichier au chargement
  (feuilles `configuration` et `ventilation`, en-tête en ligne 1,
  colonnes `cols_feuille_configuration` / `cols_feuille_ventilation` —
  contrat figé ci-dessous) ; `donnees` (les deux feuilles brutes)
  initialise l'**état en mémoire** de la ventilation (`rv_vent` — E4) ;
  le statut sidebar annonce le nombre de rubriques / affectations
  (comptes sur les ids non NA), la saisie en mémoire et les
  affectations orphelines.
  **Identité du projet (navbar + Synthèse)** : dès qu'un fichier de
  métadonnées est chargé, le champ `nom` remplace l'identité de
  l'application dans la **marque de la navbar** (`output$marque_nom`,
  troncature + infobulle si nom long) et le **titre** de la page
  Synthèse (`output$titre_projet`) ; le champ `porteur` remplace le
  **sous-titre** (`output$sous_titre_projet`) — helper pur
  `champ_meta()` (trim ; NULL si colonne absente / vide / NA).
  L'encadré « Aucune métadonnée chargée — mode partiel »
  (`accueil_note`) ne s'affiche que si des dépenses MAP ou SIFAC sont
  chargées **sans** métadonnées (placé avant la section Budget) ; la
  section **Budget** (`vb_budget` : 3 tuiles — budget total en pétrole,
  **Disponible en teal de la marque** (solde budgétaire, PAS une
  composante — décision du 26/12/2026 ; texte blanc), consommation au
  feu tricolore **en teinte claire** (`teinte_cellule` — les couleurs
  pleines restent réservées aux composantes, décision du 26/12/2026))
  et **Composantes de la dépense** (`vb_composantes` : 4 tuiles —
  réservé / engagé / payé / bloqué, couleurs au sens métier) ne
  s'affichent que si des métadonnées OU des dépenses sont chargées.
  Tuile **« Consommation du budget »** (décision utilisateur du
  26/12/2026, `output$tuile_conso_budget` — mêmes gardes) : tableau
  agrégé par **nature de dépense** (`tableau_conso_budget(dep, rep)`)
  + une ligne « Total » **en gras** (reactable n'ayant pas de style
  par ligne, le style est porté par toutes les colonnes et ferme sur
  les libellés) ; colonnes « Prévisionnel » (feuille `repartition`),
  « Consommé », « Part consommée » (Consommé / Prévisionnel —
  **rouge au-delà de 100 %** + **barre horizontale en fond** dont la
  largeur est le pourcentage **borné à 0–100 %**, teinte claire du feu
  tricolore — `creer_style_part_consommee` ; pourcentage rendu par
  `label_pourcent` (renderer), données NUMÉRIQUES pour le tri) et
  « Disponible » (Prévisionnel − Consommé) ; **négatifs en rouge** ;
  nature sans prévisionnel → Prévisionnel 0 (sémantique D9) et Part
  « — » ; sans prévisionnel (rep NULL) → colonnes Prévisionnel / Part
  / Disponible omises ; sans dépenses → Consommé = 0.
  **Texte des cellules ET des en-têtes à 14 px** (demande utilisateur
  du 26/12/2026 — `#tuile_conso_budget .rt-td, #tuile_conso_budget
  .rt-th { font-size: 14px }`, plus lisible que le défaut).
  Panneau **« Informations générales »** (`meta_panel` — quand des
  métadonnées sont chargées) : carte à icône `circle-info`
  (décision du 26/12/2026 — même icône que la note de la tuile
  « Consommation du budget », cohérence visuelle) listant les
  métadonnées du projet (`lister_metas()`).
  **Onboarding (décision PLAN.md O1–O2)** : carte « Premiers pas » sur la
  page **Synthèse** (ex-« Accueil », renommée) — checklist des 4 sources
  avec statut vivant (✔ fichier valide chargé) ; **l'ordre de chargement
  n'est pas imposé**. Masquée automatiquement **seulement quand les 4
  sources sont chargées**, ou via un bouton « Fermer » manuel
  (`tag$button` + `Shiny.setInputValue`, pas `actionButton`) ; **réouverte
  si ni dépenses ni métadonnées ne sont chargées APRÈS en avoir eu**
  (suppression de tous les fichiers — la fermeture manuelle est alors
  remise à zéro ; en session neuve, un clic sur « Fermer » reste fermé).
  **L'encart confidentialité (`.confid-app`) est intégré à cette tuile**
  (plus de bannière pleine largeur en tête de Synthèse) ; le rappel
  permanent reste le badge `.badge-confid` de la sidebar. La tuile contient
  aussi un **lien vers l'onglet « Aide »** (« Consulter l'onglet « Aide » »,
  navigation par clic sur l'onglet `role="tab"` — clé = titre, ids bslib
  aléatoires). Sections d'import numérotées (1→4) dans la sidebar sous
  l'intertitre « Fichiers de données » ; options sous « Options » —
  **intertitres de section** avec icônes **reprises de la page Aide**
  (`table` / `sliders`) ; pas de modale de bienvenue (préférence
  utilisateur du 26/12/2026).
  **Menus déroulants de la navbar (`nav_menu`) en thème CLAIR** : le
  contexte `navbar-inverse` (navbar pétrole) rendait les dropdowns gris
  foncé ; les variables Bootstrap du dropdown sont redéfinies en clair
  (fond blanc, texte charbon, survol menthe pâle, **sélection teal de la
  marque** `#3b9e95` + blanc — décision du 26/12/2026, plus clair que le
  pétrole initial ; items **sans coins arrondis**, hover et sélection ;
  menu **au-dessus du bouton de repli de la sidebar** — `z-index: 1002`,
  le toggle bslib `.collapse-toggle` étant à 1000 et l'ordre du DOM
  laissant sinon la sidebar passer devant — CSS scoped
  `.navbar .dropdown-menu`).
  **Navbar simplifiée (décision utilisateur du 26/12/2026)** : depuis la
  suppression des pages « Détails MAP » / « Détails SIFAC » (S10),
  « Synthèse », « Vue annuelle » et « Dépenses » sont des **liens
  directs** — plus de menus « Vue d'ensemble » (2 items) ni « Dépenses »
  (1 item) ; l'onglet « Détail des dépenses » est renommé « **Dépenses** »
  (le titre de la carte de la page et les commentaires internes restent
  « Détail des dépenses »). Les trois entrées racine portent une **icône**
  (`nav_panel(icon = ...)` — argument NOMMÉ, un argument positionnel est
  interprété comme du contenu) : `gauge-high` (tableau de bord —
  Synthèse, ex-`house` — S21, décision utilisateur du 26/12/2026) /
  `chart-simple` / `euro-sign` —
  les MÊMES icônes que les titres du tiroir d'aide contextuelle (cohérence
  visuelle) ; l'icône est un `<i>` sans texte, donc le textContent de
  l'onglet reste son titre et les JS clé = TITRE ne changent pas. Seul
  « Ventilation » reste en menu déroulant — avec ses **trois sous-pages**
  (décision E4.3 du 26/12/2026 : « Rubriques (configuration) »,
  « Affectation des dépenses », « Consommation par rubrique » ; les
  trois titres sont dans le JS `CLES` avec la clé commune
  `ventilation`). JS de visibilité et
  de suivi d'onglet inchangés (clé = TITRE) ; **piège vérifié au
  navigateur (26/12/2026)** : le HTML statique des onglets ne porte PAS
  `role="tab"` (bslib ne le rend côté serveur), mais le DOM runtime oui —
  ajouté par le mécanisme d'accessibilité de bslib/shiny —, donc les
  sélecteurs JS `.navbar a[role='tab']` fonctionnent (ne pas conclure à
  un selector mort en inspectant le HTML source).
  **Visibilité des onglets selon les fichiers chargés (décision
  utilisateur du 26/12/2026)** : au démarrage, seuls « Synthèse » et
  « Aide » sont accessibles ; les autres entrées dépendent des sources
  chargées (critère « au moins un fichier valide », celui de la
  checklist « Premiers pas ») — « Vue annuelle » : métadonnées OU MAP
  OU SIFAC (le prévisionnel des métadonnées suffit — « prévisionnel
  seul affiché ») ; **« Dépenses » : masquée tant qu'IL N'Y A AUCUNE
  dépense** (révision du 26/12/2026 — au moins une ligne dans le
  tableau intermédiaire `tbl_inter()`, toute source ; critère STABLE,
  avant les options « exclure les dépenses nulles » / « simplification
  AE » — l'onglet ne disparaît pas au survol d'une option ; la page
  serait vide, la Synthèse et la Vue annuelle restent) ; le menu
  « Ventilation » : au moins une source chargée (dépenses à affecter,
  ou fichier de ventilation — la configuration peut se construire dans
  l'app sans fichier importé, E4) ; la sous-page « Affectation des
  dépenses » porte une clé JS DISTINCTE `affectation` : masquée tant
  qu'aucune rubrique (catégorie de ventilation) n'est définie OU
  qu'il n'y a aucune dépense (révisions du 26/12/2026 — rien à
  affecter sans rubriques ni dépenses). NB : les onglets « Détails
  MAP » / « Détails SIFAC » ont été **supprimés** (26/12/2026 —
  absorbés par la modale de détail d'une dépense, S10 ; cf. plus
  bas). Un menu déroulant dont toutes les
  entrées sont masquées est masqué ; si l'onglet actif est masqué,
  retour automatique sur « Synthèse ».
  Calcul en **fonction pure testable** (`nav_dispo_calc`) + reactive
  `nav_dispo` ; envoi au client par **message personnalisé**
  `nav_visibilite` ; le JS (dans le `<head>`, clé = TITRE de l'onglet —
  ids bslib aléatoires) masque les `<li>` et menus, avec un **défaut
  navbar minimale** avant le premier message (état initial correct sans
  fichier chargé).
  **Pages E1 (26/12/2026)** : « Vue annuelle » (ex-« Prévisionnel &
  Consommation annuelle », renommé le 26/12/2026 — JS de nav et tiroir
  d'aide re-calés sur le nouveau titre) et « Détail des
  dépenses » implémentées (avant E2). Vue annuelle : graphe
  ggplot **statique** (décision D5 — PNG via `plotOutput`, comme la v1 ;
  **barres HORIZONTALES** — décision du 26/12/2026, harmonisation avec
  le graphe « Consommation par rubrique » : un bandeau par exercice
  (facettes en LIGNES), deux barres par exercice « prévisionnel » /
  « consommé » ; hauteur DYNAMIQUE via `uiOutput` dédié
  (`conso_annuelle_plot_zone`, même principe que le graphe ventilation) ;
  **thème ggplot moderne** (`theme_gg_tbb` — dérivé de `theme_minimal` :
  police Open Sans, ni ticks ni grille mineure, bandeaux de facettes en
  gras pétrole de marque **et HORIZONTAUX** (angle 0 — S19), texte des
  axes adouci, **légende en BAS**) +
  **grille claire** `grey90` sur l'axe des valeurs SEUL (axe catégoriel
  éteint) ;
  **taille du texte GLOBALE du graphe réduite**
  (`base_size` 10 par défaut, 9 si >= 10 facettes — helper PUR
  `taille_base_ggplot` ; défaut initial 12, ramené à 10 sur retour
  utilisateur du 26/12/2026 — texte trop grand, particulièrement dans le
  rapport où les graphes sont embarqués en 6,5 in ; un bandeau par
  exercice (graphe annuel) ou par rubrique (graphe ventilation, jusqu'à
  33 sur la dotation) ; câblé dans `plot_conso_annuelle` et
  `plot_conso_ventilation` — app ET rapport) ;
  **couleurs des graphes écartées des composantes** (`echelle_conso`) :
  engagé (non payé) → **cyan `#66CCEE`** (« début du process », plus
  clair — la limite bleu/vert était difficile à distinguer ; le bleu
  RESTE la couleur d'Engagé dans tuiles/tableaux) et prévisionnel
  → **pétrole `#003d4c`** (cohérent avec le badge « Budget total » de la
  Synthèse, dont c'est la somme du prévisionnel) ; même traitement pour
  le graphe de ventilation) ;
  **pas de colonne « TOTAL »** — la barre TOTAL écrasait les années —
  et **prévisionnel seul
  affiché** quand il n'y a pas de dépense mais des métadonnées ;
  décisions utilisateur du 26/12/2026) +
  tableau de synthèse reactable (révisé le 26/12/2026 — **orientation
  NON transposée** : une ligne par nature, **une colonne par année** et
  colonne « Total » **en gras** ; les indicateurs Prévisionnel / Part
  consommée / Disponible ont été **retirés** de ce tableau — le
  prévisionnel par année a la table « **Prévisionnel annuel** »
  (`tableau_repartition`, même orientation, carte renommée) et la
  consommation par nature sa tuile « Consommation du budget » sur la
  Synthèse — ; **négatifs en rouge**) ; fonctions pures
  `tableau_consommation_annuelle(conso)` (le paramètre `rep` a été
  supprimé),
  `plot_conso_annuelle(conso, rep)`. L'alerte D9 « natures
  consommées sans prévisionnel » (`alertes_natures_sans_previsionnel`)
  a été **supprimée** le 26/12/2026 (S17 — la garde D9 reste dans les
  tableaux : prévisionnel 0 et part « — »). Tuile **« Consommation par
  exercice, CFI et eOTP »** (décision du 26/12/2026, PLAN.md S9) :
  tableau agrégé par compte (`tableau_conso_exercice_cfi_eotp`, depuis
  `tableau_agrege(tbl_inter())`) — la nature reste colonne (clé de
  l'agrégat) mais pas du titre ; colonnes Exercice / CFI / eOTP en
  **largeur réduite** (Exercice à **90 px** — 70 px coupait l'intitulé,
  retour utilisateur du 26/12/2026). **Mises en forme IDENTIQUES au détail des
  dépenses (décision du 26/12/2026)** : `tableau_conso_exercice_cfi_eotp`
  est une table **NUMÉRIQUE** (comme `tbl_depenses` — statuts /
  surbrillance / info-bulle calculés depuis les valeurs numériques),
  montants **formatés par reactable** (`colFormat`, locale « fr » —
  « 1 234,56 € » ; décision du 26/12/2026 : les DONNÉES restent
  numériques pour le tri et la détection des non-nuls / négatifs /
  zéros ; `label_euro` **seulement dans les renderers** — tag statut
  Total, info-bulle AE/CP) ; colonne **« Total »
  en gras + tags de statut** (`statuts_colonne_total`) ;
  **surbrillance des composantes non nulles** (fond clair de leur
  couleur + gras — Réservé / Engagé (non payé) / Payé / Bloqué) ;
  **négatifs en rouge et zéros grisés** (`style_rouge_negatif` avec
  `gris_si_nul = TRUE` — rouge danger `#B24C59`, gris `#9a938c`).
  Valeurs brutes AE/CP (S1) portées en colonnes **masquées**
  (numériques) et exposées en **info-bulle** sur « **Engagé (non
  payé)** » (`creer_cellule_survol_ae_cp` — « AE consommés : X € - CP
  consommés : Y € », signe moins, une seule ligne ; lignes non-MAP sans
  info-bulle) ; **AVANT simplification** (texte sous le titre, classe
  `.note-explicative` ; l'option « Simplification AE » ne l'affecte
  pas) ; réactif partagé `tbl_inter()` consommé par `depenses()` et
  cette tuile.
  Détail des
  dépenses : tableau
  reactable (`tbl_depenses(dep, vent, config)` — colonnes « Identifiant »
  et « Ventilation » dès qu'un fichier de ventilation valide est chargé)
  + explications (dont simplification MAP quand des fichiers MAP sont
  chargés) + exports CSV/Excel/ODS/impression. **Montants NUMÉRIQUES
  formatés par reactable** (`colFormat`, locale « fr » — « 1 234,56 € »
  ; décision du 26/12/2026 : tri numérique + détection des non-nuls /
  négatifs / zéros conservées, exports fichiers intacts ; `label_euro`
  seulement dans le renderer du tag statut « Total ») ; table
  d'impression identique
  (WYSIWYG). **Montants négatifs en rouge** (`style_rouge_negatif` —
  reports d'engagement visibles en rouge quand la simplification est
  désactivée, décision du 26/12/2026, même traitement que la tuile
  « Consommation par exercice »). **Colonne « Total » en tags
  colorés de statut** (décision utilisateur du 26/12/2026) :
  `statut_depense()` (PURE, calculée APRÈS simplification — les composantes
  en entrée sont celles affichées) attribue à chaque dépense un libellé +
  une couleur (7 règles : dépense nulle, totalement payée, fonds bloqués,
  en attente-réservation non soldée, engagée non payée / partiellement
  payée — même bleu, solde négatif ; couleurs de la palette métier ;
  tolérance d'un demi-centime `tolerance_euros`) ; le montant s'affiche
  dans un tag au fond de la couleur du statut, libellé en info-bulle
  native (`title`) — renderer `creer_cellule_statut()` branché via le
  paramètre `tags_statut` de `reactable_std()` (table affichée ET table
  d'impression). **Texte blanc sur le vert, le rouge, le bleu et le teal**
  (`fg_blanc_force` — décision du 26/12/2026 ; le vert/rouge du feu
  tricolore partagent les mêmes hex). **Sélecteur « Lignes par page »**
  sous le tableau (`show_page_size` de `reactable_std`, décision du
  26/12/2026). **L'impression d'un tableau copie les `<link>` ET les
  `<style>` inline** (`imprimer_tableau` — sans quoi les règles à base de
  classes comme `.badge-statut` — padding, coins arrondis — seraient
  perdues dans la fenêtre d'impression ; constat utilisateur du
  26/12/2026). **Colonnes « Nature de la dépense », « Identifiant » et
  « Notes » masquées à l'affichage** (`colonnes_cachees` de
  `reactable_std` → `colDef(show = FALSE)` ; CONSERVÉES dans les exports
  CSV/Excel/ODS) et **exposées dans la MODALE de détail** (le clic sur
  le descriptif ouvre la modale — décision du 26/12/2026, S10 ; cf. le
  paragraphe « Modale de détail » ci-dessous) ; la table d'impression
  reprend le même masquage (descriptif en texte brut — le lien vers la
  modale n'a pas de sens dans une fenêtre d'impression).
  **Filtres globaux COMPACTS (décision utilisateur du 26/12/2026)** :
  ligne de selects au-dessus du tableau (`filtres_depenses_ui`, output
  dédié `$depenses_filtres` — INDÉPENDANT de la table : un select rendu
  dans le même output que la table (qui dépend des filtres) serait
  remonté à chaque changement de filtre et sa valeur réinitialisée —
  piège du remontage, cf. « Pièges connus ») : par **exercice**,
  **nature**, **CFI**, **eOTP** (choix déduits du tableau intermédiaire
  `tbl_inter()`), **statut de la dépense** (`statut_depense`, option
  « (sans statut) » = sentinelle `__aucun__`), **source**
  (`source_depense` : MAP / SIFAC / Métadonnées — rh_/dep_ regroupés)
  et — uniquement si un fichier de ventilation valide est chargé —
  **ventilation** (libellé « Ventilation », sentinelle
  `__non_ventilees__`). Filtrage par fonctions
  pures `filtrer_tbl_depenses` + `ids_cfi_eotp` (sentinelles non vides,
  convention AGENTS) ; la table affichée ET la table d'impression
  partagent la table filtrée (`tbl_depenses_filtree` — WYSIWYG), les
  **exports fichiers restent la table complète**. Ligne explicative «
  Cliquez sur la description d'une dépense pour en afficher les
  détails » (`.note-explicative`) ; boutons d'export/impression
  COMPACTS (`.depenses-actions`, statiques dans `page_depenses`, icône
   d'impression Font Awesome sur « Imprimer ») ;
  lien Description SANS souligné (`.description-lien` — décision du
  26/12/2026). Tests : `test-v2-pages.R` (filtres : fonctions pures +
  UI).
  **« Exclure les dépenses nulles » avec tolérance demi-centime**
  (`est_virtuellement_nul(montant)` — décision du 26/12/2026 : les
  résidus flottants affichés « 0,00 » sont masqués, cohérence avec le
  statut « Dépense nulle » ; infobulle sidebar, glossaire et page Aide
  alignés). Les statuts v1 « exercice précédent » / « remboursement »
  sont écartés (états compensés par la simplification) ; la **modale de
  détail** (S10) réutilise `statut_depense()` (tag du Total). Mécanisme
  tableaux/exports
  porté de la v1 (C5/D4) : `lang_fr`, `reactable_std`,
  `boutons_export_std`, `slug_projet`, `nom_export_tableau(prefixe,
  extension, projet)`, `ecrire_export_tableau`,
  `enregistrer_exports_tableau(id, data, output, nom_projet)` (exports
  des TABLEAUX ; le fichier de ventilation a son propre downloadHandler
  — contrat deux feuilles, E4, mais partage `slug_projet`). `ggplot2` et
  `reactable` chargés en v2 (paquets déjà
  confirmés). Deux bugs latents de `tbl_depenses` (v1) corrigés en v2
  (PLAN.md A32/A33 : « NA | note » ; Notes effacées pour les dépenses non
  ventillées). Tests : `tests/testthat/test-v2-pages.R`.
  **Modale de détail d'une dépense (décision PLAN.md S10, 26/12/2026)** :
  remplace les pages placeholders « Détails MAP » (E2) et « Détails
  SIFAC » (E3) — **annulées, onglets supprimés** (nav, `nav_dispo_calc`,
  JS `CLES`, tiroir d'aide). Le **descriptif d'une dépense** du tableau
  « Détail des dépenses » est un **lien cliquable**
  (`creer_cellule_lien_description` — remplace l'info-bulle au survol de
  `creer_cellule_description`, supprimée) qui envoie l'**identifiant** de
  la dépense (`Shiny.setInputValue('depense_clic', …, priorité event)` —
  chaque clic déclenche l'observateur serveur, même pour la même dépense ;
  id échappé via `jsonlite::toJSON`) ; **PAS de `href`** : reactable
  passe par reactR, qui sérialise le `onclick` en `onClick` React où
  `return false` N'ANNULE PAS la navigation par défaut — un `<a>` sans
  href n'a aucune action par défaut (curseur pointeur via CSS
  `.description-lien`, hover teal de la marque). L'observateur
  `observeEvent(input$depense_clic)` appelle `showModal()` avec le
  contenu construit par la fonction PURE `modale_depense(dep, id, inter,
  map_brut, pers, ad, sifac_brut, vent, config)` depuis les MÊMES
  réactifs que le tableau (`depenses()`, `tbl_inter()`,
  `depenses_map_brutes()`, `personnel()`, `autres_depenses()`,
  `depenses_sifac_brutes()`, `vent_donnees()`). Contenu COMPLET en
  disposition **COMPACTE** (décision utilisateur du 26/12/2026) :
  **croix de fermeture** dans le coin haut droit (helper partagé
  `croix_fermer_modale()` — `.modale-fermer-haut`, `data-bs-dismiss`
  Bootstrap ; shiny's `modalDialog` ne rend AUCUN bouton de fermeture
  par défaut — v1.16, il n'existe pas de paramètre `closebutton`) +
  bouton de fermeture **compact** en pied de
  modale (`btn-sm`) ; en-tête (description + **badge source** déduit du
  préfixe d'id `map_`/`rh_`/`dep_`/`sifac_` + identifiant stylé comme
  les notes des tuiles — `.note-explicative`) ; **première LIGNE de
  synthèse** (`.modale-resume`) : Total en **tag de statut**
  (`statut_depense()`), libellé du statut en clair, nature, année et
  **rubrique** (`rubrique_depense()` — jointure id_depense →
  id_ventilation → rubrique) ; **notes de la dépense puis
  note de ventilation JUSTE APRÈS**, au MÊME style que le champ Note
  (`.note-explicative` — décision utilisateur du 26/12/2026 ; note de
  ventilation = colonne « notes » de la feuille ventilation,
  `note_ventilation()`) ; **composantes en
  MINI-TUILES** (`.modale-composantes` / `.modale-tuile` — rappel des
  tuiles « Composantes de la dépense » de la Synthèse, fonds au fond
  plein des couleurs métier + `fg_lisible`) : UNE ligne, ou DEUX lignes
  (« Sans simplification » / « Avec simplification ») quand la
  simplification a corrigé des valeurs négatives — comparaison des
  sommes AVANT simplification (`inter`) avec les valeurs affichées
  (`dep`) ; **auxiliaires sur UNE ligne** (`.modale-aux`) : AE
  consommés + CP consommés pour MAP / SIFAC (les MAP ajoutent blocage
  de fond + solde réservations — S1 : seule exposition UI hors exports) ;
  **répartition par compte** (`tbl_inter()` filtré, AVANT simplification)
  stylée « comme ailleurs » (`table_modale` : colonne Total en **tag de
  statut** par ligne — `colonne_tag` + `statuts_tag` —, composantes en
  **fond clair** de leur couleur + gras si non nulles — `surbrillance` ;
  colonnes AE / CP consommés ajoutées pour MAP / SIFAC) ; **lignes
  brutes de la source** en style COMPACT (`.modale-brutes` — police
  réduite, **ligne survolée surlignée** au teal pâle de la marque,
  **colonnes riches en texte élargies** — `min-width` proportionnelle
  au contenu le plus long, plafonnée à 34ch, seuil 16 car. — évite des
  lignes trop hautes ; la table déborde dans `.modale-defile`) avec
  les **colonnes clés en premier** (MAP : Exercice / CF - Code (CFI) /
  eOTP : Code (eOTP) / AE consommés / CP consommés / Solde réservations
  / Blocage de fond ; SIFAC : Date initiale de l'engagement / Centre
  fin. / Elément d'OTP / Montant engagé HTR / Montant payé HTR) — MAP : **toutes les colonnes du
  fichier importé**, hors colonnes internes ajoutées par `nettoyer_map`
  (`cols_map_internes`) ; SIFAC : toutes les colonnes du fichier, du
  flux ; métadonnées : feuilles `personnel` / `autres_depenses`. Les
  **titres de sous-sections** de la modale reprennent le style des
  intertitres de la sidebar (`titre_section_modale` /
  `.modale-titre-section` — capitales, lettrage, en pétrole sur fond
  clair). La modale est élargie à
  **90 % du viewport** (`.modal-dialog { max-width: 90vw }`) et les
  tables sont enveloppées dans un conteneur **défilant horizontalement**
  (`.modale-defile`, `overflow-x: auto`) — les tables larges
  (lignes brutes MAP/SIFAC, nombreuses colonnes) défilent au lieu de
  déborder (constat utilisateur du 26/12/2026). Les tables de la modale
  sont en **HTML simple** (`table_modale` — PAS de reactable : vue
  statique, et un widget reactable injecté dans un contenu `showModal`
  n'est pas garanti initialisé) ; `table_modale` **coerce les colonnes
  logiques en numérique** (colonnes vides lues comme logiques par
  readxl — sinon `label_euro` échoue ; cf. « Pièges connus ») ; CSS
  `.modale-*` (badge pétrole, tableaux, rouge danger `#B24C59`).
  Description NA → « — » (lien conservé si l'id existe) ; id introuvable
  → `NULL` (défensif, pas de modale). Tests : `test-v2-pages.R`
  (renderer, `rubrique_depense`, `modale_depense` par source + id
  inconnu + SIFAC/MAP colonnes + ordre des colonnes clés + note de
  ventilation + deux lignes de tuiles si simplification, `table_modale`
  garde logique),
  `test-v2-donnees.R` (`nav_dispo_calc` sans clés map/sifac, tiroir
  d'aide), `test-v2-intermediaire.R` (branche SIFAC, bug logique).
  **Ventilation budgétaire — trois pages (décisions PLAN.md E4.1–E4.5,
  26/12/2026)** : le menu déroulant « Ventilation » porte « **Rubriques
  (configuration)** », « **Affectation des dépenses** » et
  « **Consommation par rubrique** » (E4.3 ; les trois titres sont dans
  le JS `CLES`, clé commune `ventilation` pour « Rubriques » et
  « Consommation », clé DISTINCTE `affectation` pour « Affectation des
  dépenses » — masquée sans rubriques ni dépenses, cf. plus bas).
  L'état de la ventilation vit
  **en mémoire** (`rv_vent` — reactivesValues : configuration BRUTE,
  affectations, drapeau `saisie_locale`, fichier en attente de
  confirmation) — jamais sur le
  disque (règle absolue) ; il est initialisé depuis le fichier importé
  et **ré-initialisé à chaque (ré-)import ou retrait de la puce**, avec
  notification explicite si une saisie en mémoire est écrasée (E4.4 —
  `compter_affectations_eccrasees`). **Rechargement d'un fichier avec
  CONFIRMATION si une saisie en mémoire existe** (révision du
  26/12/2026 — E4.7) : hook `avant_ajout` OPTIONNEL de la fabrique
  `creer_chips` (`avant_ajout_ventilation` retourne FALSE = ajout
  DIFFÉRÉ) → `modale_confirmation_ecrasement_vent_ui` (fichier en
  attente dans `rv_vent$pending_ecrasement` ; « Écraser et charger »
  rejoue l'ajout de la puce — remplacement mono-fichier —, « Annuler »
  purge l'attente ; la **croix** de la modale est câblée sur
  `input$vent_ecraser_annuler` via `onclick` — Annuler = purger +
  remettre le fileInput à neuf par le nonce) ; sans saisie en mémoire,
  chargement DIRECT (rien à perdre). Un fichier INVALIDE remplace aussi
  l'état — la confirmation s'applique quand même (le message l'annonce).
  **Page Rubriques** : reactable **SANS sélection** — boutons
  **Modifier / Supprimer PAR LIGNE** (colonne « Action »,
  `creer_cellule_actions_config` — `tags$button` + `Shiny.setInputValue`
  priorité event, PAS de `href` — piège reactR ; clé = **indice de ligne**,
  fiable pour les lignes importées sans identifiant, la table n'ayant ni
  tri ni recherche ni pagination) — décision utilisateur du 26/12/2026,
  remplace la sélection par cases + boutons globaux. Modale formulaire
  (ajout/édition ; validation BLOQUANTE `valider_rubrique` — identifiant
  obligatoire et unique ; édition **par indice** `maj_ligne_config(index =)`
  — nécessaire pour les lignes importées sans identifiant) **refondue**
  (décisions du 26/12/2026) : icône `folder` ; croix de fermeture dans le
  coin haut droit (helper partagé `croix_fermer_modale()` — même mécanisme
  que la modale de détail) ; **bulles d'aide contextuelles** (`aide_tip` —
  identifiant : unicité + nom de code court, groupe : regroupement dans le
  tableau « Consommation par rubrique », prévisionnel : point OU virgule
  décimal + comparaison au budget — textes inspirés de l'onglet
  « Instructions » de la v1) ;
  **conversion snake_case À LA VOLÉE** de l'identifiant (script délégué
  `input` dans le `<head>` — minuscules, sans accents NFD, espaces et
  ponctuation → `_`) ; **suggestions des groupes existants** (datalist
  HTML5 `#vent_cfg_groupes_list`, associée au champ par le script
  `shown.bs.modal` — `textInput` n'émet pas d'attribut `list` ; saisie
  libre d'un nouveau groupe toujours possible) ; présentation **compacte**
  (`.modale-form-rubrique` — texte à la taille des boutons `btn-sm`
  (0,875 rem), labels **semi-gras** (600), espacements resserrés) et
  largeur **par défaut** (500 px — la règle 680 px intermédiaire a été
  supprimée le 26/12/2026, voir le piège `:has()` ci-dessous ; inputs à
  **100 %** de la modale — surclasser le CSS shiny des 300 px, voir le
  piège dédié). **Champ « Prévisionnel » (décision utilisateur du
  26/12/2026)** : champ **TEXTE** (`champ_previsionnel`, PAS de
  `numericInput` — un `<input type="number">` REFUSE la virgule dans
  certains navigateurs : « 150,50 » y devient « 15050 », corruption
  silencieuse) — point OU virgule décimal acceptés, séparateurs de
  milliers (espaces) ignorés ; **normalisation client à la sortie du
  champ** (script délégué `focusout` dans le `<head>` — `toFixed(2)`,
  saisie invalide NON reformatée) ; **analyse tolérante serveur**
  (`lire_montant_saisi()` — regex stricte ; champ vide → NA, colonne
  optionnelle ; saisie non vide non analysable → notification d'erreur
  **BLOQUANTE**, la modale reste ouverte) ; `inputmode="decimal"`
  (claviers mobiles) ajouté **par post-traitement du tag** (shiny's
  `textInput` refuse les `...`) ; unité « € » en suffixe Bootstrap
  (`.input-group` + `.input-group-text`) ; pré-remplissage **sans
  arrondi** (`format(trim = TRUE, scientific = FALSE, nsmall = 2)`).
  **Renommage d'un identifiant → propagation aux affectations**
  (`renommer_rubrique` — les dépenses déjà affectées basculent sur le
  NOUVEL identifiant : un renommage ne crée PAS d'orphelines ; compte
  annoncé dans la notification). **Suppression d'une rubrique** avec
  **modale de confirmation** (`modale_confirmation_suppression_rubrique_ui`
  — annonce le nombre d'affectations concernées) : les affectations qui
  y pointaient deviennent **non ventilées** (`desaffecter_rubriques` —
  `id_ventilation` vidé à NA, **notes libres CONSERVÉES**, lignes
  conservées ; garde : si un DOUBLON de l'identifiant subsiste dans la
  configuration, pas de désaffectation) — décision utilisateur du
  26/12/2026, ≠ aux **orphelines importées** (E4.5 — jamais supprimées
  automatiquement). Alertes de configuration
  (`alertes_config_ventilation`) **scindées** : « identifiants manquants »
  + « doublons » (relatifs aux LIGNES) et « budget non ventilé » +
  « sur-ventilation » restent **toutes sur la page Rubriques**
  (`vent_config_alertes`) — l'alerte « budget non ventilé » y était revenue
  le 26/12/2026 (révision du jour, `vent_aff_budget_alerte` supprimée) avec
  son **aide contextuelle** (`aide_tip`) : « budget prévisionnel total,
  hors frais de gestion, moins la somme des prévisionnels des rubriques
  définies ici ».
  **Page Affectation** : filtres dans un output DÉDIÉ
  (`filtres_affectation_ui(dep, inter)` — exercice / nature / CFI /
  eOTP / Source / recherche, sentinelles non vides ; CFI/eOTP restreints
  par `ids` (`ids_cfi_eotp` sur `tbl_inter()`, même mécanisme que la
  page Dépenses) ; Source déduite du préfixe d'id (`source_depense`) ;
  le filtre RUBRIQUE est **supprimé** — l'affectation se fait en place,
  révision du 26/12/2026) ; **ÉDITION EN PLACE des cellules**
  (décision utilisateur du 26/12/2026 — remplace la sélection par cases
  + application par lot (E4.2) ET la modale individuelle « Affecter ») :
  les cellules « Ventilation » et « Notes » sont cliquables
  (`creer_cellule_edition_affectation` / `creer_cellule_edition_note` —
  spans `.cellule-edition` + attributs `data-*` SEULES ; note vide →
  tiret cadratin « — » mais cellule restant cliquable) ; le clic est
  géré par **DÉLÉGATION** (listener document sur `.cellule-edition` dans
  le `<head>`) — PAS d'`onclick` inline : reactR sérialise onclick en
  onClick React (piège documenté) et la délégation ne dépend pas de la
  sémantique de `this` ; le clic ouvre un contrôle ancré **À
  L'EMPLACEMENT de la cellule cliquée et immobile au défilement**
  (décision utilisateur du 26/12/2026) : `.edition-cellule` ajouté à
  `<body>`, en `position: fixed`, coordonnées de viewport calculées en
  JS (`afficher`) — le contrôle ne bouge pas quand on scrolle (ni le
  défilement horizontal de la table dans `.rt-table`, qui rognerait
  tout contrôle ancré dans la cellule près du bord droit, ni le
  défilement vertical de la page) ; ancrages : select des rubriques —
  coin HAUT GAUCHE du contrôle sur le coin haut gauche de la cellule
  (le contrôle recouvre la cellule) ; note — SOUS le TEXTE cliquable
  (pas sous la cellule entière, qui peut être très haute), bord DROIT
  aligné sur le bord droit de la cellule près du bord droit de la
  fenêtre ; largeur bridée à l'espace disponible (la liste déroulante
  native s'affiche pleine largeur) ; la cellule est marquée par
  `.cellule-edition-ouverte` ; UN seul contrôle ouvert à la fois ;
  **en-tête du contrôle** (décision utilisateur du 26/12/2026 —
  `.edition-entete`) : rappel de l'**identifiant de la dépense** (le
  contrôle étant FIXED, il ne suit pas la cellule au défilement —
  l'identifiant confirme la cible) + boutons **croix** (fermer sans
  enregistrer) et, pour la note, **coche** (enregistrer à la souris) ;
  le blur de la note N'VALIDE PAS quand le focus passe vers un bouton
  du contrôle (relatedTarget dans `.edition-cellule` — sinon le blur
  enregistrerait avant le clic) ; **cibles de clic agrandies** à
  ~28×24 px (l'icône seule faisait 17×15 px : viser la coche et
  toucher la croix — « enregistrement qui ne prend pas » constaté par
  l'utilisateur) ; **un seul envoi par ouverture** de la note (drapeau
  `envoye`) ; clic en
  dehors et Échap ferment (Échap sur la note = ANNULER, drapeau
  `annuler`) ; Entrée (sans Maj) ou perte de focus valide la note (le
  clic sur une autre cellule enchaîne : blur → validation → ouverture
  de la nouvelle) ; les valeurs partent par `Shiny.setInputValue`
  priorité « event » (`input$vent_cellule_affectation` /
  `input$vent_cellule_note` — listes `{id, valeur|note}`, état clée par
  id_depense via `affectations_maj`) ; les choix du select (rubriques)
  voyagent par message personnalisé `vent_rubriques_choix`
  (`choix_rubriques_vent` — liste de `{v, l}` « [id] rubrique »,
  stockés dans `window.__ventRubriques` côté client ; même mécanisme que
  `nav_visibilite` : un premier envoi éventuellement perdu est sans
  risque — la configuration ne devient non vide qu'après un import,
  client déjà connecté) ; garde serveur : rubrique inconnue (état
  périmé entre le rendu et le clic) → notification d'erreur BLOQUANTE,
  valeur `''` → NA (non ventilée) ; `rv_vent$saisie_locale <- TRUE`,
  PAS de notification à chaque édition (la table et l'encadré se
  mettent à jour) ; table SANS colonne de sélection, « Ventilation »
  PRÉCÈDE « Notes » (`table_affectation` — décision du 26/12/2026) ;
  **bannière des affectations
  orphelines** (E4.5 — cas A : dépense non retrouvée, cas B : rubrique
  inconnue ; JAMAIS supprimées automatiquement, rejouées quand le
  fichier manquant est chargé ; consultation + « Tout supprimer » avec
  confirmation) ; **encadré de sauvegarde** (`encadre_sauvegarde_ventilation_ui`
  — décision du 26/12/2026, remplace l'ancienne barre d'export : ids
  suffixés `cfg`/`aff`, UNE instance par page avec ses downloadHandlers
  dédiés `vent_dl_xlsx_*`/`vent_dl_ods_*`) : affiché **EN DÉBUT
  D'ONGLET** des deux pages (décision utilisateur du 26/12/2026 —
  l'info est importante), avant la bannière des orphelines ; statut
  info (« la ventilation
  vit en MÉMOIRE pour cette session uniquement — exportez le fichier »)
  ou **warning** si une saisie en mémoire existe, avec boutons
  **XLSX / ODS** (icône `download` — PAS de CSV, contrat deux feuilles ;
  `construire_export_ventilation` — seules les lignes avec affectation OU
  note, orphelines conservées ; `nom_export_ventilation` — nomenclature v1
  `ventilation_budgetaire_<slug>.<ext>`, sans date). **Page
  Consommation** : graphe ggplot STATIQUE (D5 — une facette par
  rubrique, hauteur dynamique **55 px/facette + 30 px de marge pour la
  légende** ; mêmes **thème ggplot moderne**
  (`theme_gg_tbb`) + **grille claire** `grey90` sur l'axe des valeurs
  que le graphe annuel — lisibilité, retours utilisateur du
  26/12/2026) ; bandeaux de facettes à gauche **HORIZONTAUX** (angle 0 —
  S19 ; le défaut `theme_minimal` 90° rognait les noms longs) avec
  **wrap** des rubriques à 22 caractères (`labeller = label_wrap_gen(22)`)
  + **DEUX tableaux, chacun dans sa tuile** (S21 — décision utilisateur
  du 26/12/2026 : l'ancienne table HTML de synthèse dans la tuile du
  graphe — `tableau_consommation_ventilation` — est remplacée, et la
  note d'information au-dessus du graphe est supprimée) :
  « **Consommation du budget** » (`tableau_conso_budget_rubrique` —
  MÊME format que la tuile homonyme de la Synthèse : Prévisionnel /
  Consommé / Part consommée / Disponible + ligne « Total » en gras,
  négatifs en rouge, part > 100 % + barre ; **colonnes numériques
  réduites** — `colonnes_largeur` (95–105 px, demande utilisateur du
  26/12/2026 : la colonne des INTITULÉS, groupe/rubrique, prend
  l'espace restant)) et « **Consommation
  annuelle** » (`tableau_conso_annuelle_rubrique` — MÊME format que le
  tableau homonyme de la Vue annuelle : une colonne par année +
  « Total » en gras, négatifs en rouge ; PAS de ligne « Total ») —
  **seul le regroupement des lignes change** : rubriques groupées par
  GROUPE (squelette partagé `lignes_groupees_ventilation` — ligne
  d'en-tête par groupe avec les sommes du groupe, puis rubriques,
  « NON GROUPÉES », « Non ventilées ») ; intitulés de groupe en **tan
  ASSOMBRIDI** `#8f6f56` (`creer_style_ligne_groupe` — le tan clair
  `#c9b3a1` des intertitres sidebar est conçu pour le pétrole et tombe
  à ~2:1 sur blanc) ; montants NUMÉRIQUES + `reactable_std` (pas de
  pagination ni de recherche — le regroupement doit rester intact ;
  colonne technique `type_ligne` masquée). L'**affichage/jointures**
  utilisent la
  configuration NORMALISÉE (`config_ventilation_etat()` — déduplication
  : des identifiants en doublon dans le fichier ne dupliqueraient pas
  les dépenses) ; les **alertes** et le « non ventilé » utilisent la
  configuration BRUTE (comme la v1 : `previsionnel_non_ventile` inclut
  la somme des prévisionnels bruts). L'encadré de sauvegarde est présent
  sur **deux pages** (Rubriques : `vent_sauvegarde_cfg` ; Affectation :
  `vent_sauvegarde_aff`) ; le statut de la puce sidebar ventile le comptage
  fichier + la saisie en mémoire + les orphelines ; l'export PDF reste
  désactivé (E5). Tests : `test-v2-ventilation.R` (fonctions pures,
  helpers UI, intégration `testServer` — import, rubriques, édition en
  place des cellules (rendus `data-*`, observers `vent_cellule_*`,
  garde rubrique inconnue, filtres Source/CFI), orphelines, encadré +
  exports `vent_dl_*_aff`, croix des modales, confirmation
  d'écrasement, prévisionnel virgule/point, statut sidebar).
  **Aide globale (onboarding O3, restructurée au chantier H du
  26/12/2026)** : l'onglet « Aide » de la navbar est la **référence
  pédagogique complète** (public : chercheurs porteurs de projet non
  comptables — termes expliqués en place). Elle est organisée en
  **sections ancrées** avec sommaire (ordre révisé le 26/12/2026 —
  demande utilisateur) : `#aide-demarrage` (Premiers pas :
  les 4 fichiers, puces/statuts, mode partiel — absorbe les explications
  détaillées de la sidebar), `#aide-exercices` (Quel(s) exercice(s)
  prendre en compte — guidage de périmètre repris de la v1 : toute la
  convention vs un seul exercice pour une dotation non fongible),
  `#aide-personnel` (**Dépenses de personnel (ressources humaines)** —
  conseil utilisateur du 26/12/2026 : suivi MANUEL dans la feuille
  `personnel` des métadonnées — prévu (`reserve`) vs payé (`paye`) ;
  MAP n'inclut pas la PPE et n'identifie pas les salariés, SIFAC
  n'identifie pas le personnel → ne pas utiliser les exports pour le
  personnel), `#aide-composantes` (**Les composantes de la dépense** —
  tuile dédiée créée le 26/12/2026 : passage des notions sources
  COMPATIBLES (solde réservations, AE consommés = autorisations
  d'engagement, CP consommés = crédits de paiements, blocage de
  fonds — elles coexistent sur une même ligne) au découpage
  MUTUELLEMENT EXCLUSIF des crédits consommés (Réservé / Engagé
  (non payé) / Payé / Bloqué — chaque euro compté une fois), puis
  Total consommé = somme des 4 et Disponible = budget prévisionnel
  total − consommé ; **règles générales de la comptabilité publique**
  — engagement (AE), paiement (CP), annuité, spécialité — ;
  **Deux schémas SVG inline** `schema_composantes_svg()` et
  `schema_consomme_dispo_svg()`, validés par l'utilisateur le
  26/12/2026 (stylage des box des anciennes versions) — **SANS
  flèches** (décision utilisateur du 26/12/2026 : il n'y a pas de flux
  mais des équivalences), symboles `+` et `=` à la place :
  grille (en fin de la sous-section « Des notions sources aux
  composantes » — l'encadré info i-cercle qui s'y trouvait a été
  **RETIRÉ**) : ligne 1 Solde réservations (1/4, haute sur 2 lignes) +
  AE consommés (3/4) ; ligne 2 suite + case vide (le « reste » des AE)
  + CP consommés + Blocage de fonds ; ligne 3 les 4 composantes
  mutuellement exclusives (fonds pleins aux couleurs métier) reliées
  par des `+` ; ligne 4 Total consommé (pleine largeur), précédé d'un
  `=` ; identité AE = CP + Blocage + Engagé (non payé) en note de
  pied. Schéma « Du consommé au disponible » (en fin de la
  sous-section homonyme) : ligne 1 Total consommé + Disponible (teal
  de la marque), ligne 2 Budget total prévisionnel (pétrole, pleine
  largeur), `=` au centre. Tous deux construits en `paste` de lignes à
  guillemets SIMPLES R (un marqueur brut `r"(...)"` se ferme à la
  première séquence `)"` — cf. pièges connus) ; CSS `.aide-schema`),
  `#aide-fichiers` (formats attendus — modèle
  de métadonnées **embarqué** `www/modele/` en liens relatifs, cartes
  MAP/SIFAC/ventilation **générées depuis les constantes de colonnes** —
  `cols_map_requises`, `cols_map_optionnelles_toutes`,
  `cols_sifac_requises`, `cols_feuille_*` — source unique de vérité ;
  carte SIFAC avec **encart « Limites actuelles de l'import SIFAC »** :
  réservations et blocages non identifiés, personnel non identifié, tout
  assumé « Fonctionnement » — décisions S2–S7, à revoir avec SIFAC+
  2027 ; carte métadonnées avec **tip « autres_depenses »** : réserver
  des dépenses non encore engagées (retirées du disponible) à retirer
  dès engagement effectif — le système ne réconcilie PAS les lignes
  entre les sources) ; la carte ventilation détaille le **flux dans
  l'application** (demande utilisateur du 26/12/2026) : le fichier se
  définit DANS l'app (menu « Ventilation » — rubriques + affectation),
  s'exporte (XLSX/ODS) puis se réimporte lors d'une session future —
  clarification reprise dans la carte « Premiers pas », l'infobulle
  sidebar et le guide), `#aide-pages` (**guide page par page** —
  absorbe le détail pédagogique jadis dans le tiroir ; les 6 pages
  dans **UNE tuile**, séparateurs `<hr>` entre chaque page — demande
  utilisateur du 26/12/2026), `#aide-glossaire` (glossaire COMPLET —
  tuile à **DEUX COLONNES** (demande utilisateur du 26/12/2026) : les
  3 groupes coulent en colonnes de texte, chacun ATOMIQUE
  (`break-inside: avoid`) ; composantes — définitions fidèles à la
  page « Explications » de la v1 ; sources/fichiers ; sigles —
  **AE/CP explicités** en tête d'entrée (« AE = autorisations
  d'engagement, CP = crédits de paiements », demande utilisateur du
  26/12/2026), CFI, eOTP, PPE), `#aide-options`. Les cartes de
  fichiers partagent l'icône `table` (cohérence visuelle). Le
  **pied de page a été supprimé** (mention logiciel/GitHub reportée
  dans cet onglet).
  **Le tiroir « ? » (onboarding O4, chantier H) affiche une aide
  contextuelle CONCISE par page** — gabarit commun : intro 1–2 phrases +
  3–4 puces + renvois « Pour en savoir plus » vers les ancres de
  l'onglet Aide ; l'onglet actif est suivi par un petit script JS
  (`shown.bs.tab` + détection initiale → `input$onglet_actif`, défaut
  serveur « Synthèse » ; les ids de panneaux bslib étant aléatoires, la
  clé est le titre de l'onglet). En pied du tiroir : **glossaire MINIMAL**
  (Total / Réservé / Engagé / Payé / Bloqué) + lien vers le glossaire
  complet — l'ancien glossaire global (répété sur toutes les pages) a
  été déplacé dans l'onglet Aide. **Mécanisme d'ancres** : helper JS
  `tbb_aller_aide(ancre)` dans le `<head>` (bascule sur l'onglet Aide
  par TITRE + `scrollIntoView` vers l'ancre ; gère le cas « déjà sur
  l'onglet Aide ») — consommé par les liens du tiroir, le sommaire de
  la page Aide et le lien « Premiers pas » (ciblant `#aide-demarrage`) ;
  CSS `scroll-margin-top` sur `[id^='aide-']` (défilement dans
  `.tab-content`, `fillable = TRUE`). **Sidebar (chantier H)** :
  infobulles `aide_tip()` COURTES conservées (aide au point d'usage,
  renvoi « Détails : onglet Aide ») — le détail vit dans
  `#aide-demarrage` / `#aide-fichiers` et n'est plus répété dans le
  tiroir des autres onglets. NB : le CSS vit dans une chaîne R délimitée
  par des guillemets doubles — guillemets SIMPLES dans les sélecteurs
  d'attribut CSS (`[id^='aide-']`). Tests : `test-v2-donnees.R`
  (aide par onglet + ancres page Aide + glossaire minimal du tiroir +
  helper JS).
- `www/fonts/` — polices **Open Sans** + **Crimson Text** auto-hébergées (pas de
  CDN/Google à l'exécution) ; générées par `scripts/get_fonts.R` (build —
  **phase 2** : TTF Open Sans **300 Light** / 400 / 700 / italique pour le
  rapport PDF, cf. E5).
- `www/modele/` — copie embarquée du modèle de métadonnées
  (`metadonnees_modele.xlsx` + `.ods`, **duplication** de la racine — à
  recopier à chaque modification ; voir la note racine ci-dessus).
- **Rapport PDF (chantier E5, Quarto + Typst)** — le rapport global du
  projet est désormais généré en **Quarto/Typst** (décision D11) et non
  plus en LaTeX. Quatre fichiers :
  - `v2/rapport.R` — générateur : `construire_donnees_rapport()` (liste
    de données sérialisée — tibbles + métadonnées, via
    `serialiser_objet_r()` / `dput(control = "all")` ; la Synthèse est un
    tibble **groupe/label/valeur** pour les tuiles),
    `generer_qmd_rapport()` (écrit le `.qmd` : YAML complet —
    `mainfont: "Open Sans"`, `font-paths: polices` (option format typst),
    `papersize: a4`, **`toc: false`** (table des matières RETIRÉE —
    demande utilisateur du 26/12/2026), `section-numbering: "1.1"`,
    marges `x: 0.75in, y: 0.9in` en MÉTADONNÉE YAML (réduites —
    retours utilisateur du 26/12/2026 ; seule façon de les appliquer
    dès la page 1 sans saut de page), **`template:
    rapport-template.typ`**, `title:` émis SEULEMENT s'il y a un nom de
    projet (sans repli),
    sections conditionnelles + bascule **PAYSAGE** (bloc brut fenced
    ```` {=typst} ```` `#set page(width: 297mm, height: 210mm, …)` avant
    « Détail des dépenses », retour portrait après — marges synchronisées
    sur le portrait),
    `compiler_rapport()` (`system2` — **`quarto render --to typst`** ;
    `--to pdf` force LaTeX, à ne PAS utiliser), `nom_fichier_rapport()`.
    Les données sont **sérialisées en code R** dans le .qmd (pas de
    lecture de fichier de données — règle absolue respectée : tout vit
    dans `tempdir()` de la session). Les TITRES de niveau 2 des TOUTES
    PREMIÈRES sous-sections (« Synthèse budgétaire », « Graphe de
    synthèse » ×2) sont supprimés : leur contenu introduit la section de
    niveau 1 (retours utilisateur du 26/12/2026).
  - `v2/rapport_tableaux.R` — constructeurs **gt** purs (décision E5 :
    `gt` validé car Quarto rejette les widgets reactable) : helpers
    `rapport_formater_montants` / `rapport_formater_textes` (NA → « — » +
    **points de rupture invisibles U+200B** — cf. « Pièges connus ») /
    `rapport_cols_width` (formules `col ~ pct(x)`) / `rapport_largeurs_defaut`
    (100 % : libellé + reste à parts égales — sans cols_width, Typst rend
    `columns: n` = largeurs AUTO sur le contenu, tableaux non pleine
    largeur), palette et styles synchronisés avec l'app — **en-têtes de
    colonnes fond BEIGE de l'app** (`rapport_fond_entete = "#f9f7f3"`,
    texte noir gras — retours utilisateur du 26/12/2026 : le pétrole
    « c'est fort ») —, 6 constructeurs gt (`rapport_gt_2col` — encore
    utilisé par « Informations générales » ; `rapport_gt_conso_budget`,
    `rapport_gt_annees` (police px(10) si >= 5 années — les tableaux
    « une colonne par année » se densifient en portrait A4, retours
    utilisateur du 26/12/2026), `rapport_gt_conso_exercice` (police px(11),
    largeurs mesurées), `rapport_gt_depenses` (11 colonnes, section
    paysage, police px(10) et **Description élargie à 23 %** — retours
    utilisateur du 26/12/2026) + **tuiles** `rapport_typst_tuiles()`
    (grilles Typst des value boxes de la Synthèse — `rapport_fond_tuile`
    mappe libellé → fond : marque / teinte claire du feu tricolore /
    couleurs pleines des composantes, `rapport_echapper_typst` neutralise
    `#` `@` `[` `]` `\`) — le bloc est émis par un chunk R
    **`knitr::asis_output`** (cf. « Pièges connus ») et un `#v(0.9em)`
    d'air est émis EN TÊTE (le bloc suit le titre de niveau 1 de la
    section — retour utilisateur du 26/12/2026). `rapport_gt_2col`
    (« Informations générales », tableau 1.2) : **ligne d'en-tête des
    colonnes supprimée** (`tab_options(column_labels.hidden = TRUE)` —
    plus de `<thead>` dans le HTML gt) + **première colonne en gras**
    (retours utilisateur du 26/12/2026).
  - `v2/rapport/rapport-template.typ` — **template PANDOC COMPLET** du
    rapport (copie du template par défaut de Quarto pour le format typst,
    `share/formats/typst/pandoc/typst.template`, dans laquelle le `conf`
    par défaut est remplacé par le nôtre) : option de format
    `template:` — un fichier PARTIEL (juste `conf`) donne un document
    vide (pas de `$body$` substitué — vérifié ; cf. « Pièges connus »).
    Adaptations (retours utilisateur du 26/12/2026) : texte aligné à
    GAUCHE (défaut : justifié) ; bloc titre avec **surtitre
    « Tableau de Bord Budgétaire » (logo TBB + graisse LIGHT** — TTF 300 ;
    logo CANONIQUE `logo.svg` carré pétrole, visible sur fond blanc — la
    variante crème `logo-navbar.svg` est réservée à la navbar pétrole ;
    agrandi à 1,6 em et centré verticalement sur le texte
    (`grid` avec `align: horizon` — reprise de la marque du bandeau ;
    `grid` n'a pas de `valign` mais bien `align` — un premier essai via
    `box(baseline:)` était mal centré, corrigé le jour même),
    titre gras, sous-titre REGULAR plus petit ; **en-tête de page**
    « Tableau de Bord Budgétaire · <projet> », **centré et masqué sur la
    première page** ; **pied de page « x / XX »**
    (10 px) ; **bordures haute/basse des tableaux** (tan `#a98d76`).
    Le logo est copié dans le dossier de compilation par le
    downloadHandler (`image("logo.svg")` se résout relatif au .qmd).
  - `v2/rapport/polices/` — TTF Open Sans (**300** / 400 / 700 / italique),
    téléchargés par `scripts/get_fonts.R` (phase 2) — embarqués dans le
    dossier de compilation (`font-paths`).
  Intégration dans `app.R` : `source("v2/rapport.R")` robuste
  (chemin relatif cwd + option `tbb_v2_fichier`, `local = TRUE`) ;
  lien **« Rapport » dans la NAVBAR** (item de droite — icône `file-pdf`
  + « Rapport » ; décision utilisateur du 26/12/2026 : plus accessible
  que la sidebar repliable — ex-bouton sidebar « Exporter en PDF ») via
  `nav_item(uiOutput("export_pdf_zone"))` + renderUI à la classe
  `tbb-lien-nav` (PAS `nav-link` — plugin Tab Bootstrap) avec garde
  metas()/depenses() (lien absent sans données : `<li>` vide, invisible) ;
  le lien v1 de droite porte le libellé « **TBB v1** » (ex-« Version
  stable » — décision utilisateur du 26/12/2026 ; même classe
  `tbb-lien-nav`, infobulle « Ouvrir TBB v1 (flexdashboard) ») ;
  `output$rapport_pdf` = downloadHandler
  complet (copie des ressources + polices + **template + favicon** dans
  `tempdir()/rapport_pdf`, `ggsave` des 2 graphes en PNG 300 dpi avec
  hauteur dynamique `min(8.5, 0.573·n + 0.31)` in × 6,5 in, construction
  du .qmd, compilation, copie du PDF). Sections du rapport : Synthèse
  (**tuiles** Budget + Composantes en raw Typst, consommation du budget,
  informations générales), Vue annuelle (graphe, prévisionnel annuel,
  conso annuelle, conso par exercice/CFI/eOTP), Ventilation budgétaire
  (graphe + 2 tableaux — **section omise si la ventilation n'est pas
  définie** : aucune rubrique NI aucune affectation, helper PUR
  `ventilation_definie()` — bug du 26/12/2026 : la section « Non
  ventilées » seule s'affichait sans que la ventilation ait été touchée),
  Détail des dépenses (paysage, toutes les lignes
  — Nature/Identifiant/Notes rendus visibles, décision E5). Titre = nom
  du projet (absent sans métadonnées — le surtitre tient lieu de titre),
  sous-titre « Rapport généré le <date> ».
- **Bouton « Imprimer » de la modale de détail (E5.4)** —
  décision utilisateur du 26/12/2026 : **impression navigateur** (PAS de
  compilation serveur ; libellé/icône alignés sur les autres boutons
  d'impression de l'app — ex-« Télécharger en PDF », renommé le jour
  même). Helper PUR `pied_modale_depense()` (bouton
  `onclick = "imprimer_modale()"` + « Fermer ») ; JS `imprimer_modale()`
  dans `tags$head` — même mécanisme que `imprimer_tableau` (fenêtre
  dédiée : clone du wrapper `.modale-detail` + `<link>` ET `<style>` de
  l'app, croix de fermeture retirée du clone, `.modale-defile` dépliée en
  `overflow: visible`), puis `window.print()` — **AUCUN format forcé**
  (décision utilisateur du 26/12/2026 : le `@page { size: A4 landscape }`
  initial est retiré — l'utilisateur choisit orientation/marges dans la
  fenêtre d'impression). **Aucun passage serveur** (RGPD : la donnée ne
  quitte pas le navigateur).

### `archives/` — versions archivées

- `index_v01.Rmd` … `index_v05.Rmd`, chacun avec son `rapport_vNN.Rmd` et son
  `styles_vNN.css` (les **cinq** archives sont autoportantes). Servies à
  `…/tbb/archives/index_vNN.Rmd`. **Ne pas modifier** (le reroutage se fait à la
  création de l'archive, voir workflow).
- **Reroutage v01–v03 complété (25/12/2026)** : ces archives pointaient en dur
  sur `"rapport.Rmd"` (dans `v1/` depuis la réorganisation) ; elles sont
  reroutées vers leur propre `rapport_vNN.Rmd` — `rapport_v01`/`v02` extraits de
  l'historique git (identiques à `rapport_v03.Rmd`, le gabarit n'ayant pas changé
  entre v01 et v03), `rapport_v03` existant déjà. Leur export PDF refunctionne.

## Formats Excel attendus

> **⚠️ Contrats figés** : cette structure **ne doit pas changer** — y compris
> dans la v2 (chantier D). Les fonctions `lecture_*` sont portées à
> l'identique ; feuilles, colonnes et offsets `skip` sont un contrat avec
> l'amont (IRD / CEPED). Toute évolution de format supposerait de revoir
> d'abord ce contrat (décision consignée dans PLAN.md, D.5).

Les fonctions `lecture_*` valident feuilles/colonnes et retournent `NULL` en cas
d'échec ; la sidebar affiche alors un message d'erreur. Les offsets `skip =` sont
fragiles : modifier l'en-tête d'un gabarit oblige à mettre à jour le code.

### Fichier métadonnées (`input$metadonnees_fichier`, obligatoire)

- Feuille `metadonnees`, `skip = 2` : colonnes `id`, `description`, `valeur`
  (pivotée en large ; `budget` et `frais_gestion` passées en numérique,
  `debut`/`fin` en dates Excel via `recoder_dates_excel()`).
- Feuille `repartition`, `skip = 2` : `annee`, `type`, `montant`.
- Feuille `personnel`, `skip = 6` : `id`, `annee`, `description`, `reserve`, `paye`
  (`notes` optionnel).
- Feuille `autres_depenses`, `skip = 7` : `id`, `nature`, `annee`, `description`,
  `reserve`, `engage`, `paye`, `bloque` (`notes` optionnel).

### Dépenses MAP IRD (`input$map_fichier`, optionnel, multiple)

Colonnes requises dans `cols_map_requises` (~ligne 315), optionnelles dans
`cols_map_optionnelles_toutes`. Lecture avec/sans nettoyage via
`lecture_map(fichier, nettoyage)` (wrapper public) ; en interne, lecture
brute `lire_map()` séparée du nettoyage `nettoyer_map()` (chantier C4) — les
reactives `lectures_map()` parsent chaque fichier **une fois** et alimentent
à la fois `depenses_map_brutes` (nettoyé) et `depenses_map_non_nettoyees`
(brut, diagnostics sidebar) ; un fichier vide ou invalide invalide tout
l'import.

### Dépenses SIFAC (`input$sifac_fichier`, optionnel, multiple)

Colonnes requises dans `cols_sifac_requises` (~ligne 700). Même découpage que
MAP (chantier C4) : `lecture_sifac()` (wrapper) = `lire_sifac()` +
`verifier_sifac()` ; reactives partagées `lectures_sifac()` (lecture unique
par fichier, mémoire de session).

### Ventilation budgétaire (`input$ventilation_fichier`, optionnel)

- Feuille `configuration` : `id_ventilation`, `rubrique`, `groupe`, `previsionnel`,
  `notes`.
- Feuille `ventilation` : `id_ventilation`, `id_depense`, `notes`.
- En **v2**, la structure est vérifiée au chargement (`valider_ventilation` :
  les deux feuilles + colonnes requises, en-tête en ligne 1) ; un fichier
  invalide est signalé (puce ✖ + raison lisible).
- **v1** : l'export (`export_ventilation`, via `writexl`) regénère ce
  fichier ; la saisie de la configuration se fait dans le dashboard avec
  **DataEditR**.
- **v2** (E4) : la configuration s'édite dans l'app par **modales**
  (reactable + formulaire — décision E4.1, PAS de DataEditR/rhandsontable)
  ; l'export (encadré de sauvegarde des pages « Rubriques (configuration) »
  et « Affectation des dépenses », Excel/ODS au choix —
  `construire_export_ventilation` + `ecrire_ventilation`) regénère ce
  fichier (contrat figé ci-dessus).

## Architecture des données (reactives)

```
lignes brutes — personnel / autres_depenses (métadonnées) /
depenses_map_brutes (MAP) / SIFAC (E3)
        \        |             /            /
         → tableau_intermediaire()   granularité (id, année, nature, cfi, eotp),
                                     AVANT simplification : somme reserve/engage/
                                     paye/bloque + auxiliaires ae/cp/bf/sr ;
                                     description/notes rattachées au niveau dépense
                                     (MAP : construites depuis la 1ʳᵉ ligne de
                                     chaque dépense) ; cfi/eotp sans valeur (MAP « - »,
                                     SIFAC vide, métadonnées) -> « — » ; nature RH
                                     = « Personnel » (PLAN.md S7)
                |
                +→ depenses_depuis_intermediaire()   par id : min(année),
                |  mode(nature) (1ʳᵉ alphabétique si égalité), 1ʳᵉ description/note,
                |  montant = reserve+engage+paye+bloque, options
                |  exclure_dep_nulles/simplification_ae
                |        |
                |        → depenses()   (= tableau des dépenses ; ÉQUIVALENT à
                |          l'ancien assembler_depenses() — écart numérique nul,
                |          vérifié dotations + PRINCESSE ; ids préfixés
                |          rh_/dep_/map_/sifac_)
                |        → total_reserve / total_engage / total_paye / total_bloque
                |          / total_consomme / total_disponible / proportion_consomme
                |        → consommation_annuelle, plot/tableau conso annuelle
                |        → ventilation_mapping() → depenses_ventilees → consommation_ventilation
                |          (B.4 : la chaîne graphique dépend du mapping seul ; ventilation()
                |          avec notes reste pour l'export et le tableau « Détail des Dépenses »)
                |
                +→ tableau_agrege()   par compte : (année, nature, cfi, eotp),
                     sommes numériques, montant recalculé, perd id/description/note
                     (PLAN.md S8) — socle de la vue « par CFI/eOTP/exercice/nature »
```

Auxiliaires MAP `ae`/`cp`/`bf`/`sr` (sommes BRUTES des AE consommés / CP
consommés / blocages de fond / soldes réservations ; après simplification
`cp ≠ paye` et `bf ≠ bloque` ; `sr` redondante avec `reserve` — jamais modifiée
à ce jour — conservée par sécurité et symétrie) : conservées en mémoire
(`depenses()`) mais **jamais affichées ni exportées dans les tableaux/exports**
(exclues de `tbl_depenses`, cf. `cols_tbl_depenses`) ; NA pour les sources
non-MAP — décision du 26/12/2026. **Seule exception UI : la modale de détail
de la v2 (S10)** — section « Auxiliaires MAP (valeurs brutes) », leur
première exposition ; les exports fichiers restent inchangés.

Pages du dashboard : Accueil (`#accueil`), Consommation par année (`#conso-annuelle`),
Prévisionnel RH (`#rh`), Détail des Dépenses (`#depenses`), Ventilation budgétaire
(configuration + ventilation des dépenses + consommation par rubrique), Détails MAP,
Détails SIFAC, Aide.

## Conventions de code

- Pipeline magrittr `|>` ; helper `%||%` défini en tête de `index.Rmd`.
- **Typographie française (v2)** : espaces **insécables** (U+00A0) à
  l'intérieur des guillemets `«\u00a0…\u00a0»` et **avant** `:` `;` `!` `?`.
  Conversion appliquée aux **lignes de code** (chaînes rendues +
  commentaires de fin de ligne) de `v2/app.R`, `v2/rapport*.R` et des
  tests v2 (26/12/2026) ; les lignes de **commentaire pur** sont laissées
  intactes (diff lisible) et la **v1 est gelée — non convertie**.
  Conséquence sur les **tests d'équivalence v1/v2** : la v2 produit des
  U+00A0 là où la v1 (gelée) a des espaces ordinaires — le test
  « équivalence avec la v1 » (test-v2-donnees.R, MAP 196R02) normalise
  donc les U+00A0 en espaces ordinaires avant `all.equal` (il vérifie la
  LOGIQUE, pas la typographie).
  Garde : ` !important` (CSS) jamais converti. Le nom de colonne
  `Engagé (non\u00a0payé)` (U+00A0 déjà présent) ne se normalise PAS
  (cf. pièges connus). Le template Typst (`rapport-template.typ`) n'est
  pas converti (syntaxe `!=` sensible).
- Formats français via helpers `label_euro`, `label_euro_bis`, `label_euro_gras`
  (`scales::label_dollar`, `decimal.mark = ","`) ; `options(scipen = 999)`.
- Textes UI construits avec `paste0()` + `HTML()` (entités `&nbsp;` fréquentes).
- Tableaux interactifs : **reactable** (depuis le chantier C5/D4, remplace DT —
  pagination native, exports serveur) ; charts : **ggplot statique** (décision
  D5 / chantier C6 — `plotly` retiré, plus de `ggplotly()`). Exports tableurs
  serveur : CSV (`write.csv2`, format français), Excel (`writexl`), ODS
  (`readODS`, LibreOffice) ; impression navigateur pour le PDF.
- **Packages additionnels** : leur utilisation est possible, mais **doit être
  confirmée avec l'utilisateur avant** (règle posée le 25/12/2026). Déjà
  confirmés via la décision D4 et **implémentés au chantier C5** : `reactable`
  (tableaux) et `readODS` (export ODS) — `DT` a été retiré. `bslib` est confirmé
  pour la **v2** (choix du framework, chantier D ; `shinyWidgets`/`materialSwitch`
  restent côté v1, la v2 utilisant `input_switch()` natif bslib). Toute
  évolution de la liste de dépendances met à jour `README.md`, cette section
  et `install_packages.R` **dans le même commit**.
- Les `input$...` de `materialSwitch` renvoient un **logique** (`TRUE`/`FALSE`, via
  `el.checked` côté JS) ; le code les lit avec `isTRUE()` (uniformisé chantier B.2
  / A24 — auparavant comparés à `"TRUE"` (chaîne), ce qui ne fonctionnait que par
  coercition de R).

## Lancement et déploiement

- Lancer la **v1** (flexdashboard) : ouvrir `v1/index.Rmd` dans RStudio
  (`tbb.Rproj`) → "Run Document", ou `rmarkdown::run("v1/index.Rmd")`. La **v2**
  (bslib) se lance via `shiny::runApp("v2", port = 7801)` (ou
  `Rscript v2/dev_run.R`) — application `v2/app.R` (promotion v06 du
  26/12/2026, ex-`app_dev.R`) ; port 7801 en local, à côté de la prod 7790
  et du dev flexdashboard 7800. Tester avec les fichiers de
  `exemples_donnees/`.
- R 4.6.2, locale `fr_FR`. Packages (liste complète et script d'installation :
  `install_packages.R`, voir `README.md`) : flexdashboard, **bslib** (v2,
  chantier D), tidyverse (dplyr, tibble, tidyr, stringr, stringi, purrr,
  ggplot2, forcats), reactable, **gt** (tableaux du rapport PDF v2, E5),
  readODS, shiny, shinyWidgets, kableExtra,
  DataEditR, readxl, writexl, lubridate, scales, knitr, rmarkdown.
  `shinyjs` a été retiré (chantier B.1 — v04) ; `DT` a été remplacé par
  `reactable` (chantier C5) ; `plotly` a été retiré (chantier C6 — graphiques
  en ggplot statique, décision D5). Rapport PDF v1 : LaTeX (pdfLaTeX,
  landscape) côté système. Rapport PDF v2 (E5) : **quarto + typst** côté
  système (`quarto render --to typst` — `--to pdf` force LaTeX) ; À VÉRIFIER
  sur le serveur de production (analytics.huma-num.fr) et le miroir Connect
  Cloud (décision D11).
- Déploiement : synchronisation **git** du dépôt vers le répertoire Shiny Server
  (`…/Joseph.Larmarange/tbb/`). La racine (page d'accueil `index.html`) et les
  sous-répertoires `v1/`, `v2/`, `archives/` sont servis à leurs URL
  (analytics.huma-num.fr). Le miroir Posit Connect Cloud utilise rsconnect
  (`manifest.json` — à régénérer pour `v2/app.R` à la promotion v06). Voir
  README.md pour les URL de production.
  **Paquets côté serveur** : TOUS les paquets de `install_packages.R` doivent
  y être installés pour les deux versions (constat du 26/12/2026 : `readODS`
  manquait — la v1 ne démarrait pas ; installé par l'utilisateur). Le
  **cwd des apps sur Shiny Server = le répertoire de l'app** (vérifié par les
  logs : knitr traite `index.Rmd` en chemin relatif) — d'où la résolution de
  chemin `rapport.R` / `v2/rapport.R` du bloc E5 de `v2/app.R`. Le rapport
  PDF v2 exige en plus **quarto + typst** sur le serveur (D11 — RÉSOLU
  le 26/12/2026 sur le serveur Shiny : le quarto EMBARQUÉ par RStudio
  Server `/usr/lib/rstudio-server/bin/quarto/bin/quarto` est désormais
  dans les candidats) ; attention au **PATH restreint** de Shiny Server
  (`su --login` — cf. « Pièges connus » : `chemin_quarto()` cherche
  option `tbb_quarto`, variables `TBB_QUARTO`/`QUARTO_PATH`, PATH,
  emplacements courants et gisments versionnés
  `/opt/quarto/<version>/bin/quarto`) ; diagnostic à distance via la
  sonde de démarrage (log) et les traces « [TBB] Export PDF » du
  downloadHandler.

## Pièges connus

- ~~Le bloc `export_ventilation` dupliqué~~ — **corrigé** (`v1/index_dev.Rmd`,
  chantier B.1/A18) : le doublon a été supprimé, la définition retenue suit le
  bouton « Exporter ventilation ».
- ~~L'identifiant d'input `simplication_ae` (faute de frappe)~~ — **corrigé**
  (`v1/index_dev.Rmd`, chantier B.2/A23) : renommé `simplification_ae` (renommage
  sûr, pas de bookmarking/Shiny Sessions).
- Les lectures de `materialSwitch` utilisent désormais `isTRUE()` (chantier
  B.2/A24) — ne pas réintroduire de comparaisons `== "TRUE"`.
- **Deux outputs dans une même section flexdashboard = côte à côte** : les
  outputs d'une même section `##` sont disposés dans un conteneur flex
  **row** (`dashboard-row-flex`, `flex-direction: row`) — boutons + tableau
  dans deux `renderUI` distincts → boutons comprimés (~80 px) et tableau qui
  déborde (constaté en C5, écran large). Pour **empiler** verticalement,
  regrouper dans **une seule sortie** (`renderUI` + `tagList`).
- **flexdashboard étire les `downloadButton` à 100 %** : ces liens portent
  la classe `shiny-bound-output` et la règle
  `.chart-stage .shiny-bound-output { width/height: 100% !important }`
  (conçue pour les graphiques) les met en pleine largeur quand la sortie
  est dans un `.chart-stage` (pages Détails MAP/SIFAC — constaté en tests
  post-C). Corrigé dans `v1/styles.css` : `.chart-stage a.shiny-download-link
  { width/height: auto !important }`. Même leçon : une sortie placée
  **directement** dans une row (`data-orientation=rows`, sans
  level3/chart-wrapper — ex. « Détail des Dépenses ») est un élément flex
  sans `flex-grow` → le tableau ne remplit pas 100 % de la page ; corrigé
  par `.dashboard-row > .shiny-html-output { flex: 1 1 0; min-width: 0 }`.
- **selectize.js et `<option value="">`** : les options à valeur vide sont
  mal gérées (libellé perdu, option masquée de la liste déroulante). Pour les
  selects de la ventilation (C1), utiliser des **sentinelles non vides**
  (« `__toutes__` », « `__vide__` », « `__non_ventilees__` ») et les traiter
  explicitement côté serveur.
- **Options en DOUBLON avec `selected` dans un select simple** (bug v2 du
  26/12/2026, modale d'affectation — régression testée) : quand deux
  options partagent la même valeur ET l'attribut `selected`, le navigateur
  **ne conserve la selectedness (propriété `.selected`) que sur la
  DERNIÈRE** — la première (même avec l'attribut dans le HTML) la perd.
  selectize lit `.selected` à l'initialisation : la bonne option rapporte
  FALSE, la doublonne est écartée en doublon → **select initialisé SANS
  valeur** (DOM réduit à `<option value="">` vide ; le dropdown fonctionne
  quand même depuis l'état interne — d'où le symptôme trompeur). Déclencheur
  ici : un garde-fou qui testait les **libellés** (`names(choix)`) au lieu
  des **valeurs** (`unname(choix)`) ajoutait une option « [id] (rubrique
  inconnue) » en doublon pour une affectation VALIDE. Parer : (1) tester les
  valeurs, jamais les libellés, pour « la valeur existe-t-elle dans les
  choix ? » ; (2) `selectize = FALSE` sur les selects à peu d'options (les
  autres selects de la v2 sont natifs — cohérence). Symptôme à retenir :
  un select selectizé qui s'affiche vide alors que le HTML serveur contient
  les options. Même famille (bug du 26/12/2026, corrigé le jour même) : le
  garde-fou « ajouter l'option `__tous__` si absente » des filtres
  (`filtres_depenses_ui` et `filtres_affectation_ui`) testait
  `"__tous__" %in% names(choix)` — or `names()` ce sont les LIBELLÉS
  (« Toutes », « Rub 1 »…), pas les valeurs : le garde ne détectait pas
  l'option existante pour statut / rubrique et en ajoutait un DOUBLON
  (9 options `__tous__` au lieu de 7 sur la page Dépenses). Parer :
  tester la VALEUR (`!("__tous__" %in% choix)`) ; assertion de comptage
  dans les tests des deux fonctions.
- **Le CSS de l'app l'emporte sur Bootstrap pour `.modal-dialog`** (v2,
  26/12/2026) : `tags$style(HTML(css_tbb))` est injecté dans `tags$head`
  APRÈS le CSS de bslib — à spécificité égale (`.modal-dialog`), l'ordre
  source donne gain de cause à l'app. Une règle globale
  `.modal-dialog { max-width: 90vw }` (modale de détail, tables larges)
  s'appliquait DONC à TOUTES les modales (formulaire rubrique inclus —
  mesuré : 725 px sur une fenêtre de 806 px). Parer avec du **`:has()`
  scopé par contenu** : `.modal-dialog:has(.modale-detail)` /
  `:has(.modale-orphelines)` gardent 90 vw, les autres retombent au défaut
  Bootstrap (500 px — dont le formulaire rubrique, dont la règle
  intermédiaire 680 px a été **supprimée** le 26/12/2026 au profit du
  défaut) — le repli s'applique nativement si `:has()` n'est pas
  supporté. Wrappers requis : `.modale-detail` (au `showModal` de la
  modale de détail), `.modale-orphelines`, `.modale-form-rubrique`.
- **`shiny::modalDialog` (v1.16) n'a PAS de paramètre `closebutton` et ne
  rend AUCUNE croix par défaut** (vérifié : le paramètre est un no-op, la
  signature est `(…, title, footer, size, easyClose, fade)`) : la croix
  de fermeture est un helper partagé `croix_fermer_modale()` (bouton
  `.modale-fermer-haut` dans le corps de la modale, `data-bs-dismiss`
  ou `onclick` personnalisé — cf. la croix de la modale d'écrasement,
  câblée sur « Annuler »). **Piège d'ancrage** : Bootstrap 5 rend
  `.modal-body` en `position: relative` — la croix positionnée en absolute
  s'y ancre et tombe **sous le titre** ; parer avec
  `.modal-body:has(.modale-fermer-haut) { position: static; }` (la croix
  s'ancre alors sur `.modal-content`, coin haut droit).
- **Le CSS de shiny contraint les inputs à 300 px** (v2, 26/12/2026) :
  `.shiny-input-container:not(.shiny-input-container-inline) { width: 300px;
  max-width: 100% }` — les inputs du formulaire rubrique mesuraient 300 px
  dans une modale de 500 px. Parer avec une règle de spécificité
  SUPÉRIEURE (`.modale-form-rubrique .shiny-input-container { width: 100%;
  max-width: 100% }`). Même famille : `.btn-primary` du thème générait un
  texte `#3D3935` (dérivé de `fg`) — forcer `--bs-btn-color` (et hover/
  active) à `#ffffff` pour le bouton d'ajout.
- **`shiny::textInput` refuse les arguments supplémentaires** (v1.16,
  `rlang::check_dots_empty`) : impossible de passer `inputmode` (ou tout
  attribut HTML) en argument — le passer **par post-traitement du tag**
  (`champ$children[[2]]$attribs$inputmode <- "decimal"` ; le second enfant
  de `textInput` est l'`<input>` lui-même, le premier le label). Ne pas
  confondre avec `numericInput`, qui accepte `step` etc.
- **Un `<input type="number">` REFUSE la virgule décimale** (v2,
  26/12/2026 — champ « Prévisionnel ») : dans certains navigateurs,
  « 150,50 » y devient « 15050 » (corruption silencieuse). Parer avec un
  champ TEXTE + analyse tolérante serveur (`lire_montant_saisi`) +
  normalisation client au `focusout` (PAS sur l'événement `input` :
  « 1.234,56 » a un point = séparateur de milliers français, le
  reformatter en direct le corromprait).
- **`testServer` ne voit que les variables de l'environnement du serveur** :
  les fonctions de premier niveau de `app.R` ne sont PAS dans le bloc
  de test — le harnais `tbb_v2_charger()` évalue le fichier dans un env
  dont les bindings sont accessibles via `env$fonction(...)` (les
  variables LOCALES du serveur — `rv_vent`, `output`, `chips_vent`… —
  sont en revanche visibles directement).
- **Shiny conserve `input$` après le démontage** d'un élément DOM (vérifié par
  test, C1) : la valeur n'est écrasée que par le **remontage** (valeur par
  défaut renvoyée par le binding). D'où, pour des inputs recréés dans un
  `renderUI` (ventilation filtrée) : ré-initialiser via `isolate(input$...)`
  (sans créer de dépendance, sinon re-rendu à chaque frappe) avec repli sur la
  valeur importée. Et **pas d'`actionButton` dans `renderUI`** (compteur
  réinitialisé à chaque recréation → déclenchement rejoué) : préférer un
  `tags$button` + `onclick="Shiny.setInputValue(..., Math.random())"`.
  Même famille (filtres globaux du détail des dépenses, 26/12/2026) :
  un `selectInput` de filtre rendu dans le MÊME output que la table
  filtrée (donc dépendant des valeurs des filtres) est **remonté à
  chaque changement de filtre** et sa valeur retombe à son défaut
  (boucle). Parer avec un **output dédié** aux filtres
  (`output$depenses_filtres` — ne dépend que des DONNÉES, jamais des
  valeurs des filtres), la table ayant son propre output.
- **`testServer` + `observeEvent` : échauffement requis** (vérifié, chips E2).
  Dans le banc de test, le premier flush consomme la course « init » des
  `observeEvent` (`ignoreInit = TRUE`) : sans échauffement, le premier
  `session$setInputs(...)` ne déclenche **pas** le handler (artefact du banc —
  dans le navigateur le flush a lieu à chaque événement). Parer :
  `session$flushReact()` en première instruction du bloc de test. D'où aussi
  l'extraction de la logique d'état des chips en fonctions pures testables
  hors session (`chip_ajouter` / `chip_retirer` / `fusionner_map`, E2).
- **Closures capturées dans une boucle `for` + évaluation paresseuse des
  arguments R** (bug v2 du 26/12/2026, `reactable_std` — RECURRED le même
  jour dans `enregistrer_exports_tableau`) : une fonction anonyme construite
  dans la boucle qui référence une variable **réaffectée à chaque itération**
  (`fragments`, `fmt`) la lit dans son **dernier état** au moment de l'appel
  — et l'IIFE `(function(x) ...)(variable)` **ne suffit pas** : la promesse
  n'est forcée qu'à sa première lecture (donc après la boucle). Parer avec
  `force(x)` **dans** la fonction fabrique (IIFE ou `creer_handler`) — même
  famille que `force(fond)` dans `creer_style_surbrillance`. Symptôme 1 :
  styles composés (surbrillance + gras + rouge) vides ou uniformes sur
  toutes les colonnes. Symptôme 2 (exports) : **les trois boutons CSV/Excel/
  ODS produisaient un fichier ODS** (les closures `filename`/`content`
  lisaient `fmt` au clic — la promesse valait la dernière itération
  « ods ») ; le commentaire du code affirmait à tort que le passage en
  argument suffisait. Tests de régression : « v2 reactable_std : paramètre
  styles » (styles ÉVALUÉS dans `att$columns[[i]]$style`) + « v2
  enregistrer_exports_tableau : chaque handler écrit SON format » (extrait
  la clôture du handler — `h` → `renderFunc` → `{filename, content}` — et
  relit chaque fichier avec son lecteur).
- **reactable + reactR : `onclick` devient `onClick` React, où
  `return false` ne suffit PAS** (v2, 26/12/2026 — modale de détail) :
  reactable sérialise les cellules rendues côté serveur via reactR, qui
  transforme un attribut `onclick` d'un `tags$a` en `onClick` React
  (`function(_e){(function(event){...}).apply(event.target,[_e])}`).
  Contrairement à jQuery, **la valeur de retour d'un handler React est
  ignorée** : un `return false` n'annule PAS la navigation par défaut —
  un `<a href="#">` déclencherait quand même le saut « # » (remontée en
  haut de page). Parer en **omettant `href`** : un `<a>` sans href n'a
  aucune action par défaut (le curseur « pointeur » vient du CSS).
  Vérifié par inspection de la sérialisation (`reactable:::asReactTag`).
- **Pas de widget reactable dans un `showModal`** (v2, 26/12/2026 —
  modale de détail) : un widget reactable injecté dans un contenu généré
  côté serveur après coup n'est pas garanti initialisé côté client (le
  binding Shiny ne repasse pas nécessairement sur le contenu de la
  modale). Pour les vues STATIQUES (ni tri, ni pagination utiles),
  construire des **tables HTML simples** (`table_modale`) plutôt que
  `reactable_std`.
- **`tidyr::replace_na()` sur une colonne LOGIQUE coerce le replace en
  `FALSE`** (bug v2 du 26/12/2026, métadonnées) : `readxl` lit une
  colonne **entièrement vide** comme `logical` (NA), pas comme
  `numeric`. `replace_na(colonne_logique_NA, 0)` ne remplace pas par
  `0` numérique mais par **`FALSE`** (0 coercé en logique) — la colonne
  devient logique `FALSE`, et `label_euro(FALSE)` (→ `scales::round_any`)
  **échoue** (« pas de méthode pour 'round_any' applicable pour un objet
  de classe logical »). Symptôme : la modale de détail plantait sur les
  dépenses des métadonnées dont `reserve`/`engage`/`bloque` étaient
  vides (le tableau des dépenses, lui, sommait via `sum()` qui recoerce
  en numérique — d'où le plantage seulement dans la modale). Parer en
  **coercant en numérique AVANT `replace_na`** :
  `mutate(across(any_of(cols_montants), as.numeric))` (fait dans
  `tableau_intermediaire`, branches Personnel / Autres dépenses) +
  garde défensive dans `table_modale` (`if (is.logical(v)) v <-
  as.numeric(v)`). Test : « v2 intermédiaire : colonnes vides
  (logiques) des métadonnées coercées en numérique ».
- **Espace INSÉCABLE (U+00A0) dans le libellé « Engagé (non payé) »**
  (v2, S20 — décision utilisateur du 26/12/2026 : la parenthèse ne doit
  jamais se couper) : l'espace entre « (non » et « payé) » est un
  **espace insécable** (octets `C2 A0`), pas un espace ordinaire — y
  compris dans les **noms de colonnes** backtick (`Engagé (non payé)`)
  de `tbl_depenses` / `tableau_conso_exercice_cfi_eotp` et dans les
  tests. Symptôme d'une coquille : une référence tapée avec un espace
  ordinaire (`tbl$\`Engagé (non payé)\``) ne matche RIEN (silencieux),
  et les en-têtes des exports CSV/Excel/ODS portent le U+00A0. Ne pas
  « normaliser » cette chaîne ; note explicative en tête de
  `couleurs_depenses` dans `app.R`.
- `import_config_ventilation()` teste `is.null(metas()$nom) && is.null(depenses())`
  (conditions peut-être trop restrictives) — prudence en touchant la ventilation.
- `v1/rapport.Rmd` est copié dans `tempdir()` avant rendu (permissions en
  déploiement) ; ne pas dépendre du répertoire courant.
- **Shiny Server injecte son client JS avant la PREMIÈRE occurrence de
  `</head>` dans la réponse** (v2, 26/12/2026 — bug de prod, inobservable
  en local car `shiny::runApp` n'injecte rien) : un script inline
  contenant le littéral `'</head><body>'` (chaîne `document.write` des
  fonctions d'impression `imprimer_tableau` / `imprimer_modale`) faisait
  tomber l'injection (sockjs + shiny-server-client + CSS) **dans** la
  chaîne — le `</script>` du script injecté fermait le script en avance :
  erreur de syntaxe JS (fonctions indéfinies) **et JS restant AFFICHÉ EN
  TEXTE** sur la page. Parer : écrire `<\/head>` / `<\/body>` dans les
  scripts inline (dans le source R : `<\\/head>` — R rejette `\/` non
  échappé dans une chaîne) : la valeur JS reste `</head>`, mais le parser
  HTML et Shiny Server n'y voient plus de balise fermante. Vérifié sur
  prod : une seule injection (avant `</head>`), rien avant `</body>`.
  Test de régression : « v2 pied_modale_depense » (test-v2-pages.R).
- **Shiny Server lance l'app via `su --login` → PATH restreint** (v2,
  26/12/2026 — bug de prod : « quarto --version » fonctionnait en terminal
  — 1.11.9 — mais `Sys.which("quarto")` renvoyait vide dans l'app, erreur
  500 sur l'export PDF) : le PATH du processus Shiny vient du profil de
  CONNEXION (`/etc/profile`, `~/.profile`) et NON du `~/.bashrc` interactif
  (les shells `su --login` ne lisent pas `.bashrc`) — un binaire ajouté au
  PATH via `.bashrc` est invisible pour l'app. Parer côté code :
  `chemin_quarto()` (v2/rapport.R) cherche dans l'option `tbb_quarto`, les
  variables `TBB_QUARTO` puis `QUARTO_PATH` (convention du paquet R quarto),
  le PATH, puis les emplacements d'installation courants
  (`/usr/local/bin`, `/usr/bin`, `/opt/quarto/bin`, `/snap/bin`,
  `~/.local/bin`, `~/bin`, linuxbrew) **et les gisments versionnés**
  (`Sys.glob("/opt/quarto*/*/bin/quarto")`, `~/quarto*/*/bin/quarto` —
  layout courant serveur Linux `/opt/quarto/<version>/bin/quarto`, non
  couvert par un simple `/opt/quarto*/bin/quarto`) **et le quarto
  EMBARQUÉ par RStudio Server** (`/usr/lib/rstudio-server/bin/quarto/bin/quarto`
  + gisement versionné `quarto*/bin/quarto` — binaire complet présent
  sur les serveurs hébergeant RStudio Server ET Shiny Server : cas de la
  prod du 26/12/2026, où RStudio le renvoyait via `QUARTO_PATH` —
  variable propre à la session RStudio, invisible pour le processus
  Shiny), avec en repli FINAL le
  paquet `quarto` s'il est installé (`quarto::quarto_path()` — recherche =
  SOUS-ENSEMBLE des candidats : QUARTO_PATH → PATH ; PAS une dépendance
  forte, `requireNamespace` — le paquet n'est PAS dans
  `install_packages.R`) ; la liste des candidats est construite par
  `candidats_quarto_details()` (data.frame chemin + ORIGINE).
  **Diagnostic à distance** : (1) SONDE DE DÉMARRAGE
  (bloc E5 de `v2/app.R`, une fois par processus ; ignorée sous le
  harnais testthat — option `tbb_v2_fichier` posée) : le log Shiny trace
  « TBB v2 — Quarto : <chemin> » ou le `diagnostic_quarto()` complet si
  introuvable — SANS clic, dès le lancement de l'app ; (2) le
  `downloadHandler` du rapport trace « [TBB] Export PDF — début (cwd,
  USER) » en tête de `content` — si cette ligne n'apparaît PAS au clic,
  la requête n'atteint pas le handler (proxy amont, app pas redémarrée) ;
  (3) `compiler_rapport()` journalise la SORTIE de la compilation Quarto
  (stdout/stderr) dans le log — avertissements inclus (police non
  résolue…). Un onglet « Debug » temporaire (environment + candidats +
  test d'exécution dans le navigateur) a servi au diagnostic du
  26/12/2026 — RETIRÉ une fois D11 résolu. Parer côté
  serveur : symlinker le binaire dans `/usr/local/bin`, l'ajouter au
  `~/.profile` de l'utilisateur qui lance l'app, ou définir `TBB_QUARTO` /
  `QUARTO_PATH` / l'option `tbb_quarto`. Règle générale : tout binaire
  système invoqué par l'app (à ce jour : quarto uniquement — typst est
  embarqué dans quarto) doit être résolu ainsi, jamais supposé sur le
  PATH.
- **Rapport PDF v2 (E5) — pièges gt / Quarto / Typst** (tous vérifiés
  empiriquement, gt 1.4.0 + quarto/typst installés) :
  - **`quarto render --to pdf` force LaTeX** — NE JAMAIS utiliser pour le
    rapport v2 : `--to typst` est obligatoire (sinon LaTeX, absent en prod).
  - **Quarto ANCIENT peut ignorer `font-paths`** (prod du 26/12/2026) : le
    quarto EMBARQUÉ par RStudio Server compilait le PDF mais ne résolvait
    PAS Open Sans (repli Serif par défaut) alors que les TTF sont bien
    copiés dans `polices/` (YAML : `mainfont: "Open Sans"` +
    `font-paths: polices`) — avec quarto 1.12 (local), `font-paths` est
    respecté (Open Sans embarqué, vérifié `pdffonts`). Parade serveur
    (appliquée) : copier les TTF dans le répertoire polices UTILISATEUR —
    Typst fouille aussi les répertoires système :
    `mkdir -p ~/.local/share/fonts && cp …/v2/rapport/polices/*.ttf
    ~/.local/share/fonts/`. Diagnostic : la trace de compilation de
    `compiler_rapport()` au log (avertissements Quarto/Typst).
  - **gt : `style = list(...)` pour COMBINER les styles** — `c(style_a,
    style_b)` ne fonctionne pas (un seul style appliqué).
  - **`fmt_number` affiche NA en « NA »** — les montants NA sont
    pré-formatés en chaînes par `rapport_formater_montants` (« — » pour
    NA) avant le gt ; ne pas compter sur `fmt_number(na_str = …)`.
  - **gt n'exporte ni `pt()` ni `frac()` ni `em()`** — seulement
    `px()` et `pct()` (`cols_width` prend des FORMULES
    `col ~ pct(x)`, construites dynamiquement par `rapport_cols_width`
    car les noms de colonnes contiennent espaces et U+00A0 — entre
    backticks). 1 px = 0,75 pt.
  - **Blocs bruts Quarto : fenced ```` {=typst} ```` obligatoire** (le
    format `{=typst}` seul en tête de ligne sans clôture ne rend pas).
  - **Métadonnée `margin:` YAML** (réduite à `{x: 0.75in, y: 0.9in}` —
    retours utilisateur du 26/12/2026) — seule
    façon d'appliquer les marges dès la PAGE 1 : un bloc brut
    `#set page()` en corps provoque un SAUT DE PAGE.
  - **`section-numbering: "1.1"`** (métadonnée YAML) pour la numérotation
    hiérarchique des sections.
  - **Le template Typst impose `inset: 6pt` aux cellules** — réduit à
    4 pt via `#set table(inset: 4pt)` en tête du corps du .qmd.
  - **Typst ne casse PAS les jetons sans espace trop longs dans les
    cellules de tableau** (`map_cmde_4500091684`…) : il les fait DÉBORDER
    par-dessus la colonne suivante. Parer avec des **points de rupture
    invisibles U+200B** (`rapport_points_rupture` — après chaque souligné
    et toutes les 12 caractères non-espace ; invisible quand le texte
    tient). Attention : gt échappe les soulignés en « \_ » (markup
    Typst — sinon « _…_ » = ITALIQUE) ; l'insertion se fait côté DONNÉES
    (avant gt).
  - **Le template `template:` est un template PANDOC COMPLET** (v2,
    26/12/2026) : l'option remplace `typst.template` ENTIÈREMENT — un
    fichier partiel (juste `conf`) produit un document **vide** (pas de
    substitution du corps — vérifié : page blanche, `.typ` = le template
    lui-même). Parer : copier le template par défaut
    (`/opt/quarto/share/formats/typst/pandoc/typst.template`) et remplacer
    le bloc `$if(template)$…$endif$` par sa propre définition `conf`.
    Attention aussi : les commentaires `.typ` ne doivent JAMAIS contenir
    de `$…$` littéral (pandoc les substitue — ex. le nom du corps injecté
    dans un commentaire).
  - **knitr ÉCHAPPE la sortie des chunks R** (v2, 26/12/2026 — tuiles
    Typst) : un `cat()` de lignes `#…` + clôtures ```` {=typst} ````
    sort avec le préfixe `## ` ET enveloppé dans une clôture de code à 4
    backticks — pandoc ne reconnaît plus le bloc brut (rendu en code
    source). Parer avec **`knitr::asis_output()`** (testé : le bloc passe
    brut dans le `.typ`).
  - **gt sans `cols_width` = largeurs AUTO** (pas pleine largeur) : Typst
    rend `columns: n` calé sur le contenu. Pour les tableaux « 2
    colonnes » du rapport, `rapport_largeurs_defaut` émet des pct (libellé
    + reste à parts égales).
  - **`counter(page).get()` REND UN TABLEAU** (v2, 26/12/2026) : la
    comparaison directe `> 1` échoue (« cannot compare array and
    integer ») — utiliser `.first()` (comme le pied de page avec
    `counter(page).final().first()`). Masquer l'en-tête sur la première
    page : `header: context [ #if counter(page).get().first() > 1 [...] ]`.
  - **`grid` n'a PAS de `valign` mais BIEN un `align`** (v2, 26/12/2026
    — « unexpected argument » pour valign) : pour centrer verticalement
    logo + texte sur une même ligne (reprise de la marque du bandeau),
    `grid(columns: (auto, auto), align: horizon, …)` — équivalent du
    flex `align-items: center` de la navbar. Un premier essai via
    `box(baseline: -0.42em)` était MAL centré (constat utilisateur) —
    ne pas revenir à l'ancrage baseline. Les variantes de logo :
    `logo.svg` (carré pétrole, fond blanc) vs `logo-navbar.svg` (carré
    crème, navbar pétrole).
  - **gt : `tab_options(column_labels.hidden = TRUE)`** supprime
    COMPLÈTEMENT la ligne d'en-tête des colonnes (vérifié via
    `as_raw_html` : plus de `<thead>`) — pour les tableaux label/valeur
    qui se suffisent à eux-mêmes (tableau 1.2 du rapport).
  - **`test_dir()` change le cwd en `tests/testthat/`** — le test
    sous-processus de compilation (test-v2-pages.R) fait `setwd(dirname(f))`
    pour retrouver `v2/rapport.R` ; en prod Shiny le cwd = répertoire de
    l'app.
  - **`as.character(shiny.tag.list)` ne rend PAS le `<head>`** (artefact
    htmltools) — pour tester les scripts d'en-tête, utiliser
    `htmltools::renderTags(env$ui)` et lire `rt$head`.
  - **`paste0()` / `paste()` coercent les tags htmltools en CHAÎNES** (bug
    v2 du 26/12/2026, glossaire de l'onglet Aide) : un tag passé à
    `paste0()` est converti par `as.character()` en markup HTML
    (`<code>x</code>`), puis **échappé** par le tag parent → le markup
    s'affiche LITTÉRALEMENT à l'écran (`<code>` visible dans le texte au
    lieu d'être rendu). Parer en passant les éléments en ENFANTS
    SUCCESSIFS du tag (`tags$dd("texte ", tags$code("x"), " suite")` —
    htmltools les rend dans l'ordre) plutôt que dans un `paste0()`.
    Audit du 26/12/2026 (tous les `paste0(`/`paste(` avec tags à
    proximité) : une seule occurrence (définition « Disponible » du
    glossaire) — les autres portent des chaînes pures ou des classes CSS.
  - **Un marqueur brut R ne peut pas contenir `)"`** (v2, 26/12/2026 —
    `schema_composantes_svg()`) : `r"(...)"` se ferme à la PREMIÈRE
    occurrence de `)"` — le SVG inline contenait alors des séquences
    comme `marker-end="url(#fleche)"/>`, et R ne supporte PAS les
    délimiteurs personnalisés (`r"SVG(...)SVG"` → « malformed raw
    string literal », vérifié). Parer en construisant la chaîne en
    `paste` de lignes à guillemets SIMPLES R (`'...'` — les guillemets
    doubles des attributs SVG passent sans échappement ; les
    apostrophes du texte en `\'`). NB : les flèches ont été retirées le
    même jour (équivalences `+`/`=`, cf. tuile `#aide-composantes`) —
    les SVG actuels ne contiennent plus de `)"`, mais la convention
    `paste` à guillemets simples est CONSERVÉE (précaution pour les
    éditions futures).