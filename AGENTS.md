# AGENTS.md

## Projet

**TBB — Tableau de Bord Budgétaire** : outil de suivi des conventions de recherche
de l'UMR 196 Ceped. Application **Shiny flexdashboard** mono-fichier, sans base de
données : toutes les données proviennent de fichiers Excel chargés par l'utilisateur
dans la sidebar. Tout le contenu (UI, commentaires, noms de variables, commits) est
**en français**.

## Règle absolue : aucune donnée conservée sur le serveur

Les données importées (Excel) et les résultats calculés ne doivent **jamais** être
conservées sur le serveur Shiny : elles doivent disparaître en fin de session.
Contrainte valable pour tout le code (y compris `index_dev.Rmd`).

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
- État vérifié (déc. 2026) : `index.Rmd` est **conforme** — aucun mécanisme de
  persistance ; les seules écritures disque sont les `downloadHandler` et la copie
  temporaire de `rapport.Rmd`.

## Workflow de développement

Le développement se fait dans une **paire** de fichiers `_dev`, parallèle aux
fichiers de production :

| Production       | Développement      | Rôle                              |
|------------------|--------------------|-----------------------------------|
| `index.Rmd`      | `index_dev.Rmd`    | application Shiny flexdashboard   |
| `rapport.Rmd`    | `rapport_dev.Rmd`  | gabarit du rapport PDF            |
| `styles.css`     | `styles_dev.css`   | feuille de style personnalisée    |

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
- Page « Aide » de l'application (section `#Aide` dans `index.Rmd`/`index_dev.Rmd`)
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

- `index.Rmd` — l'application en production (~2600 lignes : YAML flexdashboard +
  chunks R de calcul + sections markdown). **Ne pas modifier directement pour les
  nouvelles fonctionnalités** (voir workflow de développement).
