# PLAN.md — Chantiers d'évolution de TBB

> **Fichier temporaire de travail** — recense l'ensemble des points d'action
> identifiés avant de lancer les chantiers. À revoir ensemble, puis à mettre à
> jour / décomposer au fil de l'eau.
>
> Périmètre audité : `index.Rmd` (2635 lignes), `rapport.Rmd`, `styles.css`,
> `manifest.json`, `README.md`. **Aucune modification de code n'a été faite** à
> ce jour (analyse seule + correction de deux inexactitudes dans `AGENTS.md`).
>
> Date de l'audit : 25 décembre 2026.

## 0. Principes directeurs (rappel)

- **Aucune perte fonctionnelle** pour l'utilisateur final.
- **Aucune donnée conservée sur le serveur** (règle absolue, voir `AGENTS.md`).
- **Documentation maintenue à jour** (AGENTS.md, page Aide, fiche procédure, modèle).
- Développement via **`index_dev.Rmd`** ; stabilisation → archivage de `index.Rmd`
  en `index_vNN.Rmd` → promotion du dev.
- Tous les correctifs sont développés dans `index_dev.Rmd` et testés avec
  `exemples_donnees/`.

Légende : 🔴 bug confirmé (crash / défaut visible) · 🟠 bug latent / fragilité ·
🟡 code smell / nettoyage · ❓ point métier à valider.

## Chantier A — Audit et correctifs

### A.1 Bugs confirmés 🔴 — ✅ traités le 25/12/2026 (voir suivi en fin de fichier)

| # | Localisation | Problème | Impact | Correction proposée |
|---|--------------|----------|--------|---------------------|
| A1 ✅ | `index.Rmd` ~1737-1747 ; `rapport.Rmd` ~63-65 | `label_euro(NA)` lève une erreur (`round_any`) — **vérifié en R** | Bloc « Informations générales » de l'accueil et **export PDF** plantent si `frais_gestion` est absent | Labeler NA-safe (retour `"-"`) ou validation à l'import |
| A2 ✅ | `index.Rmd` ~105-116 (`transformer_metas`) | `across(c(budget, frais_gestion))` et `across(c(debut, fin))` lèvent une erreur si colonne absente — **vérifié en R** | Fichier de métadonnées incomplet → erreur app au lieu d'un message clair | `any_of()` + validation explicite des ids |
| A3 ✅ | `rapport.Rmd` ~78 | Doubles backticks en trop : `...decimal.mark = ",")``)` | Artefact markdown visible dans le PDF (ligne « Consommation totale ») | Supprimer les backticks en trop |
| A4 ✅ | `index.Rmd` ~2054 | `liste_ventilations()` retourne `c("a", "b")` si pas de config | Restes de debug : faux choix « a »/« b » dans le menu déroulant | Retourner `c("")` ou gère proprement le cas vide |
| A5 ✅ | `index.Rmd` ~502, 516 ; `rapport.Rmd` ~4, 44 | `format(..., "%b"/"%B")` dépend de la locale serveur — **vérifié** : en locale C → « Mar » | Mois en anglais dans les descriptions et le PDF si le serveur n'est pas en fr_FR | Format français indépendant de la locale (vecteur de mois manuel) |
| A6 ✅ | `index.Rmd` ~1623, ~2369 vs ~1057 | `scales::percent()` incohérent : sans `decimal.mark = ","` à certains endroits | « 12.3 % » affiché au lieu de « 12,3 % » selon les tableaux | Helper unique `label_pourcent()` |

### A.2 Bugs latents / fragilités 🟠