- `index_dev.Rmd` — copie de travail pour le développement des nouvelles
  fonctionnalités/versions (à créer à partir de `index.Rmd` au début d'un cycle).
  Organisé en zones marquées par des bannières de commentaires R
  (« `# Titre ---…` », jusqu'à la 80e colonne) avec sommaire en tête du chunk
  setup ; les sous-commentaires indentés dans les fonctions ne sont pas des
  bannières.
- `index_v01.Rmd`, `index_v02.Rmd`, … — anciennes versions archivées, accompagnées
  de `rapport_vNN.Rmd` et `styles_vNN.css` (leurs versions archivées du gabarit
  et du CSS) et **reroutées** vers celles-ci (`css: styles_vNN.css`,
  `rapport_gabarit <- "rapport_vNN.Rmd"`) pour rester autoportantes.
  **Ne pas modifier** (le reroutage se fait à la création de l'archive, voir
  workflow).
- `rapport.Rmd` — gabarit du rapport PDF (production), rendu par le
  `downloadHandler` « Exporter en PDF » avec une liste de `params`. Nécessite LaTeX
  (pdfLaTeX, format landscape).
- `rapport_dev.Rmd` — copie de développement du gabarit PDF (voir workflow) ;
  `index_dev.Rmd` y est branché via la constante `rapport_gabarit`.
- `styles.css` — CSS personnalisé du dashboard (**production** ; le dev utilise
  `styles_dev.css`, voir workflow) ; archivé en `styles_vNN.css` à chaque
  promotion.
- `styles_dev.css` — copie de développement de `styles.css` ; référencée par le
  YAML de `index_dev.Rmd` (`css: styles_dev.css`) ; promue en `styles.css` à
  chaque `vNN`.
- `metadonnees_modele.xlsx` — modèle du fichier principal de métadonnées.
- `TBB_fiche_procedure.pdf` — document de procédure (référentiel métier).
- `exemples_donnees/` — jeux de données permettant de **tester l'application**
  (**ignorés par git**, présents localement) :
  - **PRINCESSE** : `metadonnees_PRINCESSE.xlsx`,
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
  `Rscript tests/testthat.R`. Le harnais (`tests/testthat/helper-app.R`)
  extrait les chunks R de `index_dev.Rmd` (à défaut `index.Rmd`) et les évalue
  sans session Shiny ; les tests utilisant les jeux locaux `exemples_donnees/`
  sont sautés si ceux-ci sont absents.
- `manifest.json` — manifest rsconnect pour le déploiement (régénéré par
  `rsconnect::writeManifest()`, ne pas éditer à la main).
- `install_packages.R` — installation rapide des paquets R requis par
  l'application (liste des dépendances directes ; voir `README.md`).
- `tbb.Rproj` — projet RStudio. Pas de `app.R` (application mono-fichier Rmd).

## Formats Excel attendus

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
- L'export (`export_ventilation`, via `writexl`) regénère ce fichier.
- La saisie de la configuration se fait dans le dashboard avec **DataEditR**.

## Architecture des données (reactives)

```
personnel / autres_depenses / depenses_map / depenses_sifac
        \        |             /            /
         → depenses()  (fusion ; ids préfixés rh_ / dep_ / map_ / sifac_,
                        montant = reserve + engage + paye + bloque,
                        options : exclure_dep_nulles, simplication_ae)
        → total_reserve / total_engage / total_paye / total_bloque
          / total_consomme / total_disponible / proportion_consomme
        → consommation_annuelle, plot/tableau conso annuelle
        → ventilation_mapping() → depenses_ventilees → consommation_ventilation
          (B.4 : la chaîne graphique dépend du mapping seul ; ventilation()
          avec notes reste pour l'export et le tableau « Détail des Dépenses »)
```

Pages du dashboard : Accueil (`#accueil`), Consommation par année (`#conso-annuelle`),
Prévisionnel RH (`#rh`), Détail des Dépenses (`#depenses`), Ventilation budgétaire
(configuration + ventilation des dépenses + consommation par rubrique), Détails MAP,
Détails SIFAC, Aide.

## Conventions de code

- Pipeline magrittr `|>` ; helper `%||%` défini en tête de `index.Rmd`.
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
  (tableaux) et `readODS` (export ODS) — `DT` a été retiré. Toute
  évolution de la liste de dépendances met à jour `README.md`, cette section
  et `install_packages.R` **dans le même commit**.
- Les `input$...` de `materialSwitch` renvoient un **logique** (`TRUE`/`FALSE`, via
  `el.checked` côté JS) ; le code les lit avec `isTRUE()` (uniformisé chantier B.2
  / A24 — auparavant comparés à `"TRUE"` (chaîne), ce qui ne fonctionnait que par
  coercition de R).

## Lancement et déploiement

- Lancer : ouvrir `index.Rmd` dans RStudio (`tbb.Rproj`) → "Run Document", ou
  `rmarkdown::run("index.Rmd")`. Tester avec les fichiers de `exemples_donnees/`.
- R 4.6.2, locale `fr_FR`. Packages (liste complète et script d'installation :
  `install_packages.R`, voir `README.md`) : flexdashboard, tidyverse (dplyr,
  tibble, tidyr, stringr, stringi, purrr, ggplot2, forcats), reactable, readODS,
  shiny, shinyWidgets, kableExtra, DataEditR, readxl, writexl, lubridate,
  scales, knitr, rmarkdown. `shinyjs` a été retiré (chantier B.1 — v04) ; `DT` a
  été remplacé par `reactable` (chantier C5) ; `plotly` a été retiré (chantier
  C6 — graphiques en ggplot statique, décision D5). Rapport PDF :
  LaTeX (pdfLaTeX, landscape) côté système.
- Déploiement : rsconnect (manifest.json versionné). Voir README.md pour les URL
  de production (analytics.huma-num.fr + miroir Posit Connect Cloud).

## Pièges connus

- ~~Le bloc `export_ventilation` dupliqué~~ — **corrigé** (`index_dev.Rmd`,
  chantier B.1/A18) : le doublon a été supprimé, la définition retenue suit le
  bouton « Exporter ventilation ».
- ~~L'identifiant d'input `simplication_ae` (faute de frappe)~~ — **corrigé**
  (`index_dev.Rmd`, chantier B.2/A23) : renommé `simplification_ae` (renommage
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
  post-C). Corrigé dans `styles.css` : `.chart-stage a.shiny-download-link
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
- **Shiny conserve `input$` après le démontage** d'un élément DOM (vérifié par
  test, C1) : la valeur n'est écrasée que par le **remontage** (valeur par
  défaut renvoyée par le binding). D'où, pour des inputs recréés dans un
  `renderUI` (ventilation filtrée) : ré-initialiser via `isolate(input$...)`
  (sans créer de dépendance, sinon re-rendu à chaque frappe) avec repli sur la
  valeur importée. Et **pas d'`actionButton` dans `renderUI`** (compteur
  réinitialisé à chaque recréation → déclenchement rejoué) : préférer un
  `tags$button` + `onclick="Shiny.setInputValue(..., Math.random())"`.
- `import_config_ventilation()` teste `is.null(metas()$nom) && is.null(depenses())`
  (conditions peut-être trop restrictives) — prudence en touchant la ventilation.
- `rapport.Rmd` est copié dans `tempdir()` avant rendu (permissions en
  déploiement) ; ne pas dépendre du répertoire courant.