| # | Localisation | Problème | Correction proposée |
|---|--------------|----------|---------------------|
| A7 | ~392 (`lecture_map`) | Pas de `tryCatch` sur `read_excel` (contrairement aux autres lecteurs) | Fichier corrompu → écran d'erreur app | `tryCatch` + message clair |
| A8 | ~397 | `slice(-1)` retire aveuglément la 1re ligne | Si le format d'export MAP change, une vraie ligne de données est perdue sans bruit | Détecter la ligne d'en-tête dupliquée plutôt que retirer aveuglément |
| A9 | ~686-693, 777-784 | Les reactives `*_non_nettoyees` (utilisées pour afficher les erreurs de colonnes) peuvent **elles aussi** planter | Partage d'un parsing sûr unique (voir C4) |
| A10 | ~941, 1056, 1745-1747, 2368 | Divisions par zéro (budget ou prévisionnel nul) → « Inf % » / NaN. **Déclenché par les données d'exemple** : nature « Investissement » (MAP) sans ligne prévisionnelle → `Prévisionnel = 0` → part consommée = Inf % | Garde sur 0 + affichage « — » (+ alerte si une nature n'a pas de prévisionnel) |
| A11 | ~2134-2137, 2524, 2383 | Contenus Excel (descriptions, rubriques) injectés **bruts** dans le HTML (`sanitize.text.function = identity`) | Cassure de mise en page si `<`, `&`, quotes ; risque XSS (limité, outil interne) | Échapper les contenus utilisateurs (`htmltools::htmlEscape`) |
| A12 | ~2092-2149, 2163-2166 | Les `inputId` de ventilation sont construits depuis l'id de dépense : **deux dépenses avec le même id** (ex. même n° de déplacement dans deux fichiers MAP) → `inputId` en double | Warning Shiny + ventilation croisée | Détection de doublons à l'import (suffixe ou alerte explicite) |
| A13 | ~1151 (`import_config_ventilation`) | Condition `is.null(metas()$nom) && is.null(depenses())` dubitative ; retourne `NULL` vers DataEditR | Dépendance à la tolérance de DataEditR au NULL | Simplifier la condition ; toujours retourner un tableau (vide si besoin) |
| A14 | ~1945-1957 | `previsionnel_non_ventile` peut devenir négatif (sur-ventilation) sans alerte ; `saisie_config_ventilation()` appelé 2 fois | Alerter visuellement si négatif ; appel unique |
| A15 | ~59-72 (`recoder_dates_excel`) | Heuristique 1900 vs 1970 selon la grandeur des valeurs | Colonne mélangeant les deux types → dates fausses | Détecter par colonne / documenter la limite |
| A16 | ~431 | `extract()` avec regex sur « Résa : Texte » | Si le format MAP change, infos mission perdues **silencieusement** | Compter/renvoyer les non-correspondances |
| A17 | ~1241-1270 | La sidebar ne teste que `NULL`, pas les erreurs | Une reactive qui plante n'est pas signalée comme telle | `tryCatch` + statut explicite par fichier |

### A.3 Code smells / nettoyage 🟡

| # | Localisation | Problème |
|---|--------------|----------|
| A18 | ~1473-1494 vs ~1512-1533 | Bloc `export_ventilation` (reactive + downloadHandler) **dupliqué** ; la 2e définition prime, la 1re est morte |
| A19 | ~19, 26 vs ~2542 | `shinyjs` chargé mais **jamais utilisé** (le seul « JS » est un jQuery brut en `onclick`) |
| A20 | ~365-375, 2533, 2538 | Pipes `%>%` (magrittr) résiduels mélangés aux `\|>` — parfois dans un même pipeline |
| A21 | ~1882, 1919, 2411, 2441 | Indices de colonnes **codés en dur** dans `formatRound`/`formatStyle` (cassés si l'ordre change) |
| A22 | ~1875, 1912, 2404, 2440, 2572 | `pageLength = 100000` partout (pas de pagination) |
| A23 | ~851, 1417, 2502 | Faute de frappe dans l'inputId `simplication_ae` (le renommer est en fait **sûr** : pas de bookmarking) |
| A24 | ~843, 851, 2456, 2502 | Comparaisons `== "TRUE"` sur des `materialSwitch` qui renvoient un **logique** (fonctionne par coercition, mais fragile et trompeur) |
| A25 | ~35-57 | Trois labelers euro (`label_euro`, `_bis`, `_gras`) aux formats légèrement différents |
| A26 | ~250 | Faute d'accord « Aucun prévisionnel RH n'est enregistrée » + hack du tableau vide avec des colonnes nommées `" "`, `"  "`… |
| A27 | ~531-533 | `notes_map` affiche « CFI : -, eOTP : - » quand les valeurs manquent |
| A28 | ~2562-2579 | Tableau SIFAC sans `formatRound` → montants en precision brute (incohérent avec les autres tableaux) |
| A29 | ~353-356 | `cols_map_num_optionnelles` = vecteur vide (code commenté) |
| A30 | `manifest.json` | Le bundle de déploiement inclut les versions archivées `index_v01/v02.Rmd` (et inclurait `index_dev.Rmd`) |

### A.4 Points métier à valider ❓

| # | Question |
|---|----------|
| A31 | **« Nature » vs « type » — vérifié avec les données d'exemple** : les libellés **coïncident déjà** (« Fonctionnement »/« Investissement »/« Personnel » côté MAP et prévisionnel). Le vrai problème n'est pas un mapping à inventer mais l'**absence de garde** quand une nature de dépense n'a pas de ligne prévisionnelle : dans PRINCESSE, `repartition` ne contient que « Fonctionnement » alors que MAP apporte aussi « Investissement » → prévisionnel 0 → part consommée Inf % (voir A10). À confirmer : faut-il alerter l'utilisateur qu'une nature n'est pas prévisionnée, ou se contenter d'afficher « — » ? |
| A32 | `slice(-1)` sur MAP : la 1re ligne est-elle toujours un en-tête dupliqué ? |
| A33 | La logique de **simplification des dépenses** est dupliquée en deux endroits (`depenses()` ~855-874 et détails MAP ~2502-2518) : l'équivalence exacte est-elle volontaire ? (à extraire dans une fonction unique dans tous les cas) |
| A34 | Les vues « Détails MAP »/« Détails SIFAC » ignorent les options « simplification » et « exclure les dépenses nulles » (c'est annoté dans l'UI) : à préserver tel quel ou harmoniser ? |

## Chantier B — Refactoring (lisibilité, maintenabilité)

**Objectif : aucune perte fonctionnelle.** Prérequis : filet de sécurité (B.0).

### B.0 Prérequis — tests de caractérisation

- Aucun test n'existe. Avant tout refactoring, ajouter une suite `testthat`
  minimale couvrant les **fonctions pures** (sans Shiny) : `lecture_map`,
  `calcul_depenses_map`, `description_dplt`, `description_cmde`, `notes_map`,
  `transformer_metas`, `recoder_dates_excel`, la logique de simplification, les
  totaux (`total_*`).
- Fixtures : `exemples_donnees/` (jeu PRINCESSE) + cas limites fabriqués (NA,
  ids dupliqués, budget nul, fichiers vides…).
- But : certifier le « sans perte fonctionnelle » pendant le refactoring, et
  figer le comportement métier actuel avant toute modification.

### B.1 Code mort et duplications

- Supprimer le bloc `export_ventilation` dupliqué (A18).
- Supprimer `c("a", "b")` (A4), `cols_map_num_optionnelles` vide (A29), le
  `shinyjs` inutilisé (A19 — ou l'utiliser pour la confirmation de réinitialisation, voir D1).
- Extraire la logique de **simplification des dépenses** en une fonction unique
  réutilisée par `depenses()` et la page détails MAP (A33).
- Extraire la logique de **slug de nom de fichier** commune à `nom_rapport` et
  `nom_export_ventilation`.
- Extraire un helper `datatable_std()` (options identiques en 4 endroits) et un
  helper `value_box_std()` (6 boîtes quasi identiques).

### B.2 Cohérence

- Uniformiser sur le pipe `\|>` (supprimer les `%>%`) ; trancher sur `%p%`/`%add%`
  (remplacer par `paste0` ou conserver définis en un seul endroit).
- Unifier les labelers euro/pourcent en un jeu unique NA-safe (A25, A6).
- Remplacer les indices de colonnes codés en dur par les **noms de colonnes** (A21).
- Centraliser les constantes : palette de couleurs, `pageLength`, offsets `skip`,
  colonnes requises/optionnelles (déjà des constantes — les compléter).
- Nommage : corriger `simplication_ae` (A23) ; conserver le vocabulaire métier
  français ; harmoniser les noms de fonctions mi-français mi-anglais.

### B.3 Structure du fichier (décision D3)

- État actuel : un seul fichier de 2635 lignes. Options :
  1. **Statu quo + sections organisées** (bannières, sommaire en tête) — risque nul ;
  2. **Extraire les fonctions pures dans `R/*.R`**, `source()` dans le chunk setup —
     testables (B.0), diff léger, format flexdashboard inchangé ;
  3. **App Shiny complète** (`app.R` + modules + `bslib`) — maintenabilité max,
     mais réécriture lourde, à n'envisager que dans le chantier UX (décision D6).
- Recommandation : commencer par 1, puis 2 pendant le refactoring ; 3 seulement
  si le chantier UX le justifie.

### B.4 Graphe réactif

- Regrouper les petites reactives `total_reserve/engage/paye/bloque` en une
  unique reactive renvoyant une liste nommée (chaînes d'invalidation plus courtes).
- **Découpler les « notes » du graphe de ventilation** (voir C1) : le graphique
  ne doit pas se recalculer quand on saisit une note textuelle.
- Uniformiser la gestion d'erreurs : `tryCatch` cohérent + **messages actionnables**
  (quel fichier, quelle feuille, quelle colonne, format attendu) — généraliser le
  pattern déjà utilisé pour les métadonnées.

## Chantier C — Performance / réactivité

Hotspots classés (à confirmer par profilage une fois l'app lancée) :

| # | Hotspot | Localisation | Problème | Piste |
|---|---------|--------------|----------|-------|
| C1 | **Page ventilation des dépenses** | ~2081-2180 | 1 `selectInput` + 1 `textInput` **par dépense** (centaines d'inputs) ; `ventilation()` boucle sur tous les inputs → **chaque changement** (dont la saisie d'une note) recalcule toute la chaîne aval (graphique + tableau) | Pagination/filtre, affectation par lot, debounce des notes, découplage notes/graphique (B.4) |
| C2 | **Page Détails MAP** | ~2450-2553 | Boucle par dépense : filtre sur table entière (O(n²)), un `kable` par dépense, concaténation HTML par `c()` en boucle (O(n²)) | `split()` une fois, construction par liste + `paste`, pré-calcul des consumptions par id ; détails à la demande (modale) |
| C3 | **Parsing MAP** | ~453-466 | `rowwise()` + `map_trouver_mission_depuis_commande()` qui rescanne toute la table par ligne → O(n²) | Vectoriser via jointure / `group_by` |
| C4 | **Double parsing** | ~674-693, 730-784 | Fichiers MAP/SIFAC parsés **deux fois** (`_brutes` + `_non_nettoyees`) | Parsing unique partagé entre les deux usages |
| C5 | **Tableaux DT** | 4 `renderDataTable` | `pageLength = 100000` : toutes les lignes envoyées au navigateur | Vraie pagination ou traitement serveur ; envisager `reactable` (décision D4) |
| C6 | **Graphiques** | ~1781, 2294 | Conversion `ggplotly()` à chaque recalcul ; incohérence plotly (annuel) vs statique (ventilation) | ggplot statique là où l'interactivité n'apporte rien (décision D5) |
| C7 | **Caching** | — | Aucun `bindCache` sur les parsings coûteux | `bindCache` clé = contenu des fichiers |
| C8 | **Retour utilisateur** | — | Pas d'indicateur de chargement sur les calculs longs (Détails MAP, génération PDF) | Indicateurs « busy » (bslib ou shinycssloaders) |

## Chantier D — UX/UI

**Objectif : conserver toutes les fonctionnalités, offrir une expérience plus
esthétique, ergonomique et fluide.**

### D.1 État actuel

- Framework : **flexdashboard** (Bootstrap 4, Bootswatch « yeti »), mise en page
  défilement vertical.
- Navigation : Accueil · Consommation par année · Prévisionnel RH · Détail des
  Dépenses · Ventilation budgétaire (3 sous-pages) · Détails MAP (3 sous-pages) ·
  Détails SIFAC · Aide.
- Moteurs de tableaux hétérogènes : DT, `renderTable` (statique), DataEditR,
  tableaux HTML écrits à la main.
- Graphiques hétérogènes : plotly (annuel) vs ggplot statique (ventilation).
- Sidebar chargée : messages d'erreur, 4 champs de fichiers, 2 interrupteurs,
  boutons d'export, lien de réinitialisation.

### D.2 Problèmes identifiés

| # | Problème |
|---|----------|
| D1 | « Réinitialiser » est un simple lien vers `./` — **aucune confirmation** → risque de perte de la saisie de ventilation non exportée |
| D2 | Premier lancement : texte d'erreur rouge plutôt qu'un véritable **onboarding** (le modèle Excel n'est lié que depuis la page Aide) |
| D3 | Sidebar : pas de statut d'import par fichier (✓/✗ + détail), mélange erreurs/saisies/boutons |
| D4 | Pas d'explication (info-bulles) sur les notions clés (réservé/engagé/payé/bloqué) — les explications sont uniquement sur la page « Détail des Dépenses » |
| D5 | Le survol plotly affiche des montants **non formatés** (pas en €) |
| D6 | Incohérences : formats de pourcentages, styles de tableaux, interactivité des graphiques, montants SIFAC non arrondis |
| D7 | Saisie de la ventilation à la main (centaines d'inputs) —ergonomie faible + lente (C1) |
| D8 | Page « Détails MAP » : cartes HTML lourdes ; le texte « Astuce : cliquez deux fois » camoufle un **bug de défilement** à corriger plutôt qu'à documenter |
| D9 | Pas d'indicateur de chargement (calculs longs, génération du PDF) |
| D10 | Bootstrap 4 / thème yeti : aspect daté, contrôle de mise en page limité, pas de mode sombre |

### D.3 Pistes et options (décisions D4-D7)

- **Onglets / navigation** : regrouper en menus (ex. « Budget », « Dépenses »
  [toutes + MAP + SIFAC], « Ventilation », « Prévisionnel », « Aide ») ;
  renommer pour plus de clarté.
- **Moteur de tableaux** : (a) garder DT partout avec vraie pagination + exports
  unifiés ; ou (b) `reactable` pour les grandes listes (plus rapide, pagination
  intégrée, rendu moderne) + DT là où l'export Excel/CSV est requis. → **D4**.
- **Moteur de graphiques** : (a) plotly partout avec info-bulles en € +
  `config(locale = "fr")` ; ou (b) ggplot statique (plus rapide) là où
  l'interactivité n'apporte rien. → **D5**.
- **Saisie de la ventilation** : repenser — affectation filtrée/par lot
  (sélectionner plusieurs dépenses → affecter une rubrique), ou grille éditable,
  ou « Excel comme source de vérité » (import/export) avec aperçu en lecture
  seule dans l'app. → **D7** (plus gros gain ergonomie + performance).
- **Framework d'interface** : (a) rester sur flexdashboard + améliorations
  CSS/thème (risque faible) ; (b) flexdashboard + thème `bslib` (Bootstrap 5) ;
  (c) migration vers une app Shiny `bslib::page_navbar`/dashboard (contrôle total,
  réécriture lourde). → **D6** ; approche recommandée : quick wins d'abord, puis
  prototype bslib évalué séparément.
- **Transversal** : écran d'accueil/onboarding + téléchargement du modèle ;
  confirmation de réinitialisation ; info-bulles/glossaire ; palette cohérente et
  accessible ; indicateurs de chargement ; responsive ; accessibilité (contrastes,
  ARIA, navigation clavier).

### D.4 Rapport PDF

- Corriger A1/A3 (crash + artefact).
- Optionnel : sommaire, en-tête/pied de page (nom du projet + date), graphique de
  ventilation, formatage homogène.

## Chantier transversal (déploiement, docs, infra)

| # | Point |
|---|-------|
| X1 | `.rsignore` pour le déploiement : exclure `index_v*.Rmd`, `index_dev.Rmd`, `exemples_donnees/`, `TBB_fiche_procedure.pdf`, `metadonnees_modele.xlsx` (ces deux derniers étant récupérés depuis GitHub raw par la page Aide) → bundle plus léger |
| X2 | `renv.lock` pour la reproductibilité des paquets (aujourd'hui figés seulement par `manifest.json` au déploiement) — optionnel |
| X3 | Enrichir `README.md` (description, comment lancer, renvoi vers la page Aide) — optionnel |
| X4 | Corriger deux inexactitudes dans `AGENTS.md` (materialSwitch renvoie un logique ; renommer `simplication_ae` est sûr) — **fait en même temps que cet audit** |
| X5 | Régénérer `manifest.json` via `rsconnect::writeManifest()` avant chaque déploiement |

## Ordre d'exécution (acté — décision D1)

1. **A — Correctifs de bugs** (rapide, forte valeur) : A1-A6 d'abord, puis
   A7-A17. Dans `index_dev.Rmd`, testé avec `exemples_donnees/`.
2. **B.0 — Tests** des fonctions pures (filet de sécurité), **puis B —
   Refactoring** (B.1 → B.4), sans perte fonctionnelle.
3. **C — Performance** : les hotspots C1-C4 rapportent le plus ; C5-C8 se font
   au fil de l'eau avec D.
4. **D — UX/UI** : d'abord les quick wins (D1-D6, D9), puis les décisions
   structurelles (D4-D7), puis la migration de framework si validée.
5. **X — Transversal** réparti (surtout X1 avant le prochain déploiement).

Chaque étape = commit/PR validée, re-test de l'app, documentation mise à jour
(AGENTS.md + page Aide si le comportement change).

## Décisions

### ✅ Pris le 25 décembre 2026

| # | Décision | Choix retenu |
|---|----------|--------------|
| D1 | Ordre des chantiers | **A → B.0 → B → C → D** ; X réparti (perf C fondue dans B/D) |
| D2 | Tests avant refactoring | **Oui** — testthat minimal sur les fonctions pures (étape B.0) |
| D6 | Framework d'interface | **Progressif** — quick wins flexdashboard d'abord, puis **prototype bslib** à évaluer séparément |
| D9 | Part consommée (A10/A31) | **Garde + alerte** — afficher « — » quand prévisionnel = 0 **et** alerter si une nature n'est pas prévisionnée |

### 🔜 À discuter avant le chantier concerné (recommandations maintenues)

| # | Décision | Recommandation | Chantier |
|---|----------|----------------|----------|
| D3 | Structure du fichier | Sections organisées, puis extraction `R/*.R` ; `app.R` seulement si migration D6 | B |
| D4 | Moteur de tableaux | Hybride : `reactable` (grandes listes) + DT (exports requis) | D |
| D5 | Moteur de graphiques | ggplot statique par défaut, plotly si valeur ajoutée ; info-bulles en € | D |
| D7 | Saisie de la ventilation | Affectation filtrée/par lot ; Excel comme source de vérité | D / C1 |
| D8 | Déploiement (`.rsignore`) | Oui (X1) — avant prochain déploiement | X |

### ✅ Mineurs / déjà traités

| # | Décision | Statut |
|---|----------|--------|
| D10 | Corrections `AGENTS.md` | **Fait** (commit `3cd6bbe`) |

## Suivi d'avancement

### Chantier A.1 — ✅ terminé le 25/12/2026 (dans `index_dev.Rmd` + `rapport_dev.Rmd`)

Workflow parallèle mis en place : `rapport_dev.Rmd` (copie de `rapport.Rmd`),
`index_dev.Rmd` branché dessus via la constante `rapport_gabarit` ; à la
validation, archivage `index_vNN` + `rapport_vNN` (même numéro) puis promotion
des deux `_dev` (voir `AGENTS.md`).

Correctifs appliqués et validés (logique testée en R, dont sous locale C ;
43 + 11 chunks R parsés sans erreur) :

- **A1** : `label_euro` NA-safe dans `index_dev.Rmd` et `rapport_dev.Rmd`
  (NA → « — » ; NULL → `character(0)`, préservé pour `%||%`) ; ancien labeler
  conservé sous `label_euro_base`.
- **A2** : `transformer_metas` utilise `any_of()` sur `budget`/`frais_gestion`
  et `debut`/`fin`.
- **A3** : doubles backticks supprimés dans `rapport_dev.Rmd` (ligne
  « Consommation totale »).
- **A4** : `liste_ventilations()` retourne `c("")` au lieu de `c("a", "b")`.
- **A5** : helper `format_date_fr()` (vecteurs `mois_fr`/`mois_fr_court`,
  indépendant de `LC_TIME`, « 1er septembre 2019 ») dans les deux fichiers ;
  remplace `format(..., "%e %b %Y")` (descriptions DPLT/commandes) et
  `format(..., "%d %B %Y")` (fiche signalétique). La date du PDF est passée
  au gabarit via le nouveau paramètre `date_rapport` (le R inline du YAML
  s'évalue avant le chunk setup).
- **A6** : helper unique `label_pourcent()` ; les 4 appels
  `scales::percent()` dispersés de `index_dev.Rmd` remplacés.

À noter : les bugs correspondants restent présents dans `index.Rmd` /
`rapport.Rmd` (production) jusqu'à la « version nettoyée » (archivage v03 +
promotion), puis le refactoring (chantier B) reprendra dans un `index_dev.Rmd`
neuf.
