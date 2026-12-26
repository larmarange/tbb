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

### A.2 Bugs latents / fragilités 🟠 — ✅ traités le 25/12/2026 (A11 et A16 reportés, voir suivi)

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
| A32 ✅ v2 | ~2368-2375 (`tbl_depenses`) | `paste(Notes, " \| ", notes_ventilation)` quand `Notes` de la dépense est NA → la chaîne « NA \| note » s'affiche dans le tableau | Note d'affichage trompeuse | **Corrigé en v2** (26/12/2026 : note de ventilation seule quand la note de dépense est NA) ; v1 gelée, inchangée |
| A33 ✅ v2 | ~2368-2375 (`tbl_depenses`) | `left_join` ventilation : `notes_ventilation` NA pour les dépenses non ventillées → `str_length(NA) > 0` = NA → `if_else` renvoie NA → **les `Notes` d'origine sont effacées** | Une dépense non ventillée porteuse d'une note la perd dans le tableau | **Corrigé en v2** (26/12/2026 : Notes d'origine conservées) ; v1 gelée, inchangée |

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
| A32 | `slice(-1)` sur MAP : la 1re ligne est-elle toujours un en-tête dupliqué ? — **Répondu le 25/12/2026 : non, c'est une ligne de totaux** (sommes par colonnes ; `Exercice`/`Nature de dépenses` vides). Vérifié sur PRINCESSE et les 2 fichiers MAP dotation. Correction A8 : détection de cette ligne plutôt que `slice(-1)` aveugle. |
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

### B.1 Code mort et duplications — ✅ traité le 25/12/2026 (voir suivi en fin de fichier)

- Supprimer le bloc `export_ventilation` dupliqué (A18).
- Supprimer `c("a", "b")` (A4), `cols_map_num_optionnelles` vide (A29), le
  `shinyjs` inutilisé (A19 — ou l'utiliser pour la confirmation de réinitialisation, voir D1).
- Extraire la logique de **simplification des dépenses** en une fonction unique
  réutilisée par `depenses()` et la page détails MAP (A33).
- Extraire la logique de **slug de nom de fichier** commune à `nom_rapport` et
  `nom_export_ventilation`.
- Extraire un helper `datatable_std()` (options identiques en 4 endroits) et un
  helper `value_box_std()` (6 boîtes quasi identiques).

### B.2 Cohérence — ✅ traité le 25/12/2026 (voir suivi en fin de fichier)

- Uniformiser sur le pipe `\|>` (supprimer les `%>%`) ; trancher sur `%p%`/`%add%`
  (remplacer par `paste0` ou conserver définis en un seul endroit).
- Unifier les labelers euro/pourcent en un jeu unique NA-safe (A25, A6).
- Remplacer les indices de colonnes codés en dur par les **noms de colonnes** (A21).
- Centraliser les constantes : palette de couleurs, `pageLength`, offsets `skip`,
  colonnes requises/optionnelles (déjà des constantes — les compléter).
- Nommage : corriger `simplication_ae` (A23) ; conserver le vocabulaire métier
  français ; harmoniser les noms de fonctions mi-français mi-anglais.

### B.3 Structure du fichier (décision D3) — ✅ traité le 25/12/2026 (option 1)

- État actuel : un seul fichier de 2635 lignes. Options :
  1. **Statu quo + sections organisées** (bannières, sommaire en tête) — risque nul ;
  2. **Extraire les fonctions pures dans `R/*.R`**, `source()` dans le chunk setup —
     testables (B.0), diff léger, format flexdashboard inchangé ;
  3. **App Shiny complète** (`app.R` + modules + `bslib`) — maintenabilité max,
     mais réécriture lourde, à n'envisager que dans le chantier UX (décision D6).
- Recommandation : commencer par 1, puis 2 pendant le refactoring ; 3 seulement
  si le chantier UX le justifie.

### B.4 Graphe réactif — ✅ traité le 25/12/2026 (découplage notes/graphique ; 2 items reportés avec motifs)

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
| C1 | **Page ventilation des dépenses** | ~2081-2180 | 1 `selectInput` + 1 `textInput` **par dépense** (centaines d'inputs) ; `ventilation()` boucle sur tous les inputs → **chaque changement** (dont la saisie d'une note) recalcule toute la chaîne aval (graphique + tableau) | ✅ traité (décision **D7** : filtres + affectation par lot — voir suivi C1) ; découplage notes/graphique déjà fait (B.4) |
| C2 | **Page Détails MAP** | ~2450-2553 | Boucle par dépense : filtre sur table entière (O(n²)), un `kable` par dépense, concaténation HTML par `c()` en boucle (O(n²)) | ✅ traité (pré-calculs + `split()` + liste, ×7 — voir suivi C2) ; reste : détails à la demande (modale) → D |
| C3 | **Parsing MAP** | ~453-466 | `rowwise()` + `map_trouver_mission_depuis_commande()` qui rescanne toute la table par ligne → O(n²) | ✅ traité (vectorisation, voir suivi C3) |
| C4 | **Double parsing** | ~674-693, 730-784 | Fichiers MAP/SIFAC parsés **deux fois** (`_brutes` + `_non_nettoyees`) | ✅ traité (lecture unique partagée, voir suivi C4) |
| C5 | **Tableaux DT** | 4 `renderDataTable` | `pageLength = 100000` : toutes les lignes envoyées au navigateur | ✅ traité (migration **reactable** + exports serveur CSV/Excel/ODS + impression navigateur — décision D4, voir suivi C5) ; `DT` retiré |
| C6 | **Graphiques** | ~1781, 2294 | Conversion `ggplotly()` à chaque recalcul ; incohérence plotly (annuel) vs statique (ventilation) | ✅ traité (décision **D5** : ggplot statique partout, `plotly` retiré — voir suivi C6) |
| C7 | **Caching** | — | Aucun `bindCache` sur les parsings coûteux | ❌ écarté tel quel : `bindCache` persisterait au-delà de la session (règle absolue) ; besoin couvert par C4 (cache de session), voir suivi C7 |
| C8 | **Retour utilisateur** | — | Pas d'indicateur de chargement sur les calculs longs (Détails MAP, génération PDF) | ✅ traité — **indicateurs *busy* intégrés de Shiny** (≥ 1.16, déjà actifs ; aucun paquet — voir suivi C8) |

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
| D12 | **Changement de viewport → rechargement complet de l'app** (constaté le 25/12/2026, vérification navigateur C5) : redimensionner la fenêtre ou changer d'écran recharge la page et **perd les fichiers chargés** (conséquence de la non-persistance — règle absolue — mais l'expérience utilisateur doit le savoir). Comportement flexdashboard : à anticiper en refonte (D6) — reprise d'état côté client, ou avertissement avant rechargement |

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

### D.5 — Décisions actées (chantier D, 25/12/2026)

Le chantier D est une **refonte complète** : migration de flexdashboard vers
**Shiny bslib**, dans un nouveau sous-répertoire `v2/` (la v1 flexdashboard est
gelée comme version stable). Feuille de décisions complète.

> **⚠️ Contrainte figée (transversale à tout le chantier D)** : **la structure
> des fichiers Excel importés ne peut pas changer.** C'est un contrat avec
> l'amont (services budgétaires IRD / CEPED), pas une variable de design :
> feuilles, noms de colonnes et offsets `skip` restent **strictement
> identiques** à la v1 (cf. « Formats Excel attendus » dans AGENTS.md).
> Conséquences :
>
> - les fonctions `lecture_*` (métadonnées, MAP, SIFAC, ventilation) sont
>   **portées à l'identique** dans la v2 — mêmes offsets, mêmes validations,
>   mêmes messages — aux étapes E1 à E4 ;
> - les listes de colonnes (`cols_map_requises`, `cols_map_optionnelles_toutes`,
>   `cols_sifac_requises`) restent la **source unique de vérité** (page Aide) ;
> - `metadonnees_modele.xlsx` et la fiche procédure demeurent valables tels
>   quels ;
> - **aucune « amélioration » de format** n'est permise en v2, même si elle
>   paraît évidente : un nouveau format casserait les circuits existants.

> **📝 Note — format ODS (v2)** : possibilité d'importer les fichiers
> **métadonnées** et **ventilation** en **ODS** — *structure identique* à la
> version Excel (mêmes feuilles, colonnes, offsets `skip` ; le contrat figé
> ci-dessus n'est pas modifié, seul le conteneur s'élargit). L'**export de la
> ventilation** devient sélectionnable **au choix entre Excel (`writexl`) et
> ODS (`readODS` — déjà dépendance pour l'export des tableaux)**, structure
> toujours identique. À implémenter en **E1** (métadonnées) et **E4**
> (ventilation) ; MAP et SIFAC restent au format Excel.

**Framework et dépôt**

| Sujet | Décision |
|-------|----------|
| Framework d'interface | **Shiny autonome + bslib 0.12** (Bootstrap 5), en remplacement de flexdashboard. `v2/app_dev.R` (dev) → `v2/app.R` (prod, promotion v06 — **FAITE le 26/12/2026** : `app.R` est le fichier servi par Shiny Server ; plus de paire `_dev` pour la v2, cf. AGENTS.md workflow). **Découpage en plusieurs fichiers .R possible si pertinent** (entrée + modules + `R/` ; la contrainte « mono-fichier », héritée de flexdashboard, ne s'applique plus à la v2 — décision utilisateur du 25/12/2026 ; le harnais testthat s'adaptera au chargement des fichiers sources). `bslib` confirmé (règle des paquets). |
| Versions majeures futures | Une prochaine version avec **changement majeur** irait dans un **sous-répertoire `v3/`** (convention analogue à `v1/`, `v2/`, `archives/`) — décision utilisateur du 25/12/2026. |
| Dépôt | **Dépôt unique `tbb`** (pas de `tbb2`) : documentation, tests et code serveur partagés. |
| Cohabitation Shiny Server | **Sous-répertoires** : `v1/` (stable), `v2/` (dev), `archives/` + `index.html` à la racine (page d'accueil avec boutons « Version stable » / « Version de développement », renommés « Version historique » / « Version moderne » après finalisation). **Pas d'app à la racine** → chaque sous-répertoire est servi à son URL (`…/tbb/v1/`, `…/tbb/v2/`, `…/tbb/archives/index_vNN.Rmd`). |
| Test local | v2 sur le **port 7801** (à côté de la prod 7790 et du dev flexdashboard 7800). Promotion **v06** seulement en équivalence fonctionnelle. |
| Logo Ceped | **Aucun** dans l'app (le TBB sert d'autres unités). Logo **TBB neutre** : **piste 1 — monogramme retenue** (arbitrage utilisateur du 25/12/2026) : carré arrondi pétrole, sigle crème, filet turquoise ; `v2/www/brand/logo.svg` + favicon assorti. **Variante navbar crème** (`logo-navbar.svg` : carré crème, sigle pétrole) — le carré pétrole se fondant dans la navbar pétrole (arbitrage du 26/12/2026). |

**Thème et palette (deux palettes distinctes)**

| Sujet | Décision |
|-------|----------|
| Palette thème (marque Ceped, *chrome* seulement) | Turquoise `#3b9e95`, pétrole `#003d4c`, gris-teal `#7f9ea5`, cramoisi `#b30e2a`, orange `#ff8f00`, tan `#a98d76`, crème `#ebe7e0`/`#f2eee7`, charbon `#3d3935` (extraites de ceped.org). |
| Palette dépenses | **Paul Tol `bright`** (+ `light` réservé aux fonds de cellules de tableaux) : les couleurs portent le **sens métier de l'état** (décision utilisateur du 26/12/2026) — engagé = bleu `#4477AA` (point de départ), réservé = jaune `#CCBB44` (« en attente », vigilance), payé = vert `#228833` (fin du processus), bloqué = rouge foncé `#B24C59` (situation problématique — `#EE6677` assombri de 25 % pour le contraste AA du texte blanc, décision du 26/12/2026), prévisionnel = pétrole de marque `#003d4c` (S16 — usage exclusif : les graphes, cohérent avec le badge « Budget total »), inconnu = gris `#BBBBBB`. **Écart graphes (S16, 26/12/2026)** : dans `echelle_conso` (les deux graphes uniquement), engagé (non payé) → **cyan `#66CCEE`** (« début du process » — le bleu `#4477AA` reste la couleur d'Engagé dans tuiles/tableaux) et prévisionnel → pétrole. **Texte blanc sur le vert, le rouge, le bleu et le teal** (`fg_blanc_force`, décision du 26/12/2026 — le noir WCAG pesait sur les tags/tuiles). **Disponible = teal de la marque `#3b9e95`** (hors palette Tol : solde budgétaire structurel, PAS une composante — remonté dans la ligne « Budget » de la Synthèse, à côté du budget total et de la consommation). **Source unique de vérité en R → variables CSS → légende partagée.** Le feu tricolore de consommation (vert → moutarde → rouge → violet, hex littéraux propres) est **découplé** des composantes ; la tuile Synthèse « Consommation du budget » le rend en **teinte claire** (`teinte_cellule`) pour ne pas se confondre avec les composantes (décision du 26/12/2026). Remplace la rampe « froid→chaud » réservé→engagé→payé (le rouge « payé » se lisait comme un danger) et `couleurs_tbb` de la v1. La v1 (gelée) conserve son ancienne palette — divergence assumée. Validation daltonisme (simulations Tol) au test. |
| Polices | **Open Sans** (principale) + **Crimson Text** (accents gras-italique), **auto-hébergées** (`v2/www/fonts/`, RGPD — pas de Google/CDN à l'exécution ; éviter `bs_theme_fonts()`). Open Sans est une police **variable** : un seul woff2 par sous-ensemble (latin + latin-ext) sert les poids 400/600/700. Script de build : `scripts/get_fonts.R`. |

**Navigation et mise en page**

| Sujet | Décision |
|-------|----------|
| Navigation | **Navbar** en haut (menus déroulants Vue d'ensemble / Dépenses / Ventilation + icône `?`) ; **sidebar repliable** à gauche (fichiers + statuts + interrupteurs + exports) ; **tiroir offcanvas** à droite pour l'aide contextuelle (page courante + glossaire) ; page Aide épurée mais conservée. bslib fournit nativement offcanvas/accordion/tooltip/value_box/page_navbar/toggle_sidebar. |
| Onboarding | Carte **« Premiers pas »** sur Accueil : checklist ordonnée des 4 sources d'import (métadonnées → MAP → SIFAC → ventilation) avec **statut vivant** (✔ quand un fichier valide est chargé) ; masquée une fois des dépenses importées. **Pas de modale de bienvenue** (préférence utilisateur du 26/12/2026 : l'onboarding vit sur la page d'accueil) ; **badges de statut d'import** dans la sidebar (✓ N lignes / ⏳ / ✗ + erreurs par fichier). |
| **Métadonnées facultatives (v2)** | La v1 affichait un message rouge (« chargez les métadonnées pour lancer le tableau de bord ») mais était **dans les faits fonctionnelle** sans ce fichier : `depenses()` fusionne chaque source indépendamment, donc MAP/SIFAC seuls produisaient déjà totaux, conso par année (sans prévisionnel) et détail des dépenses (budget/proportion → « - »). La v2 **officialise** ce mode partiel : libellé « Métadonnées » (l'optionnalité est expliquée par l'infobulle, la carte « Premiers pas » et la note d'Accueil), badges de statut par import ; budget, proportion et prévisionnel ne sont calculés que si la feuille `repartition` est chargée. Décision utilisateur du 26/12/2026. |
| Fichiers MAP/SIFAC | **Chips ajoutables/retraitables** (charger un fichier à la fois, retirer un fichier, statut par fichier) en remplacement du champ `multiple=TRUE` unique ; **un fichier invalide n'exclut que lui-même** (assouplit la règle C4 « un fichier invalide invalide tout »). |
| Tableaux | Badges d'état + **barres de progression « % consommé »** + filets colorés par groupe ; **2 à 3 variantes de rendu** prototypées au test pour choix de l'utilisateur. |
| Édition des rubriques (ventilation) | **Tranché en E4 (décision E4.1, 26/12/2026)** : tableau reactable + **modale formulaire** (validation bloquante) — ni rhandsontable ni DataEditR ; édition par indice (lignes sans identifiant). |
| **Confidentialité** | La règle absolue (« aucune donnée conservée sur le serveur ») doit être **visible dans la v2** : rappel proéminent (icône cadenas + phrase) — ex. badge dans la sidebar et/ou mention sur Accueil et en pied de page de l'app. Déjà mis en évidence sur la page d'accueil `index.html` (bandeau). |

**Rapport PDF (D11)**

| Sujet | Décision |
|-------|----------|
| Moteur | **Quarto + Typst** (quarto 1.12.2 + typst 0.15.1 disponibles localement, noté D11). ⚠️ Vérifier quarto + typst sur le serveur de prod (analytics.huma-num.fr) et le miroir Connect Cloud. Valider la typographie française. Mécanisme `params` → render → `downloadHandler` conservé. |

**Découpage en étapes**

| Étape | Périmètre |
|-------|-----------|
| **D.0** | Socle : `v2/app_dev.R` (thème bslib Ceped + polices Open Sans/Crimson embarquées + navbar + sidebar repliable + offcanvas + lien « Version stable » → `v1/`) ; adaptation du harnais testthat à `app.R` ; dépendance `bslib` (README/AGENTS/install_packages.R dans le même commit) ; logo TBB (pistes SVG). |
| **E1** ✅ | Core : pipeline réactif, Accueil, totaux, consommation annuelle — **avec portage à l'identique des fonctions `lecture_*`** (format Excel inchangé, contrainte figée ci-dessus ; **métadonnées importables aussi en ODS**, note ci-dessus). **Complété le 26/12/2026** : pages « Consommation annuelle » (graphe ggplot + synthèse + alerte D9) et « Détail des dépenses » (reactable + exports CSV/Excel/ODS/impression) portées avant E2 — voir la section v2 d'AGENTS.md. Colonne « Total » du détail en **tags colorés de statut** (`statut_depense()`, calculés APRÈS simplification — décision du 26/12/2026, détails dans AGENTS.md). **Révisé le 26/12/2026 (S12–S13)** : tableaux « Vue annuelle » en orientation **non transposée** (carte « Prévisionnel annuel », colonne « Total » en gras) + tuile « **Consommation du budget** » (tableau par nature) sur la Synthèse. **Révisé le 26/12/2026 (S14–S18)** : thème ggplot moderne + grille claire + couleurs des graphes écartées des composantes (S14, S16) ; icône « Informations générales » (S15) ; **alerte D9 supprimée** (S17 — la garde reste) ; graphe annuel en **barres horizontales** + légende en bas (S18) ; bandeaux de facettes **horizontaux + wrap** ventilation (S19). |
| **E2** ❌ | ~~MAP (détails + chips)~~ — **ANNULÉE le 26/12/2026, absorbée par la modale de détail (S10)** : pas de page « Détails MAP » dédiée ; le descriptif d'une dépense du détail des dépenses est cliquable et ouvre la modale (`modale_depense`), qui affiche notamment les lignes brutes MAP et les auxiliaires `ae`/`cp`/`bf`/`sr`. Les **statuts de dépense** (`statut_depense()`, décision du 26/12/2026 — 7 règles métier calculées APRÈS simplification, couleurs de la palette métier, tolérance demi-centime) sont définis, testés (colonne « Total » du détail des dépenses) et **réutilisés par la modale** (tag statut du Total). Le mécanisme de **chips** MAP est déjà en place (onboarding O1). |
| **E3** 🟢 | ~~SIFAC (page dédiée + chips)~~ — **page ANNULÉE le 26/12/2026, absorbée par la modale (S10)** ; le **pipeline de données SIFAC est BRANCHÉ le 26/12/2026** (branche SIFAC de `tableau_intermediaire()` — décisions **S2–S7** : `engage` = Σ « Montant engagé HTR » − Σ « Montant payé HTR », `reserve` = `bloque` = 0, nature « Fonctionnement » (S5), `ae`/`cp` auxiliaires bruts (S2), **`bf` = `sr` = NA** (S2–S3 — `BLOCAGE DE FONDS` = piste future, non implémentée), année par ligne + `min` à la dépense (S6), `cfi` = `Centre fin.` / `eotp` = tiret (S7)). Les dépenses SIFAC alimentent le tableau des dépenses, la vue annuelle et la modale de détail (lignes brutes du flux). Équivalence v1 vérifiée sur le jeu dotations (Σ engagé et Σ engage identiques). ⚠️ Migration **SIFAC+ 2027** (décision **S4**). |
| **E4** ✅ | Ventilation (configuration, affectation, conso par rubrique ; édition des rubriques ; **import ODS + export au choix Excel/ODS**, note ci-dessus). **Déplacer le bouton « Exporter la ventilation (Excel) » de la sidebar (désactivé au socle D.0/E1) vers le panneau « Ventilation budgétaire »** : le fichier de ventilation étant généré dans cet onglet (aide — infobulle sidebar + page Aide — mise à jour en ce sens le 26/12/2026). **Implémenté le 26/12/2026** (décisions **E4.1–E4.6** ci-dessous) : trois sous-pages du menu « Ventilation » (Rubriques (configuration) / Affectation des dépenses / Consommation par rubrique), état de la ventilation **en mémoire** (`rv_vent` — édition des rubriques par modales, affectation par lot + individuelle, orphelines conservées), export Excel/ODS depuis la page d'affectation. **Révisé le 26/12/2026 (E4.6)** : boutons Modifier/Supprimer PAR LIGNE (confirmation), renommage propagé aux affectations, suppression → non ventilées (notes conservées), modale formulaire refondue (bulles d'aide, snake_case auto, suggestions de groupe). **Révisé de nouveau le 26/12/2026 (E4.7–E4.10)** : confirmation avant d'écraser une saisie en mémoire au rechargement d'un fichier, encadré de sauvegarde (deux pages) + alerte « budget non ventilé » revenue sur la page Rubriques avec explicatif, croix de fermeture sur TOUTES les modales (helper partagé), champ « Prévisionnel » texte (virgule OU point décimal, deux décimales, unité €). **Révisé encore le 26/12/2026 (E4.11)** : affectation des dépenses par **édition en place des cellules** (select/textarea sous la cellule — la sélection par cases, le lot et la modale individuelle sont supprimés), filtres CFI/eOTP/Source, encadré EN DÉBUT D'ONGLET, onglets « Dépenses » et « Affectation des dépenses » masqués sans dépense / sans rubrique. Tests : `test-v2-ventilation.R`. |
| **E5** ✅ | Rapport (Quarto/Typst) — **implémenté le 26/12/2026** (décisions **E5.1–E5.4** ci-dessous) : rapport global généré en Quarto/Typst depuis les tuiles/tableaux des onglets (`v2/rapport.R` + `v2/rapport_tableaux.R`, paquet **gt** validé — Quarto rejette les widgets reactable) ; bouton « Rapport PDF » dans la sidebar (downloadHandler, tout dans `tempdir()`). **E5.4** : bouton « Télécharger en PDF » dans la **modale de détail d'une dépense** (note utilisateur du 26/12/2026) — **impression navigateur** (décision utilisateur du 26/12/2026 : fenêtre dédiée + CSS de l'app, AUCUN passage serveur — RGPD), PAS de compilation serveur. **Révisé le 26/12/2026 (retours mise en page)** : **template pandoc personnalisé** (`v2/rapport/rapport-template.typ` — surtitre « Tableau de Bord Budgétaire » avec **logo TBB agrandi sur la même ligne** (reprise de la marque du bandeau — `logo.svg` canonique, centré verticalement via `grid align: horizon`), **en-tête centré et masqué sur la première page**, pied « x / XX », texte à gauche, bordures de tableaux ; TTF Open Sans 300 ajouté) ; **tuiles de la Synthèse en raw Typst** (`rapport_typst_tuiles` — chunk `knitr::asis_output`, `#v` d'air avant le premier groupe) ; en-têtes de colonnes **beige de l'app** (ex-pétrole) ; tableaux **pleine largeur** (`rapport_largeurs_defaut`) ; **tableau 1.2 sans ligne d'en-tête des colonnes + première colonne en gras** (`rapport_gt_2col`) ; **sommaire RETIRÉ** (demande utilisateur) ; marges réduites (0,75/0,9 in) ; titres de niveau 2 des premières sous-sections supprimés ; détail des dépenses : Description élargie (23 %), police 7,5 pt, **alignements à gauche** ; titre émis seulement s'il y a un nom de projet. **Autres retours du jour** : texte GLOBALE des graphes réduite (`base_size` 9, helper `taille_base_ggplot`) si >= 10 facettes (graphe annuel / ventilation) ; tableaux par année (`rapport_gt_annees`) en px(10) si >= 5 années. Détails techniques dans AGENTS.md (section v2 + pièges gt/Typst). Tests : `test-v2-rapport.R` (79 tests dont compilation bout en bout) ; validation visuelle avec les données réelles (PRINCESSE + dotation CEPED, 8 et 72 pages). |
| **E6** | **Revoir l'ensemble de l'aide** — étape FINALE du plan : harmoniser, affiner, rendre pédagogique (page Aide, tiroir contextuel, glossaire, fiches procédure — note utilisateur du 26/12/2026). |

Chaque étape est validée par les tests avant la suivante ; **promotion v06 seulement
en équivalence fonctionnelle** (v1 ↔ v2).

## Chantier transversal (déploiement, docs, infra)

| # | Point |
|---|-------|
| X1 | `.rsignore` pour le déploiement — **à revoir après la réorganisation** : le dépôt contient désormais `v1/` (stable), `v2/` (dev), `archives/` + docs/tests à la racine. Le déploiement analytics.huma-num.fr se fait par **sync git** (tout le dépôt est synchronisé, Shiny Server sert les sous-répertoires — pas de `.rsignore`). Le miroir Connect Cloud (rsconnect) cible **une seule app** (à définir : `v2/app.R` à la promotion) ; son `.rsignore` exclurait `archives/`, l'autre version, `exemples_donnees/`, `tests/`, les docs et `TBB_fiche_procedure.pdf`/`metadonnees_modele.xlsx` (récupérés depuis GitHub raw par la page Aide) |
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
4. **D — UX/UI (refonte bslib)** : voir la feuille de décisions **D.5** — socle
   **D.0** puis **E1** (core) → ~~**E2** (MAP)~~ et ~~**E3** (SIFAC)~~
   **annulées le 26/12/2026 — absorbées par la modale de détail d'une dépense
   (S10)** → **E4** (ventilation) → **E5** (rapport) → **E6** (aide, étape
   finale), chaque étape testée ;
   promotion **v06** seulement en équivalence fonctionnelle (v1 ↔ v2).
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
| D9 | Part consommée (A10/A31) | **Garde + alerte** — afficher « — » quand prévisionnel = 0 **et** alerter si une nature n'est pas prévisionnée. **Révisé le 26/12/2026 (S17)** : l'ALERTE est **supprimée** (fonction `alertes_natures_sans_previsionnel` et output `conso_annuelle_alerte` retirées) ; la GARDE reste (prévisionnel 0 et part « — » dans les tableaux). |
| D3 | Structure du fichier | **Option 1 seule** (tranché le 25/12/2026) — mono-lieu organisé (bannières + sommaire) ; **pas** d'extraction `R/*.R` : les archives `index_vNN.Rmd` doivent rester autoportantes (une Rmd seule ne suffirait plus à exécuter une ancienne version). Question performance tranchée au passage : aucune incidence (définitions parsées une fois au démarrage, ms ; exécution identique en mémoire) |
| D5 | Moteur de graphiques | **ggplot statique par défaut** (tranché le 25/12/2026) — plotly conservé seulement quand l'interactivité ajoute de la valeur ; info-bulles en € (concerne C6) |
| D7 | Saisie de la ventilation | **Filtrer + affectation par lot** (tranché le 25/12/2026) — filtre (année/nature/rubrique) pour réduire les inputs montés, affectation d'une rubrique à un lot ; Excel comme source de vérité (concerne C1) |
| D4 | Moteur de tableaux | **reactable + exports serveur avec ODS** (tranché le 25/12/2026) — question posée par l'utilisateur (complexité de recoder les exports ; enjeu LibreOffice de l'unité) tranchée par l'analyse : exports serveur plus simples/robustes que le client-side DT, ODS via `readODS` ; impression navigateur pour PDF (équivalent des boutons `pdf`/`print` actuels) ; dépendance ajoutée : `readODS` (concerne C5) |

### ✅ Pris le 26 décembre 2026 (onboarding v2)

| # | Décision | Choix retenu |
|---|----------|--------------|
| O1 | Import de fichiers harmonisé | **Mécanisme « chips » identique aux 4 sources** (né en E2 pour MAP) : sections numérotées de la sidebar (1 métadonnées → 2 MAP → 3 SIFAC → 4 ventilation), bouton « + Ajouter » (MAP/SIFAC, multi-fichiers — accumulation) ou « Charger » (métadonnées/ventilation, mono-fichier — remplacement à l'ajout), puce retirable par fichier avec statut ✔/✖, **liste d'erreurs par fichier** (fond rouge clair — le cramoisi était illisible sur le pétrole de la sidebar, constat onboarding). Un fichier invalide ne s'exclut que lui-même (C4 assoupli). Validation par source en fonctions pures `valider_*` → `list(ok, raison, donnees)` (stratégie E1) ; la lecture/vérification SIFAC (`cols_sifac_requises`, `lire_sifac`, `verifier_sifac`) est portée (pipeline de données branché — voir E3 🟢) |
| O2 | Onboarding | Carte **« Premiers pas »** sur l'Accueil (checklist ordonnée avec statut vivant), **tiroir d'aide réel** (aide contextuelle par page + glossaire enrichi), **pied de page supprimé** (info logiciel/GitHub reportée dans l'onglet Aide). **Modale de bienvenue annulée** à la demande de l'utilisateur (26/12/2026) : l'onboarding vit sur la page d'accueil |
| O3 | Surfaces d'aide | **Onglet « Aide » de la navbar = référence globale** (modèle de métadonnées XLSX + ODS **embarqués** dans `v2/www/`, attendus des fichiers MAP/SIFAC, mention logiciel) ; **tiroir = aide contextuelle par page + glossaire** |

### ✅ Pris le 26 décembre 2026 (colonnes auxiliaires des dépenses + sémantique SIFAC)

| # | Décision | Choix retenu |
|---|----------|--------------|
| S1 | Colonnes auxiliaires MAP (`ae`/`cp`/`bf`/`sr`) | `calcul_depenses_map()` conserve les **sommes brutes** des 4 composantes MAP (AE consommés / CP consommés / blocages de fond / soldes réservations), non corrigées par la simplification (`cp` ≠ `paye` et `bf` ≠ `bloque` après ; `sr` redondante avec `reserve` — jamais modifiée à ce jour — conservée par sécurité et symétrie). Conservées **en mémoire** (`depenses()`), **jamais affichées ni exportées** (exclues de `tbl_depenses` — `cols_tbl_depenses`) ; NA pour les sources non-MAP. **Implémenté + testé le 26/12/2026.** |
| S2 | Sémantique SIFAC (E3) | `Montant engagé HTR` ↔ **AE**, `Montant payé HTR` ↔ **CP** (cohérent avec la v1 : `engage = engagé − payé`, `reserve = bloque = 0` ; base hors taxes — il n'existe pas de variante TTC pour engagé/payé). Le pipeline v2 (E3) produira les auxiliaires `ae`/`cp` (sommes brutes, comme MAP) ; **`sr` = NA** (pas de réservation en SIFAC). Des engagements négatifs existent en SIFAC (20 flux/224 sur le jeu dotations) → la simplification s'y applique aussi. |
| S3 | `BLOCAGE DE FONDS` SIFAC | **Piste d'amélioration future — PAS E3** : la rubrique `Rubrique de la pièce = "BLOCAGE DE FONDS"` (10 lignes, chacune un flux isolé à `payé = 0`, total 1 057,79 € sur le jeu dotations) est l'équivalent fonctionnel du `Blocage de fond` MAP. E3 retient **`bf` = NA** (comportement v1 strict, `bloque = 0`) ; à réétudier si la réalité comptable l'exige (ferait diverger de la v1). |
| S4 | Migration **SIFAC+ (2027)** | L'université passera à **SIFAC+ en 2027** → **nouveaux formats d'export** à étudier pour adapter TBB (colonnes, structure des fichiers). À creuser avant 2027 ; revérifier la sémantique engagé/payé ↔ AE/CP (S2) sur les nouveaux formats. |

### ✅ Pris le 26 décembre 2026 (tableau intermédiaire et agrégats)

| # | Décision | Choix retenu |
|---|----------|--------------|
| S5 | Nature SIFAC | **Toute la source = « Fonctionnement »** (comportement v1, pas de nature fine — `Libellé Compte général` / `Domaine fonct.` écartés). |
| S6 | Dépenses multi-exercices | À l'agrégation par dépense/flux on retient **`min(année)`** (comme MAP/v1) ; dans les **tableaux détaillés/agrégés les exercices restent distingués** (PRINCESSE : une commande 2019/2020 éclate en deux lignes intermédiaires, re-fusionnée en 32 dépenses par `min`). SIFAC : année = `year(Date initiale de l'engagement)` **par ligne** (sans regarder les autres lignes du flux). |
| S7 | **Tableau intermédiaire** (`tableau_intermediaire`) | Granularité **`(id, année, nature, cfi, eotp)`**, **avant simplification** : agrège les lignes brutes des 4 sources, somme `reserve/engage/paye/bloque` + auxiliaires `ae/cp/bf/sr`, garde `description`+`notes` **rattachées au niveau dépense** (la description MAP est construite depuis la 1ʳᵉ ligne de chaque dépense — les champs varient dans un id). `cfi`/`eotp` sans valeur (MAP « - », SIFAC vide, **les 2 onglets métadonnées**) → **tiret cadratin « — »**. Métadonnées : nature RH = **« Personnel »**. |
| S8 | Deux agrégats dérivés | **Tableau DES DÉPENSES** (`depenses_depuis_intermediaire`, par `id` : `min(année)`, `mode(nature)` — **première en ordre alphabétique si égalité** —, 1ʳᵉ description/note, sommes numériques, **`montant` recalculé**, options `exclure_nulles`/`simplifier`) — **équivalent à `assembler_depenses()`** (vérifié : écart numérique nul sur dotations + PRINCESSE, avec et sans simplification ; **`depenses()` est branché sur ce chemin**, tests `test-v2-intermediaire.R`) ; et **tableau AGRÉGÉ par compte** (`tableau_agrege`, par `(année, nature, cfi, eotp)`, sommes numériques, `montant` recalculé, perd id/description/note — socle de la future vue « par CFI/eOTP/exercice/nature »). |
| S9 | Onglet « Vue annuelle » + tuile agrégée | L'onglet « Prévisionnel & Consommation annuelle » est renommé **« Vue annuelle »** (décision utilisateur du 26/12/2026 ; JS de nav et tiroir d'aide re-calés sur le nouveau titre). Une tuile **« Consommation par exercice, CFI et eOTP »** est ajoutée en fin de page (`tableau_conso_exercice_cfi_eotp`, depuis `tableau_agrege(tbl_inter())`) : la nature reste **colonne** (clé de l'agrégat — un CFI distinct par nature en général, d'où son absence du TITRE) ; colonnes Exercice / CFI / eOTP en **largeur réduite**. **Mises en forme IDENTIQUES au détail des dépenses (décision utilisateur du 26/12/2026)** : `tableau_conso_exercice_cfi_eotp` est une table **NUMÉRIQUE** (comme `tbl_depenses` — statuts / surbrillance / info-bulle calculés depuis les valeurs numériques), les montants sont **formatés par reactable** (`colFormat`, locale « fr » — « 1 234,56 € » ; décision du 26/12/2026 : les DONNÉES restent NUMÉRIQUES pour le tri et la détection des non-nuls / négatifs / zéros — `label_euro` seulement dans les renderers, tag statut Total et info-bulle AE/CP) ; colonne **« Total » en gras + tags de statut** (`statuts_colonne_total`) ; **surbrillance des composantes non nulles** (fond clair de leur couleur + gras — `Réservé` / `Engagé (non payé)` / `Payé` / `Bloqué`) ; **négatifs en rouge et zéros grisés** (`style_rouge_negatif(gris_si_nul = TRUE)` — rouge danger `#B24C59` synchronisé sur `couleurs_depenses$bloque`, gris `#9a938c`). Le **détail des dépenses** reçoit le même **rouge des négatifs** (`style_rouge_negatif`, quand la simplification est désactivée). Valeurs brutes AE/CP (auxiliaires **S1**) portées en colonnes **masquées** (numériques) et exposées en **info-bulle** sur « **Engagé (non payé)** » (`creer_cellule_survol_ae_cp` — « AE consommés : X € - CP consommés : Y € », signe moins, une seule ligne ; lignes non-MAP sans info-bulle). **AVANT simplification** — un texte sous le titre (classe `.note-explicative`, style du « Besoin d'aide ? » de la tuile Premiers pas) le précise ; l'option « Simplification AE » ne l'affecte PAS. Réactif partagé `tbl_inter()` (intermédiaire) consommé par `depenses()` et cette tuile. |

### ✅ Pris le 26 décembre 2026 (modale de détail d'une dépense)

| # | Décision | Choix retenu |
|---|----------|--------------|
| S10 | Détail des dépenses à la demande — **remplace les pages « Détails MAP » (E2) et « Détails SIFAC » (E3), ANNULÉES** | Au lieu d'un onglet par source, le **descriptif d'une dépense** du tableau « Détail des dépenses » devient un **lien cliquable** (`creer_cellule_lien_description`, remplace l'info-bulle au survol de `creer_cellule_description`) qui ouvre une **modale** (`showModal`, taille L, fermeture facile) construite par la fonction PURE `modale_depense()` depuis les mêmes réactifs que le tableau. Le clic envoie l'**identifiant** de la dépense (`Shiny.setInputValue('depense_clic', …, priorité event)` — chaque clic déclenche l'observateur, même pour la même dépense ; id échappé via `jsonlite::toJSON`). **Pas de `href`** : reactable passe par reactR, qui sérialise le `onclick` en `onClick` React où `return false` N'ANNULE PAS la navigation par défaut — un `<a>` sans href n'a aucune action par défaut (curseur pointeur via CSS `.description-lien`). Contenu COMPLET de la modale (décision du 26/12/2026) : ① en-tête (description + **badge source** déduit du préfixe d'id + identifiant) ; ② informations générales (nature, année, notes, **rubrique** de ventilation via `rubrique_depense()` — jointure id_depense → id_ventilation → rubrique) ; ③ montants — **Total en tag de statut** (`statut_depense()`, même rendu que la colonne « Total ») + composantes (`table_modale`, négatifs en rouge) ; ④ **auxiliaires MAP bruts** (`ae`/`cp`/`bf`/`sr` — leur **première exposition UI** ; S1 : jamais affichés ailleurs) ; ⑤ **répartition par compte** (`tbl_inter()` filtré, AVANT simplification — les reports d'engagement négatifs restent visibles) ; ⑥ **lignes brutes de la source** (MAP : **toutes les colonnes du fichier importé**, hors colonnes internes ajoutées par `nettoyer_map` — `cols_map_internes` ; SIFAC : **toutes les colonnes du fichier, du flux** — pipeline SIFAC branché, E3 ; métadonnées : feuilles `personnel` / `autres_depenses`). La modale est élargie à **90 % du viewport** (`.modal-dialog { max-width: 90vw }`) et les tables sont enveloppées dans un conteneur **défilant horizontalement** (`.modale-defile`, `overflow-x: auto`) — constat utilisateur du 26/12/2026 (le tableau des lignes brutes MAP débordait). Les tables de la modale sont en **HTML simple** (`table_modale`) — pas de reactable (vue statique ; un widget reactable injecté dans un `showModal` n'est pas garanti initialisé) ; `table_modale` coerce les colonnes **logiques** en numérique (colonnes vides lues comme logiques par readxl — sinon `label_euro` échoue ; bug latent des métadonnées corrigé aussi à la source dans `tableau_intermediaire`). Les colonnes masquées (nature, identifiant, notes) restent masquées dans le tableau et les exports fichiers. Onglets « Détails MAP »/« Détails SIFAC » **supprimés** (nav, `nav_dispo_calc`, JS `CLES`, tiroir d'aide). Tests : `test-v2-pages.R` (renderer, `rubrique_depense`, `modale_depense` par source + id inconnu → NULL + SIFAC/MAP colonnes, `table_modale` garde logique), `test-v2-donnees.R` (`nav_dispo_calc`, tiroir), `test-v2-intermediaire.R` (branche SIFAC, bug logique). **Mise en page COMPACTE (2ᵉ lot de retours utilisateur, 26/12/2026)** : onglet « Détail des dépenses » — ligne explicative « Cliquez sur la description d'une dépense… », **filtres globaux compacts** (exercice, nature, CFI, eOTP, statut, source, ventilation si fichier chargé — `filtres_depenses_ui` / `filtrer_tbl_depenses` / `ids_cfi_eotp`, output `$depenses_filtres` dédié au piège du remontage, table affichée + impression filtrées, exports fichiers complets), boutons d'export/impression compacts (icône d'impression sur « Imprimer »), lien Description sans souligné ; modale — **croix de fermeture** coin haut droit + bouton compact en pied (helper partagé `croix_fermer_modale()` — voir E4.9 ; `closebutton = FALSE` était un no-op), identifiant en note explicative, **première ligne de synthèse** (Total tag de statut + libellé du statut + nature + année + rubrique), **note de ventilation au style du champ Note, juste après** (`note_ventilation`), composantes en **mini-tuiles** (deux lignes sans/avec simplification si elle corrige des valeurs négatives), auxiliaires AE/CP sur une ligne, répartition par compte stylée « comme ailleurs » (Total tag par ligne + fonds colorés des composantes + colonnes AE/CP pour MAP/SIFAC), lignes brutes compactes (`.modale-brutes`, **ligne survolée surlignée** au survol, **colonnes riches en texte élargies** — min-width proportionnelle au contenu, plafonnée) avec les colonnes clés en premier (MAP : exercice / CFI / eOTP / composantes ; SIFAC : date d'engagement / centre fin. / élément d'OTP / montants HTR), titres de sous-sections au style des intertitres de la sidebar (`titre_section_modale`). Tests : `test-v2-pages.R` (filtres, ordre des colonnes, note de ventilation, deux lignes de tuiles). |
| S11 | Simplification de la navbar (2ᵉ lot de retours utilisateur, 26/12/2026) | Depuis la suppression des pages « Détails MAP » / « Détails SIFAC » (S10), « Synthèse » et « Vue annuelle » passent en **liens directs** (le menu « Vue d'ensemble » disparaît) et « Détail des dépenses » — seul item de son menu — passe en lien direct renommé « **Dépenses** ». Seul « Ventilation » reste en menu déroulant (entrée unique — E4, sous-items attendus au prochain chantier). Les trois entrées racine portent une icône (`house` / `chart-simple` / `euro-sign` — mêmes icônes que le tiroir d'aide contextuelle ; `nav_panel(icon = ...)`, argument nommé). JS de visibilité et de suivi d'onglet recalés sur les nouveaux titres (clé = TITRE de l'onglet ; tiroir d'aide contextuel : entrée « Dépenses »). Vérifié au navigateur : le DOM runtime porte `role="tab"` sur tous les onglets (ajouté par le mécanisme d'accessibilité de bslib/shiny — absent du HTML statique), la visibilité par fichiers chargés et le suivi d'onglet fonctionnent sur la nouvelle structure. Tests : `test-v2-socle.R` (structure de la navbar rendue), `test-v2-donnees.R` (aide contextuelle par onglet). |

### ✅ Pris le 26 décembre 2026 (ventilation budgétaire — E4)

| # | Décision | Choix retenu |
|---|----------|--------------|
| E4.1 | Édition de la configuration des rubriques | **Tableau reactable + modale formulaire** (ajout / édition — la sélection par cases et la suppression par sélection sont remplacées le même jour par des **boutons PAR LIGNE avec confirmation**, voir **E4.6**) — validation **BLOQUANTE** (`valider_rubrique` : identifiant obligatoire et **unique**, rubrique obligatoire ; en cas d'échec, notification et la modale reste ouverte). **Ni rhandsontable ni DataEditR** (la recommandation rhandsontable de D.5 est écartée au profit d'un formulaire guidé — plus simple, cohérent avec les modales S10). Édition **par indice** (`maj_ligne_config(…, index =)` — nécessaire pour éditer une ligne importée SANS identifiant ; le remplacement par identifiant NA ne matcherait aucune ligne). ~~Suppression d'une rubrique → les affectations qui y pointaient deviennent orphelines (E4.5)~~ **Révisé par E4.6** : les affectations deviennent **non ventilées** (notes conservées). |
| E4.2 | Affectation des dépenses | **État en mémoire** (`rv_vent` — reactivesValues : configuration + affectations, jamais sur le disque — règle absolue AGENTS.md) + ~~**sélection par cases à cocher** (reactable `selection = "multiple"`, indices 1-based) + barre **par lot** (« Appliquer à la sélection » / « Vider la sélection ») + modale **individuelle** par dépense (lien « Affecter » — `Shiny.setInputValue` priorité event, PAS de `href` — piège reactR ; rubrique + **note libre**)~~ **TOUT révisé par E4.11** (26/12/2026) : **édition EN PLACE des cellules** « Ventilation » / « Notes » (contrôle sous la cellule — select / textarea), ni sélection par cases ni lot ni modale. **Pas d'`input$` par ligne** (32+ lignes × N colonnes — innommable) : l'état reste clée par `id_depense`, une cellule = un envoi `{id, valeur}`. Les notes libres ne sont JAMAIS modifiées par une affectation de rubrique (et réciproquement). |
| E4.3 | Navigation | Le menu déroulant « Ventilation » porte **trois sous-pages** : « **Rubriques (configuration)** », « **Affectation des dépenses** », « **Consommation par rubrique** » (l'entrée unique « Ventilation budgétaire » du socle est remplacée). JS de visibilité (clé = TITRE) et tiroir d'aide contextuel re-calés sur les trois nouveaux titres. |
| E4.4 | Ré-import avec travail en mémoire | **Ré-initialisation + notification explicite** (« N affectations écrasées », via `compter_affectations_eccrasees`). ~~Pas de dialogue bloquant~~ **Révisé par E4.7** (26/12) : confirmation AVANT ré-import si une saisie en mémoire existe. Retrait de la puce → état vidé (+ notification si une saisie en mémoire existait). Le statut de la puce sidebar signale la saisie en mémoire (« exportez le fichier pour la conserver »). |
| E4.5 | Affectations **orphelines** | Deux cas : **A** = `id_depense` absent des dépenses chargées (fichier de dépenses non chargé ?) ; **B** = `id_ventilation` non vide absent de la configuration (rubrique supprimée). **JAMAIS supprimées automatiquement** : l'état est clée par `id_depense`, les affectations sont **rejouées automatiquement** quand le fichier manquant est chargé. Alerte sur la page d'affectation (uniquement quand des dépenses sont chargées — sinon tout serait en cas A) + modale de consultation. Suppression **uniquement** par « Tout supprimer » + confirmation. Les orphelines sont **incluses dans l'export** (le fichier reste complet pour les sessions suivantes). NB : la suppression d'une rubrique DEPUIS L'APP ne crée plus d'orphelines (voir E4.6) — le cas B ne subsiste que pour les fichiers importés avec des affectations pointant sur une rubrique absente. |
| E4.6 | Révision de la page « Rubriques (configuration) » (retours utilisateur, 26/12/2026) | **Boutons PAR LIGNE au lieu de la sélection** : colonne « Action » (`creer_cellule_actions_config` — crayon / corbeille, `tags$button` + `Shiny.setInputValue` priorité event PAS de `href` — piège reactR ; clé = **indice de ligne**, fiable pour les lignes importées sans identifiant, la table n'ayant ni tri ni recherche ni pagination). **Suppression AVEC CONFIRMATION** (`modale_confirmation_suppression_rubrique_ui` — annonce le nombre d'affectations concernées) : les affectations pointant sur la rubrique supprimée deviennent **non ventilées** (`desaffecter_rubriques` — `id_ventilation` vidé à NA, **notes libres CONSERVÉES**, lignes conservées ; garde : doublon subsistant dans la config → pas de désaffectation) — remplace « orphelines » d'E4.1 pour les suppressions depuis l'app (E4.5 inchangé pour les orphelines IMPORTÉES). **Renommage d'un identifiant → propagation aux affectations** (`renommer_rubrique` — les dépenses basculent sur le NOUVEL identifiant ; un renommage ne crée PAS d'orphelines ; compte annoncé dans la notification). **Modale formulaire refondue** : icône `folder` ; ~~croix de fermeture haut droite (`closebutton = FALSE`)~~ **révisé par E4.9** (helper partagé `croix_fermer_modale()` — `closebutton` est un no-op de `modalDialog`, aucune croix n'est rendue par défaut) ; **bulles d'aide** (`aide_tip` — identifiant : unicité + nom de code court ; groupe : regroupement « Consommation par rubrique » ; prévisionnel : comparaison au budget (texte révisé par E4.10 — point OU virgule décimal) — textes inspirés de l'onglet « Instructions » de la v1) ; **conversion snake_case À LA VOLÉE** (script délégué `input` — NFD sans accents, `[^a-z0-9]+` → `_`) ; **suggestions de groupes existants** (datalist HTML5 + association au champ via `shown.bs.modal` — `textInput` n'émet pas d'attribut `list` ; saisie libre possible) ; présentation **compacte** (texte à la taille `btn-sm`, labels semi-gras 600) et ~~largeur **680 px** via `:has()` scopé par contenu~~ **révisé par E4.8** (largeur par défaut 500 px — la règle intermédiaire supprimée ; le CSS app l'emporte sur Bootstrap pour `.modal-dialog` — piège consigné dans AGENTS.md). ~~**Alertes scindées** : « identifiants manquants » + « doublons » (lignes) restent sur la page Rubriques ; « budget non ventilé » + « sur-ventilation » **déplacées sur la page d'affectation** (`vent_aff_budget_alerte`)~~ **Révisé par E4.8** : les quatre alertes restent sur la page Rubriques (`vent_config_alertes`), « budget non ventilé » avec son explicatif en aide contextuelle. **Bug corrigé au passage** : le garde-fou de l'option « Tous » des filtres testait `names()` (libellés) au lieu des valeurs → doublons d'options `__tous__` (filtres des pages Dépenses et Affectation — `filtres_depenses_ui` / `filtres_affectation_ui`, assertions de comptage dans les tests). |
| E4.7 | Rechargement d'un fichier avec **CONFIRMATION** si une saisie en mémoire existe (révision du 26/12/2026 — révise E4.4, retours utilisateur) | Hook **`avant_ajout` OPTIONNEL** de la fabrique `creer_chips` (retourne FALSE = ajout DIFFÉRÉ) : `avant_ajout_ventilation` vérifie `rv_vent$saisie_locale` — si une saisie en mémoire existe, le fichier est mis **en attente** (`rv_vent$pending_ecrasement`) et la **modale de confirmation** s'affiche (`modale_confirmation_ecrasement_vent_ui` — annonce ce qui sera écrasé ; « Écraser et charger » rejoue l'ajout de la puce — remplacement mono-fichier —, « Annuler » purge l'attente ; la **croix** de la modale est câblée sur `input$vent_ecraser_annuler` via `onclick` — Annuler = purger + remettre le fileInput à neuf par le nonce). **SANS saisie en mémoire : chargement DIRECT** (rien à perdre). Un fichier **INVALIDE** remplace aussi l'état — la confirmation s'applique quand même (le message l'annonce). La confirmation ne dépend PAS du format du fichier (mono-fichier : remplacement). |
| E4.8 | Retours utilisateur du 26/12/2026 (lot 2) — encadré de sauvegarde + alertes + présentation du formulaire | **Encadré de rappel de sauvegarde** (`encadre_sauvegarde_ventilation_ui` — remplace l'ancienne barre d'export) : présent sur **deux pages** (Rubriques : `vent_sauvegarde_cfg` ; Affectation : `vent_sauvegarde_aff` — UNE instance par page, ids suffixés, downloadHandlers dédiés `vent_dl_xlsx_*`/`vent_dl_ods_*`) ; statut **info** (« la ventilation vit en MÉMOIRE pour cette session uniquement — exportez le fichier ») ou **warning** si une saisie en mémoire existe ; boutons **XLSX / ODS** (contrat deux feuilles — PAS de CSV). **Alerte « budget non ventilé » DE RETOUR sur la page Rubriques** (`vent_config_alertes` — `vent_aff_budget_alerte` supprimée) avec **aide contextuelle** (`aide_tip`) : « budget prévisionnel total, hors frais de gestion, moins la somme des prévisionnels des rubriques définies ici » (le calcul `non_ventile` était déjà conforme — FG exclue — seule la formulation changeait). **Présentation du formulaire rubrique** : largeur **par défaut 500 px** (la règle 680 px intermédiaire `:has()` est supprimée — le formulaire retombe au défaut Bootstrap, comme les confirmations) ; **inputs à 100 %** de la modale (surclasser le CSS shiny `.shiny-input-container` 300 px — spécificité supérieure) ; **texte du bouton d'ajout en BLANC** (le thème générait `#3D3935` depuis `fg` — forcer `--bs-btn-color` hover/active à `#ffffff`). |
| E4.9 | Croix de fermeture sur TOUTES les modales (retours utilisateur, 26/12/2026 — lot 3) | **Helper partagé `croix_fermer_modale(onclick = NULL)`** (`.modale-fermer-haut`, coin haut droit de `.modal-content`) ajouté aux **7 modales** (détail de dépense, formulaire rubrique, suppression rubrique, écrasement, affectation individuelle, consultation des orphelines, confirmation « Tout supprimer »). Constats : `shiny::modalDialog` (v1.16) **n'a pas de paramètre `closebutton`** (no-op) et ne rend **aucune croix par défaut** ; Bootstrap 5 rend `.modal-body` en `position: relative` — la croix en absolute s'y ancrerait **sous le titre** : parer avec `.modal-body:has(.modale-fermer-haut) { position: static; }` (mesuré : croix à 11 px du haut / 13 px de la droite). La croix de la modale d'écrasement vaut « Annuler » (pas de `data-bs-dismiss` seul — l'état « en attente » serait laissé sans nettoyage). |
| E4.10 | Champ « Prévisionnel » : virgule OU point décimal, deux décimales, unité € (retours utilisateur, 26/12/2026 — lot 4) | **Champ TEXTE** (`champ_previsionnel` — PAS de `numericInput` : un `<input type="number">` REFUSE la virgule dans certains navigateurs, « 150,50 » devient « 15050 » — corruption silencieuse). Grammaire acceptée : virgule OU point décimal, séparateurs de milliers (espaces) ignorés ; **`inputmode="decimal"`** (claviers mobiles) passé **par post-traitement du tag** (`textInput` refuse les `...`) ; unité « € » en suffixe Bootstrap (`.input-group` + `.input-group-text`) ; **normalisation client à la sortie du champ** (script délégué `focusout` dans le `<head>` — `toFixed(2)` ; saisie invalide NON reformatée — PAS sur l'événement `input`, qui corromprait « 1.234,56 ») ; **analyse tolérante serveur `lire_montant_saisi()`** (regex stricte ; champ vide → NA — colonne optionnelle ; saisie non vide non analysable → notification d'erreur **BLOQUANTE**, la modale reste ouverte) ; pré-remplissage à l'édition **sans arrondi** (`format(trim = TRUE, scientific = FALSE, nsmall = 2)`). |
| E4.11 | Refonte de la page « Affectation des dépenses » + visibilité nav (retours utilisateur, 26/12/2026 — lot 5 ; révise E4.2) | **ÉDITION EN PLACE des cellules** (remplace la sélection par cases + le lot + la modale individuelle) : les cellules « Ventilation » et « Notes » sont cliquables (`creer_cellule_edition_affectation` / `creer_cellule_edition_note` — spans `.cellule-edition` + attributs `data-*` SEULES ; note vide → tiret cadratin « — », cellule restant cliquable) ; le clic est géré par **DÉLÉGATION** (listener document dans le `<head>`) — PAS d'`onclick` inline (reactR sérialise onclick en onClick React ; la délégation ne dépend pas de `this`) ; le contrôle s'ouvre **JUSTE SOUS la cellule** (`.edition-cellule` absolute `top: 100 %` ; td en `position: relative` via `.cellule-edition-ouverte` + z-index — pas de reflow ; **révisé par S22** — ancrage FIXED à l'emplacement de la cellule cliquée, immobile au défilement) ; UN seul contrôle ouvert ; clic en dehors / Échap ferment (Échap sur la note = ANNULER) ; Entrée (sans Maj) ou blur valide la note (le clic sur une autre cellule enchaîne) ; envois `Shiny.setInputValue` priorité event (`vent_cellule_affectation` / `vent_cellule_note` — `{id, valeur|note}`) ; choix du select par message personnalisé `vent_rubriques_choix` (`choix_rubriques_vent` — `window.__ventRubriques` ; même mécanisme que `nav_visibilite` : premier envoi perdant sans risque) ; garde serveur rubrique inconnue (état périmé) → erreur BLOQUANTE ; `''` → NA ; `saisie_locale <- TRUE`, PAS de notification par édition. **Filtres révisés** (`filtres_affectation_ui(dep, inter)`) : RUBRIQUE supprimé, **CFI / eOTP / Source ajoutés** (CFI/eOTP via `ids_cfi_eotp(tbl_inter())` passé en `ids` ; source via `source_depense`) ; `filtrer_lignes_affectation(dep, annee, nature, source, ids, recherche)`. **Table** : SANS colonne de sélection ; « Ventilation » **PRÉCÈDE** « Notes ». **Encadré de sauvegarde EN DÉBUT D'ONGLET** (les deux pages — décision utilisateur) ; icône `download` sur XLSX/ODS (`file-spreadsheet` n'existe pas dans FontAwesome — avertissement console corrigé). **Nav** : « Affectation des dépenses » — clé JS DISTINCTE `affectation`, masquée sans rubrique définie (`rubriques_ok`) **ni dépense** (`depenses_ok` — ≥ 1 ligne dans `tbl_inter()`, critère stable avant options) ; **« Dépenses » masquée sans aucune dépense** (même critère — décision utilisateur du 26/12/2026 ; `nav_dispo_calc` gagne les paramètres `rubriques_ok` et `depenses_ok`). Tiroir d'aide + texte descriptif de la page réécrits. Tests : `test-v2-ventilation.R` (rendus `data-*`, observers, garde, filtres), `test-v2-donnees.R` (`nav_dispo_calc`). |
| — | Export du fichier de ventilation | Bouton **« Exporter la ventilation » DÉPLACÉ de la sidebar vers la page « Affectation des dépenses »** ; ~~format Excel ou ODS au choix~~ **révisé par E4.8** : encadré de sauvegarde sur DEUX pages (Rubriques + Affectation), format **Excel ou ODS au choix** (PAS de CSV — le contrat du fichier impose DEUX feuilles `configuration` / `ventilation`). Seules les lignes avec **affectation OU note** sont exportées (divergence ASSUMÉE de la v1, qui écrivait une ligne par dépense y compris vides — round-trip équivalent). Nomenclature **v1** : `ventilation_budgetaire_<slug>.<ext>` (pas de date — le fichier d'origine peut être remplacé à la ré-importation). Le rapport PDF reste en attente (E5). |
| — | Configuration : brute vs normalisée | L'**affichage/jointures** utilisent la configuration **normalisée** (`config_ventilation_etat()` — déduplication : une feuille importée avec des identifiants en double ne dupliquerait pas les dépenses dans les jointures) ; les **alertes** et le « non ventilé » utilisent la configuration **BRUTE** (`rv_vent$config` — comme la v1 : `previsionnel_non_ventile` inclut la somme des prévisionnels bruts, lignes sans identifiant comprises). |

### ✅ Pris le 26 décembre 2026 (refonte des tableaux — Synthèse / Vue annuelle)

| # | Décision | Choix retenu |
|---|----------|--------------|
| S12 | Tableaux « Vue annuelle » — **orientation non transposée** (retours utilisateur, 26/12/2026) | La carte « Prévisionnel » est renommée « **Prévisionnel annuel** ». `tableau_repartition` et `tableau_consommation_annuelle` ne sont **plus transposées** (helper `transposer_synthese` supprimé) : **une ligne par nature**, **une colonne par année** (années en ordre croissant — tri numérique des noms de colonnes après `pivot_wider`) et une colonne « **Total** » (somme des années) **en gras** (`colonnes_grasses` de `reactable_std`). Les indicateurs **Prévisionnel / Part consommée / Disponible sont retirés** du tableau de consommation annuelle (le prévisionnel par année a sa table ; la consommation par nature a sa tuile « Consommation du budget », S13). Montants **numériques** (décision du 26/12/2026 — tri numérique, `colFormat` côté rendu) ; **négatifs en rouge** dans la consommation annuelle (`style_rouge_negatif` — reports d'engagement). `tableau_consommation_annuelle(conso)` — le paramètre `rep` est **supprimé**. **Piège** : `pivot_wider` CONSERVE les autres colonnes comme identifiants — l'agrégation `group_by(nature, annee) |> summarise()` préalable est indispensable (sinon `rowSums` sommerait aussi `reserve`/`engage`/`paye`/`bloque`). Colonne « Exercice » de la tuile « Consommation par exercice, CFI et eOTP » élargie à **90 px** (70 px coupait l'intitulé — retour utilisateur du 26/12/2026). |
| S13 | Tuile « **Consommation du budget** » (page Synthèse) | Nouvelle tuile après « Composantes de la dépense » (mêmes gardes — métadonnées OU dépenses ; `output$tuile_conso_budget`) : tableau agrégé par **nature de dépense** (`tableau_conso_budget(dep, rep)`) + une ligne « **Total** » **en gras** (reactable n'ayant pas de style par ligne — le style est porté par toutes les colonnes et ferme sur les libellés, fixes au rendu). Colonnes « **Prévisionnel** » (somme de la feuille `repartition`), « **Consommé** » (somme des montants — `depenses()` applique déjà les options), « **Part consommée** » (Consommé / Prévisionnel) et « **Disponible** » (Prévisionnel − Consommé). **Négatifs en rouge** ; « Part consommée » **rouge au-delà de 100 %** + **barre horizontale en fond** dont la largeur est le pourcentage **borné à 0–100 %** (linear-gradient, teinte claire du feu tricolore de la sévérité — `creer_style_part_consommee` ; pourcentage rendu par `label_pourcent` via renderer, données numériques pour le tri et la barre). La Part du Total est le **ratio des totaux** (pas la somme des ratios). Modes partiels : nature sans prévisionnel → Prévisionnel 0 (sémantique **D9**) et Part « — » ; `rep` NULL → colonnes Prévisionnel / Part / Disponible **omises** ; sans dépenses → Consommé = 0. Tests : `test-v2-pages.R` (agrégat, modes partiels, A10, style de la barre), `test-v2-donnees.R` (`tableau_repartition`). |

### ✅ Pris le 26 décembre 2026 (lisibilité des graphiques + icône Synthèse)

| # | Décision | Choix retenu |
|---|----------|--------------|
| S14 | Lisibilité des graphes ggplot (retours utilisateur, 26/12/2026) | **Thème ggplot moderne `theme_gg_tbb`** (remplace `theme_classic` sur les DEUX graphes — demande utilisateur « un thème plus moderne ») : dérivé de `theme_minimal`, accordé à l'identité de l'app — police **Open Sans** (installée système — rendu PNG serveur ; même police que l'interface), **ni ticks ni grille mineure** (zéro chartjunk), bandeaux de facettes en **gras pétrole de marque** `#003d4c` sans fond, texte des axes adouci (gris chaud `#55514c`). **Grille claire** `grey90` (linewidth 0.4) sur **l'axe des valeurs seul** (y pour le graphe annuel, x pour le graphe ventilation en barres horizontales — l'axe catégoriel éteint explicitement). La **bordure blanche** des segments (limite bleu/vert) avait été envisagée puis **écartée** : l'échange de couleurs S16 (cyan/pétrole) rend la délimitation inutile. **Bandes de facettes du graphe de ventilation d'abord en VERTICAL** (angle 90° — défaut de `theme_minimal`, choix assumé au S14) — **révisé au S19** : horizontal + wrap (`label_wrap_gen`), car le vertical rognait les noms longs. Tests : assertions grille / thème / sans-bordure dans `test-v2-pages.R` / `test-v2-ventilation.R`. |
| S15 | Icône de la carte « Informations générales » (Synthèse) | `card_header(icon("circle-info"), ...)` — « i cerclé », même icône que la note de la tuile « Consommation du budget » (cohérence visuelle). |
| S16 | Couleurs des graphes écartées des composantes (retours utilisateur, 26/12/2026 — prolonge S14) | Dans `echelle_conso` (les DEUX graphes uniquement — `plot_conso_annuelle` et `plot_conso_ventilation`) : **engagé (non payé) → cyan `#66CCEE`** (l'ancien cyan du prévisionnel — « début du process », plus clair ; la limite avec le vert « payé » était difficile à distinguer avec le bleu) et **prévisionnel → pétrole de marque `#003d4c`** (cohérent avec le badge « Budget total » de la Synthèse, dont c'est la somme du prévisionnel). Le BLEU `#4477AA` **reste la couleur de la composante Engagé** ailleurs (tuiles « Composantes de la dépense », surbrillance des tableaux, tags de statut) ; `couleurs_depenses$previsionnel` (usage exclusif : les graphes) passe au pétrole. Tests : palette mise à jour dans `test-v2-donnees.R`. |
| S18 | Graphe annuel en **barres horizontales** + **légende en bas** (demande utilisateur, 26/12/2026 — harmonisation) | `plot_conso_annuelle` passe en barres HORIZONTALES (miroir de `plot_conso_ventilation`) : `aes(y = groupe, ...)`, `facet_grid(rows = vars(annee), switch = "y")` — un **bandeau par exercice** (deux barres « prévisionnel » / « consommé »), axe des valeurs en x (`scale_x_continuous(label = label_euro)` ; grille `grey90` en x, y éteint) ; la rotation 45° des libellés n'est plus nécessaire. **Hauteur DYNAMIQUE** : `uiOutput("conso_annuelle_plot_zone")` (renderUI — exercices = union des années `conso` + `repartition`, hauteur `130 + 55 * n` bornée 260–2400 ; même principe que le graphe ventilation). **Légende en BAS** dans `theme_gg_tbb` (les DEUX graphes — placée à droite, elle compressait la surface de tracé). Tiroir d'aide (Vue annuelle + Consommation par rubrique) et docs alignés. Tests : assertions grille x / légende dans `test-v2-pages.R` / `test-v2-ventilation.R`. |
| S19 | Bandeaux de facettes **HORIZONTAUX + wrap** (demande utilisateur, 26/12/2026 — révise le choix « vertical » de S14) | `strip.text.y.left = element_text(angle = 0)` dans `theme_gg_tbb` (les DEUX graphes) : le défaut `theme_minimal` (angle 90°) rendait les libellés difficilement lisibles et **rognait** les noms longs (constat rendu PNG — « …itériel informatique et co… »). Graphe ventilation : **wrap** des rubriques via `labeller = label_wrap_gen(22)` sur `facet_grid` (c'est l'argument `labeller` que la doc `facet_grid()` désigne pour ce mécanisme) — noms sur 1–3 lignes, colonne des bandeaux maîtrisée. **Hauteur** : les deux graphes adaptent leur hauteur au nombre de facettes — formule finale **`55 × n + 30`** (55 px par facette + 30 px de marge pour la légende ; décision utilisateur du 26/12/2026, ajustant la base 130 initiale et le 75 px intermédiaire de la ventilation) ; plafond de sécurité 2400 px. Les bandeaux wrapés (2 lignes pour les rubriques usuelles) tiennent dans 55 px/facette. Tests : assertions `strip.text.y.left$angle` + smoke test « nom long » dans `test-v2-pages.R` / `test-v2-ventilation.R`. |
| S20 | Tuiles Synthèse : icône à gauche + pile compacte ; espace insécable dans « Engagé (non payé) » (demande utilisateur, 26/12/2026) | (1) **Tuiles value box** (Budget + Composantes — `.vb-grille` / `.vb-grille-2`) : icône **alignée à gauche** (`.value-box-showcase { align-items: flex-start }` — bslib la centre par défaut) et **espacement vertical réduit** entre l'icône et le texte (`.value-box-area { justify-content: flex-start }` + marges resserrées — bslib poussait titre/valeur en bas de leur zone, d'où un grand espace vertical). (2) **Espace insécable** (U+00A0 — C2 A0) entre « (non » et « payé) » dans le libellé « Engagé (non payé) » (tuiles, en-têtes de colonnes, légendes) — remplacé **uniformément** dans `app_dev.R` + les 3 fichiers de tests (noms de colonnes Y COMPRIS, donc références cohérentes ; note en tête de `couleurs_depenses`). |
| S22 | Ancrage des contrôles d'édition en place de la page « Affectation des dépenses » (demandes utilisateur, 26/12/2026) | Le contrôle d'édition (`.edition-cellule`) est ajouté à `<body>` en `position: fixed` avec coordonnées de viewport calculées en JS (`afficher`) : il s'ouvre **À L'EMPLACEMENT de la cellule cliquée** et **ne bouge pas au défilement** (ni scroll horizontal de la table dans `.rt-table` — `overflow-x: auto`, qui rognerait tout contrôle ancré dans la cellule près du bord droit — ni scroll vertical de la page). Ancrages : **select des rubriques** — coin HAUT GAUCHE du contrôle sur le coin haut gauche de la cellule (le contrôle recouvre la cellule) ; **note** — sous le TEXTE cliquable (pas sous la cellule entière, qui peut être très haute : ligne mesurée à 428 px), bord DROIT aligné sur le bord droit de la cellule si près du bord droit de la fenêtre ; largeur bridée à l'espace disponible (min-width remis à 0, la liste déroulante native reste pleine largeur). Les anciennes ancres CSS (`top: 100 %` / `left: 0` dans le td, classes `.edition-droite` / `.edition-select`) sont supprimées. Textes de la page et du tiroir mis à jour (« À L'EMPLACEMENT de la cellule », « SOUS le texte »). |
| S23 | En-tête des contrôles d'édition : identifiant + croix/coche (demandes utilisateur, 26/12/2026) | Le contrôle porte un **en-tête** (`.edition-entete`) : rappel de l'**identifiant de la dépense** (le contrôle étant FIXED — il ne suit pas la cellule au défilement — l'identifiant confirme la cible ; ellipse + infobulle native), **croix** (`fa-xmark`, fermer sans enregistrer — select ET note) et **coche** (`fa-check`, enregistrer la note à la souris). Piège paré : le `blur` de la note **ne valide pas** quand le focus passe vers un bouton du contrôle (`e.relatedTarget` dans le wrap — sinon le blur enregistrerait avant que le clic n'arrive, la croix devenant inopérante). Helper JS `creerEntete(id, onFermer, onValider)` ; boutons de type button + `stopPropagation`. **Cibles de clic agrandies** à ~28×24 px (les icônes seules faisaient 17×15 px — viser la coche et toucher la croix = symptôme « la note n'est pas enregistrée » signalé par l'utilisateur, 26/12/2026) ; drapeau `envoye` — un seul envoi `vent_cellule_note` par ouverture. |
| S21 | Page « Consommation par rubrique » : deux tableaux en tuiles + icône Synthèse (demande utilisateur, 26/12/2026) | (1) **Suppression du point d'info** au-dessus du graphe (« non pertinent » — l'explication vit dans le tiroir d'aide, texte mis à jour). (2) L'ancienne table HTML de synthèse (dans la tuile du graphe — `tableau_consommation_ventilation` + `table_consommation_ventilation_html`, supprimés) est remplacée par **deux tableaux, chacun dans sa tuile** : « **Consommation du budget** » (`tableau_conso_budget_rubrique` — MÊME format que la tuile homonyme de la Synthèse : Prévisionnel / Consommé / Part consommée / Disponible + ligne « Total » en gras, négatifs en rouge, part > 100 % + barre `creer_style_part_consommee`) et « **Consommation annuelle** » (`tableau_conso_annuelle_rubrique` — MÊME format que le tableau homonyme de la Vue annuelle : une colonne par année + « Total » en gras, négatifs en rouge, PAS de ligne « Total »). **Seul le regroupement des lignes change** : rubriques groupées par GROUPE — squelette partagé `lignes_groupees_ventilation` (ligne d'en-tête par groupe avec les sommes du groupe, puis rubriques alphabétiques, « NON GROUPÉES », « Non ventilées » — même comportement que l'ancienne table / v1) ; montants NUMÉRIQUES + `reactable_std` (pas de pagination ni de recherche — le regroupement doit rester intact ; colonne technique `type_ligne` masquée via `colonnes_cachees`). Intitulés de groupe en **tan ASSOMBRIDI** `#8f6f56` (`creer_style_ligne_groupe` — le tan clair `#c9b3a1` des intertitres `.sidebar-section-titre` est conçu pour le pétrole (~6:1) et tombe à ~2:1 sur fond blanc ; même teinte assombrie pour ≥ 4,5:1). (3) **Icône de l'onglet Synthèse** : `house` → `gauge-high` (tableau de bord — FA 6.5.2 embarqué), navbar + tiroir d'aide (cohérence visuelle). Tests : `test-v2-ventilation.R` (fonctions pures + smoke UI + testServer). |
| S24 | Largeurs de colonnes du tableau « Consommation du budget » (ventilation) + font-size 14 px de la tuile homonyme (Synthèse) (demandes utilisateur, 26/12/2026) | (1) Page « Consommation par rubrique » : `colonnes_largeur` de `reactable_std` sur le tableau « Consommation du budget » — colonnes numériques réduites (Prévisionnel 105 / Consommé 100 / Part consommée 95 / Disponible 105 px) pour que la colonne des INTITULÉS (groupe/rubrique, largeur flexible) prenne l'espace restant (intitulés mesurés ~187 px contre ~118 avant). (2) Tuile « Consommation du budget » de la Synthèse : `font-size: 14px` sur les cellules ET en-têtes (`#tuile_conso_budget .rt-td, #tuile_conso_budget .rt-th`) — plus lisible que le défaut. |

### ✅ Pris le 26 décembre 2026 (suppression de l'alerte D9)

| # | Décision | Choix retenu |
|---|----------|--------------|
| S17 | Suppression de l'alerte « Natures de dépenses sans prévisionnel » (demande utilisateur, 26/12/2026 — révise D9) | L'alerte affichée au-dessus du tableau « Consommation annuelle » (page Vue annuelle) est **supprimée** : fonction pure `alertes_natures_sans_previsionnel`, output serveur `conso_annuelle_alerte`, `uiOutput` de la page, règle CSS `.page-conso-annuelle .alert` et item « Alerte : » du tiroir d'aide retirés ; test D9 supprimé. **La garde D9 RESTE** : une nature consommée sans prévisionnel affiche Prévisionnel 0 et Part « — » (tuile « Consommation du budget » et tableaux) — seule la bannière d'avertissement disparaît. |

### ✅ Pris le 26 décembre 2026 (rapport PDF v2 — E5)

| # | Décision | Choix retenu |
|---|----------|--------------|
| E5.1 | Moteur et tableaux du rapport PDF | **Quarto + Typst** (D11 — `quarto render --to typst` ; `--to pdf` force LaTeX, à ne pas utiliser). Tableaux en **gt** (paquet validé par l'utilisateur — Quarto rejette les widgets reactable). Titre = nom du projet, sous-titre « Rapport généré le \<date\> ». **Pas de filtres ni de recherche ; tableaux longs avec toutes les lignes.** Sections : Synthèse (tuiles budget + composantes, consommation du budget, informations générales) ; Vue annuelle (graphe, prévisionnel annuel, consommation annuelle, conso par exercice/CFI/eOTP) ; Ventilation budgétaire (graphe + 2 tableaux) ; **Détail des dépenses en SECTION PAYSAGE** (11 colonnes illisibles en portrait — bascule `#set page(width: 297mm, height: 210mm)` avant le titre, retour portrait après ; inset cellules réduit à 4 pt via `#set table(inset: 4pt)`). Polices : **Open Sans embarquée** (TTF 400/700/italique dans `v2/rapport/polices/`, `mainfont` YAML + `font-paths` — décision utilisateur) ; typographie française validée (label_euro, virgule décimale, U+200B pour les jetons longs). Données **sérialisées en code R** (`dput`) dans le .qmd — tout dans `tempdir()` de la session (règle absolue AGENTS.md). **Déclencheur** : ~~bouton « Rapport PDF » dans la sidebar~~ **lien « Rapport » (icône `file-pdf`) dans la NAVBAR** (révision utilisateur du jour : « une icône PDF avec intitulé rapport dans la navbar sera aussi efficace et plus accessible » — sidebar repliable souvent masquée) ; downloadHandler, tout dans `tempdir()`. |
| E5.2 | « Part consommée » dans le rapport | **Texte coloré simple** (réponse utilisateur) — pas de barre de progression comme dans l'app : valeur rendue en couleur feu tricolore (rouge au-delà de 100 %). |
| E5.3 | Colonnes Nature / Identifiant / Notes du détail des dépenses | **Rendues VISIBLES** dans le rapport (réponse utilisateur — masquées dans l'app et les exports fichiers) ; à supprimer plus tard si illisible. Textes NA/vide → « — » (`rapport_formater_textes`). |
| E5.4 | Bouton PDF dans la modale de détail d'une dépense | **Impression navigateur** (réponse utilisateur — « petit bouton » instantané, WYSIWYG, RGPD : aucun passage serveur) : bouton **« Imprimer »** dans le pied de la modale (`pied_modale_depense()` — libellé/icône alignés sur les autres boutons d'impression de l'app ; ~~« Télécharger en PDF »~~ renommé le jour même, décision utilisateur) → JS `imprimer_modale()` (fenêtre dédiée : clone `.modale-detail` + CSS de l'app, croix retirée, tables défilantes dépliées) → `window.print()` — **AUCUN format d'impression forcé** (révision utilisateur du jour : le `@page { size: A4 landscape }` initial est retiré — orientation/marges laissées au choix dans la fenêtre d'impression). PAS de compilation serveur (le rapport global reste un downloadHandler Quarto/Typst). |

### ✅ Pris le 26 décembre 2026 (restructuration de l'aide — chantier H)

**Principe éditorial** (demande utilisateur) : plus pédagogique/didactique sans noyer l'utilisateur — **onglet « Aide » = la référence** (détail), **tiroir « ? » = le contexte** (concis, propre à la page courante, renvois vers l'Aide), **sidebar = le point d'usage** (infobulles courtes), **« Premiers pas » = l'onboarding**. Public visé : **chercheurs porteurs de projet non comptables** — les termes techniques sont expliqués en place. Chaque notion vit **un seul endroit**, les autres renvoient (ancres). Les éléments de la sidebar ne sont expliqués que pour l'onboarding — pas de répétition dans les autres onglets.

| # | Décision | Choix retenu |
|---|----------|--------------|
| H1 | Structure de l'onglet « Aide » (`page_aide()`) | **Sections ancrées + sommaire** : `#aide-demarrage` (Premiers pas — les 4 fichiers, puces/statuts, fichier invalide isolé, mode partiel ; absorbe les explications détaillées de la sidebar), `#aide-fichiers` (cartes existantes métadonnées/MAP/SIFAC/ventilation — colonnes TOUJOURS générées depuis les constantes `cols_*`, source unique de vérité — + le tip « autres_depenses », voir H5), `#aide-pages` (**guide page par page** — une carte-bloc ancrée par page (`#aide-page-synthese` … `#aide-page-conso-rubrique`) ; absorbe le détail pédagogique jadis noyé dans le tiroir), `#aide-glossaire` (glossaire **complet** déplacé du tiroir : composantes — définitions fidèles à la page « Explications » de la v1 ; sources/fichiers ; sigles AE/CP, CFI, eOTP, PPE), `#aide-personnel` (voir H5), `#aide-options` (enrichie : reports d'engagement neutralisés ; les options pèsent sur tableaux/graphes/exports, jamais sur les fichiers sources), `#aide-exercices` (carte existante) + mention logiciel en pied. Intro « comment s'organise l'aide » + bandeau confidentialité conservés en tête. |
| H2 | Tiroir « ? » (`aide_contextuelle_page()` + `tiroir_aide`) | **Gabarit commun concis** : intro 1–2 phrases + 3–4 puces + pied « Pour en savoir plus → » (renvois `lien_aide(ancre, libelle)` vers les ancres de l'Aide — toutes les pages sauf « Aide »). La sémantique des composantes quitte le tiroir « Dépenses » (déplacée dans `#aide-glossaire`) ; note conditionnelle « Simplification MAP » conservée (`map_charge`). **Glossaire MINIMAL** en pied du tiroir (Total / Réservé / Engagé (non payé) / Payé / Bloqué — 5 entrées) + lien « Glossaire complet & aide par page → » ; l'ancien glossaire GLOBAL (3 groupes, répété sur toutes les pages) est déplacé dans l'onglet Aide (choix utilisateur : « version mini dans le tiroir »). Nettoyage : `aide_avenir()` supprimé (code mort — placeholders E1–E5 implémentés). |
| H3 | Mécanisme d'ancres | Helper JS **`tbb_aller_aide(ancre)`** dans le `<head>` : bascule sur l'onglet « Aide » par **TITRE** (ids bslib aléatoires — mécanisme existant) puis `scrollIntoView` vers l'ancre ; gère le cas « déjà sur l'onglet Aide » (scroll seul) ; `shown.bs.tab` + délai court. Consommé par : liens du tiroir, sommaire de la page Aide, lien « Premiers pas » (refactoré — cible `#aide-demarrage`). CSS `scroll-margin-top` sur `[id^='aide-']` (défilement dans `.tab-content`, `fillable = TRUE`). **Piège** : le CSS vit dans une chaîne R à guillemets doubles — guillemets SIMPLES dans les sélecteurs d'attribut (`[id^='aide-']`). |
| H4 | Sidebar | Infobulles `aide_tip()` **COURTES conservées** (aide au point d'usage) avec renvoi « Détails : onglet Aide » — le détail vit dans `#aide-demarrage` / `#aide-fichiers` et n'est **plus répété** dans le tiroir des autres onglets (choix utilisateur : « infobulles courtes conservées »). Micro-textes `chip-texte` inchangés. |
| H5 | Contenus métier ajoutés (demandes utilisateur, 26/12/2026) | **(1) Limites de l'import SIFAC** (encart `triangle-exclamation` sur la carte SIFAC) : réservations et blocages de fonds **non identifiés** (`reserve` = `bloque` = 0 ; un flux « BLOCAGE DE FONDS » existant est compté en « engagé non payé » — identifier les blocages : piste future, S3) ; **personnel non identifié** ; tout en nature « Fonctionnement » (S5) — choix **assumés** (comportement v1), à revoir avec la migration **SIFAC+ 2027** (S4). **(2) « Dépenses de personnel (ressources humaines) »** (section `#aide-personnel`) : suivi **manuel recommandé** dans la feuille `personnel` des métadonnées — prévu (`reserve`, ex. réservation de crédits pour salaires) vs **déjà payé** (`paye`) ; MAP n'inclut **pas la PPE** (provision pour pertes d'emploi) et **n'identifie pas les salariés**, SIFAC n'identifie pas le personnel → **ne pas utiliser les exports MAP/SIFAC** pour le personnel. **(3) Tip « autres_depenses »** (carte métadonnées) : y consigner les dépenses **prévues non encore engagées** auprès des services de gestion — saisies en `reserve`, elles **réervent des sommes retirées du disponible** ; à **retirer dès engagement effectif** (visible alors dans MAP/SIFAC) : le système **ne réconcilie pas** les lignes entre les sources — sinon **double comptage**. Renvois croisés (glossaire « Disponible » → tip ; SIFAC → personnel ; guide Dépenses → personnel). |
| H6 | Tests + documentation | `test-v2-donnees.R` : test « aide par onglet » réécrit (gabarit concis, renvois `tbb_aller_aide`, concision du tiroir Dépenses — sémantique AE/CP absente, `map_charge` inchangé) + 3 nouveaux tests (ancres + contenus de `page_aide()` ; glossaire minimal du tiroir — groupes du complet absents ; helper JS dans le `<head>` + liens sidebar/premiers pas). Test sidebar existant ajusté (« générée par l'application » — accord au féminin du nouveau texte). AGENTS.md : paragraphe « Aide globale » réécrit (même commit). |

### 🔜 À discuter avant le chantier concerné (recommandations maintenues)

| # | Décision | Recommandation | Chantier |
|---|----------|----------------|----------|
| D8 | Déploiement (`.rsignore`) | Oui (X1) — avant prochain déploiement | X |
| D11 | Redesign du rapport PDF | **FAIT au chantier E5 le 26/12/2026** : rapport v2 généré en **Quarto + Typst** (`v2/rapport.R` + `v2/rapport_tableaux.R`, paquet gt) — voir les décisions E5.1–E5.4. ⚠️ Reste à **vérifier la présence de quarto + typst sur le serveur de prod** (analytics.huma-num.fr) et le miroir Connect Cloud avant déploiement (le build local les utilise : quarto 1.12.2 + typst 0.15.1). Typographie française validée. | D / ultérieur |

### ✅ Mineurs / déjà traités

| # | Décision | Statut |
|---|----------|--------|
| D10 | Corrections `AGENTS.md` | **Fait** (commit `3cd6bbe`) |

## Suivi d'avancement

### Promotion v04 — ✅ 25/12/2026

Chantier B (B.0 → B.4) validé par l'utilisateur (test de l'app en dev avec les
deux jeux d'exemple). Promotion effectuée :

- `index.Rmd` (état v03, chantier A) → archivé en `index_v04.Rmd` ;
  `rapport.Rmd` → `rapport_v04.Rmd` ;
- `index_dev.Rmd` (chantiers B.0-B.4, 140 tests) → promu en `index.Rmd` ;
  `rapport_dev.Rmd` → promu en `rapport.Rmd` ;
- constante `rapport_gabarit` de `index.Rmd` rebranchée sur `"rapport.Rmd"` ;
- un nouveau couple `index_dev.Rmd` / `rapport_dev.Rmd` (recopié des versions
  promues, `rapport_gabarit` rebranché sur `"rapport_dev.Rmd"`) ouvre le
  chantier C (performance).

### Promotion v03 — ✅ 25/12/2026

Chantier A (A.1 + A.2) validé par l'utilisateur (test de l'app en dev avec les
deux jeux d'exemple). Promotion effectuée :

- `index.Rmd` → archivé en `index_v03.Rmd` ; `rapport.Rmd` → `rapport_v03.Rmd` ;
- `index_dev.Rmd` → promu en `index.Rmd` ; `rapport_dev.Rmd` → promu en
  `rapport.Rmd` ;
- constante `rapport_gabarit` de `index.Rmd` rebranchée sur `"rapport.Rmd"` ;
- un nouveau couple `index_dev.Rmd` / `rapport_dev.Rmd` (recopié des versions
  promues, `rapport_gabarit` rebranché sur `"rapport_dev.Rmd")` ouvre le
  chantier B.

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

### Chantier A.2 — ✅ terminé le 25/12/2026 (A11 et A16 reportés)

Corrigés dans `index_dev.Rmd`, validés avec **les deux jeux d'exemple**
(PRINCESSE ; `dotation_ceped/` : 2 fichiers MAP chargés ensemble + SIFAC +
métadonnées + ventilation) :

- **A7** : `lecture_map` protège `read_excel` par `tryCatch` (fichier corrompu /
  non Excel → `NULL`) ; `depenses_map_non_nettoyees` et
  `depenses_sifac_non_nettoyees` ignorent les fichiers illisibles au lieu de
  laisser `bind_rows()` échouer (A9 partiel — la fusion du double parsing est
  reportée au chantier C4).
- **A8** : la ligne de totaux des exports MAP est **détectée** (premières rows
  sans `Exercice`) au lieu d'être retirée aveuglément par `slice(-1)`.
  **A32 répondue** : la 1re ligne n'est pas un en-tête dupliqué mais une ligne
  de **totaux** (sommes par colonnes — vérifié sur PRINCESSE et les 2 fichiers
  MAP dotation : 688→687 et 61→60 lignes). Si le format d'export changeait,
  aucune ligne de données ne serait perdue.
- **A10** (décision D9) : helper `div_protegee()` (NA si dénominateur nul ou
  absent) + `label_pourcent()` NA-safe (« — ») ; garde dans
  `proportion_consomme` ; « Part consommée » des tableaux annuel et
  ventilation → « — » ; **alerte** (encadré orange, page « Consommation par
  année ») pour les natures avec consommation mais sans prévisionnel
  (`alertes_natures_sans_previsionnel`). Validé : PRINCESSE et dotation
  (« Investissement » non prévisionné → « — » + alerte). Le ratio « frais de
  gestion » est aussi protégé (`div_protegee`).
- **A12** : reactive `ids_depenses_dupliques` + alerte rouge dans la sidebar.
  Validé sur données réelles : les ids MAP sont regroupés par n° et les ids
  SIFAC par n° de flux à l'import → **0 doublon** (y compris avec les 2
  fichiers MAP dotation chargés ensemble : les 2 commandes communes sont
  fusionnées) ; l'alerte ne se déclencherait que sur des ids utilisateur
  (personnel `rh_`, autres dépenses `dep_`) saisis en double.
- **A13** : `import_config_ventilation` retourne toujours un tableau (garde
  `NULL` supprimée — redondante avec le cas « pas de fichier de ventilation »,
  qui retournait déjà `tbl_vide`).
- **A14** : appel unique à `saisie_config_ventilation()` dans
  `previsionnel_non_ventile` ; **alerte** si le budget non ventilé devient
  négatif (ventilation > budget) ; `<p>` non fermé corrigé.
- **A15** : limite de l'heuristique `recoder_dates_excel` documentée (colonne
  mélangeant numéros de série et timestamps POSIX mal convertie).
- **A17** : messages distincts dans la sidebar pour MAP et SIFAC : « fichier
  illisible » vs « colonne(s) manquante(s) » (un fichier illisible était
  auparavant présenté de façon trompeuse comme « colonnes manquantes »).

Reportés (motifs) :

- **A11** (échappement HTML) : nécessite un passage dédié — échapper au niveau
  des données provoquerait un double échappement dans le PDF (kable) et
  casserait les marqueurs `<strong>` volontaires du tableau de ventilation ;
  risque limité (outil interne, contenus saisis par les utilisateurs).
- **A16** (`extract()` sur « Résa : Texte ») : à reprendre avec un mécanisme
  d'alerte utilisateur (la fonction pure n'a pas de canal de retour).

Tests : 45 chunks R parsés sans erreur ; fonctions réelles
(`lecture_map`, `calcul_depenses_map`, `lecture_sifac`,
`calcul_depenses_sifac`, `lecture_metadonnees`, `lecture_repartition`,
`lecture_personnel`, `lecture_autres_depenses`) exécutées sur les deux jeux
(PRINCESSE : 32 dépenses MAP, 0 doublon d'ids ; dotation : 477 dépenses —
17 autres dépenses, 236 MAP, 224 SIFAC, 0 doublon d'ids).

### Chantier B.0 — ✅ terminé le 25/12/2026 (filet de sécurité testthat)

Suite `testthat` de caractérisation des **fonctions pures** (décision D2) :
`Rscript tests/testthat.R` → **120 tests, 0 échec, 0 warning, 0 skip**.

- Harnais (`tests/testthat/helper-app.R`) : extraction des chunks R de
  `index_dev.Rmd` (à défaut `index.Rmd`) et évaluation séquentielle sans
  session Shiny (les chunks UI échouent silencieusement) ; l'environnement
  résultant est attaché sous le nom `tbb_app`. Les chunks `results='asis'` de la
  page Aide (qui catent les listes de colonnes) ont leur sortie capturée.
- Fichiers de tests : `test-formatage.R` (labelers euro/pourcent,
  `div_protegee`), `test-dates.R` (`recoder_dates_excel`, `format_date_fr`),
  `test-metadonnees.R` (`transformer_metas` + réel dotation),
  `test-description.R` (`description_dplt`, `description_cmde`, `notes_map`,
  `resume_champ`, `NA_to_tiret`, `map_verif_existance_commande`,
  `noms_ventilation`), `test-lecture_map.R` (NULL/corrompu/colonnes, totaux,
  ids, réel PRINCESSE), `test-calcul_depenses_map.R` (regroupements, ids,
  2 fichiers MAP dotation), `test-sifac.R` (lecture, regroupement par flux,
  réel dotation), `test-simplification.R` (cas manuels + invariant montant
  + réel dotation).
- Les tests utilisant `exemples_donnees/` (ignoré par git) se
  sautent proprement (`skip_if_not`) si les jeux sont absents.
- **A35 découvert et corrigé** : dans `calcul_depenses_map`, l'expression
  `description = "Dépenses ", annee, " non identifiées de " %p% nature` était
  invalide (arguments non nommés ignorés par `mutate`) → description tronquée
  à « Dépenses » (1 dépense réelle concernée dans le MAP dotation f1).
  Corrigé par `paste0("Dépenses ", annee, " non identifiées de ", nature)` ;
  test de caractérisation associé.
- **Logique de simplification extraite** (prérequis B.0 pour A33) : bloc
  verbatim du reactive `depenses()` → fonction pure `simplifier_depenses()`.
  Équivalence ancienne/nouvelle logique vérifiée sur les 3 jeux MAP réels
  (dotation f1 : 213 dépenses dont 51 engagements négatifs ; f2 ; PRINCESSE).
  La copie scalaire de la page « Détails MAP » sera unifiée en B.1 (A33).
- **Dépendance lubridate fragilisée (pour B.2)** : `calcul_depenses_sifac`
  appelle `year()` sans qualification ; lubridate n'est attaché que
  transitivement (via `tidyverse`) et `manifest.json` n'épingle ni l'un ni
  l'autre → ajouter `library(lubridate)` explicite (ou qualifier
  `lubridate::year()`) en B.2. **✅ corrigé pendant le chantier C** :
  `lubridate::year()` qualifié (seul appel lubridate non qualifié du
  fichier, vérifié par recherche) ; suite testthat verte.
- `total_*` et `proportion_consomme` sont des **reactives** (dépendances
  `input$`/autres reactives) : non testables hors session Shiny ; couverture
  indirecte via le pipeline `depenses()` et à reprendre en B.4 (graphe
  réactif) le cas échéant.
- Documentation mise à jour dans le même commit : page **Aide** de
  `index_dev.Rmd` (note sur le retrait automatique des lignes de totaux MAP ;
  nouvelle section « Alertes et messages du tableau de bord » couvrant A1/A10
  (« — », alerte orange natures sans prévisionnel), A12 (ids en double), A14
  (ventilation > budget), A17 (fichier illisible vs colonnes manquantes)) ;
  `AGENTS.md` (structure du dépôt : `tests/`).

### Chantier B.1 — ✅ terminé le 25/12/2026 (code mort et duplications)

Dans `index_dev.Rmd`, sans perte fonctionnelle (45 chunks parsés, suite
testthat **120 tests toujours au vert**, équivalences vérifiées) :

- **A18** : bloc `export_ventilation` dupliqué supprimé (la seconde définition
  primait) ; la définition retenue reste dans le chunk du bouton « Exporter
  ventilation », avec commentaire de renvoi.
- **A19** : `shinyjs` retiré (`library(shinyjs)` + `useShinyjs(rmd = TRUE)`) —
  aucune fonction shinyjs n'était appelée (vérifié : pas d'appels `hide`/`show`/
  `toggle`/etc., même sans préfixe). À réintroduire si la confirmation de
  réinitialisation (chantier D) est implémentée.
- **A29** : `cols_map_num_optionnelles` (constante vide — colonnes « Liquidé EJ »
  planifiées mais jamais activées) supprimée, avec sa concaténation dans
  `cols_map_optionnelles_toutes` et sa boucle de peuplement no-op dans
  `lecture_map`.
- **A4** : déjà corrigé en A.1 (`c("a", "b")` → `c("")`) — vérifié absence.
- **A33** : logique de simplification unifiée — la copie **scalaire** de la page
  « Détails MAP » (`case_when` sur scalaires, dans la boucle d'affichage) appelle
  désormais `simplifier_depenses()` (extraite en B.0), comme le reactive
  `depenses()`. Équivalence vérifiée sur 200 cas aléatoires (0 divergence de
  valeur ; seules différences de type integer/double dans la simulation base-R,
  sans impact : `case_when` promut en double dans les deux versions, et le
  pipeline `depenses()` produit des colonnes doubles).
- **Slug de nom de fichier** : helper `slug_projet()` extrait (logique commune à
  `nom_rapport` et `nom_export_ventilation` : `stri_trans_general` → `make.names`
  → points en `_`).
- **`datatable_std()`** : options identiques des 5 tableaux centralisées
  (scrollX/scrollY/autowidth, `pageLength = 100000`, `dom = 'Bfrtip'`, boutons
  csv/excel/pdf/print, `extensions = 'Buttons'`) ; les mises en forme
  spécifiques (`formatRound`/`formatStyle`) restent par appelant.
- **`value_box_std()`** : 6 boîtes de valeur (budget total hors frais de gestion,
  réservé, engagé, payé, bloqué, disponible) centralisées ; la boîte
  « Consommation du budget » (logique de couleur/proportion custom) reste inline.
  Le tiret de repli « - » est **inchangé** (respect du « sans perte
  fonctionnelle ») — l'harmonisation vers « — » est notée pour le chantier D.

Notes pour la suite :

- `pageLength = 100000` (toutes les lignes d'un coup) est un hotspot de
  performance → chantier C (pagination/serveur).
- Le tiret des value boxes (« - » vs « — » du reste de l'app) → chantier D.

### Chantier B.2 — ✅ terminé le 25/12/2026 (cohérence)

Dans `index_dev.Rmd`, sans perte fonctionnelle (45 chunks parsés, suite
testthat **140 tests au vert** — 20 nouveaux tests de caractérisation des
helpers B.1/B.2, `test-helpers.R`) :

- **Pipes** : les 5 derniers `%>%` convertis en `|>` (0 restant) ; décision
  sur `%p%`/`%add%` : **conservés** (36 usages idiomatiques en UI) mais
  redéfinis **en un seul lieu** (chunk setup, à côté de `%||%`) — avant, `%p%`
  était défini au milieu des helpers MAP et `%add%` localement dans un
  renderUI.
- **A23** : `simplication_ae` → `simplification_ae` (inputId + 2 lectures).
- **A24** : les 4 lectures de `materialSwitch` uniformisées sur `isTRUE()`
  (au lieu de `== "TRUE"` qui ne fonctionnait que par coercition ; `isTRUE`
  est en plus sûr si l'input vaut NULL).
- **A21** : les indices de colonnes positionnels des `formatRound`/`formatStyle`
  (5 tableaux) remplacés par des **noms de colonnes** ; correspondances vérifiées
  empiriquement sur données réelles (dotation) puis validées sur de vrais objets
  `datatable()` (DT lève une erreur si un nom ne correspond pas).
- **Couleurs centralisées** : `echelle_conso` (échelle des 5 niveaux des
  graphiques de consommation) + `couleurs_tbb` (couleurs sémantiques des value
  boxes et de la boîte « Consommation du budget ») dans le setup ; plus aucun
  hex codé en dur ailleurs.
- **Offsets `skip` centralisés** : `skip_feuille_metadonnees` /
  `skip_feuille_repartition` / `skip_feuille_personnel` /
  `skip_feuille_autres_depenses` (2/2/6/7) — point fragile documenté AGENTS.md.
- **`pageLength`** : déjà centralisé en B.1 via `datatable_std()`.
- **Labelers (A25/A6)** : vérifiés unifiés — `scales::percent` et
  `label_dollar` n'apparaissent plus que dans `label_pourcent` /
  `label_euro_base` / `label_euro_bis` ; aucun formatage euro/pourcentage brut
  résiduel.
- **Nommage mi-français/mi-anglais** : reporté — le vocabulaire est déjà
  français et établi (`lecture_*`, `calcul_*`, `description_*`) ; un renommage
  de fonctions establishlies n'apporte rien de fonctionnel et alourdit le diff.

Documentation mise à jour dans le même commit : `AGENTS.md` (conventions
materialSwitch → `isTRUE()` ; pièges connus : `export_ventilation` dupliqué et
`simplication_ae` marqués corrigés).

### Chantier B.3 — ✅ terminé le 25/12/2026 (option 1 : mono-lieu organisé)

Décision **D3 tranchée avec l'utilisateur : option 1 seule** (voir section
Décisions). Motifs : simplicité du workflow d'archivage (les archives
`index_vNN.Rmd` restent des snapshots autoportants, exécutables en les
ouvrant) et testabilité déjà couverte par le harnais B.0 sans extraction.
Question performance posée par l'utilisateur et tranchée : **aucune incidence**
(définitions de fonctions parsées une fois au démarrage — millisecondes devant
le chargement des paquets ; exécution identique en mémoire, closure ;
déploiement rsconnect équivalent). L'extraction `R/*.R` (option 2) resterait
plus évolutive mais imposerait des **tags git** à la place des archives
fichier — écarté pour l'instant.

Travail effectué dans `index_dev.Rmd` — **strictement en commentaires**
(diff vérifié : aucune ligne de code modifiée) :

- **Sommaire en tête** du chunk setup : carte du fichier listant les zones de
  code R et leur contenu, plus rappel que les pages sont définies par les
  en-têtes markdown flexdashboard.
- **Bannières normalisées** (14) : style unique « `# Titre` + tirets jusqu'à
  la 80e colonne » ; le `##` isolé (« Consommation MAP par eOPT & CFI »)
  harmonisé en `#`.
- **Bannières ajoutées** aux deux zones sans : « Helpers de formatage et
  d'affichage » et « Dates » (dans le setup).
- Les sous-commentaires indentés à l'intérieur des fonctions (ex. « masquer
  les dépenses nulles ») ne sont pas des bannières : laissés tels quels.

Vérifications : 45 chunks parsés, suite testthat **140 tests au vert**,
encodage UTF-8 et fin de ligne vérifiés après réécriture du fichier.

### Chantier B.4 — ✅ terminé le 25/12/2026 (graphe réactif)

**Fait — découplage notes/graphique de la ventilation (C1/B.4)** :

- Nouveau reactive `ventilation_mapping()` : copie **fidèle** de `ventilation()`
  sans la colonne `notes`, en lecture seule des selectInputs
  `ventilation_*` (pas des `notes_ventilation_*`).
- `depenses_ventilees()` (chaîne aval : `consommation_ventilation` →
  `plot_conso_ventilation` / `tableau_consommation_ventilation`) dépend
  désormais de `ventilation_mapping()` : **la saisie d'une note libre ne
  recalcule plus le graphique ni le tableau de consommation par rubrique**.
- `ventilation()` (avec notes) est inchangé et reste utilisé par ses deux
  seuls consommateurs légitimes : l'export ventilation et le tableau
  « Détail des Dépenses » (qui affichent les notes).
- Équivalence vérifiée par simulation (corps des deux reactives extraits du
  source, dépendances simulées) : `ventilation_mapping()` ≡
  `ventilation() |> select(id_depense, id_ventilation)` dans les deux
  scénarios — saisie normale et fallback import (tous les champs vides).
- La duplication mapping/ventilation est documentée dans le code ; fusion
  prévue à la reprise C1/D7 de la page « Ventilation des dépenses ».

**Reporté avec motifs — regroupement des reactives `total_*`** : bénéfice
négligeable (`depenses()` est déjà un nœud partagé caché ; les 6 reactives
`total_*` ne font que des sommes triviales — l'invalidation en cascade est
déjà minimale) contre ~20 points d'appel touchés (value boxes, paramètres du
rapport PDF, boîte « Consommation du budget ») — risque réel, gain nul. La
« chaîne d'invalidation plus courte » visée par l'audit n'apporte pas de gain
mesurable.

**Partiel — gestion d'erreurs** :

- `tryCatch` déjà cohérent dans les 6 fonctions `lecture_*` (vérifié).
- Message sidebar du fichier de **métadonnées** amélioré (B.4) : « incorrect
  ou illisible », feuilles problématiques nommées, renvoi vers le modèle
  Excel avec les colonnes attendues par feuille et le rappel des en-têtes /
  lignes de saut (offsets `skip`). Puce correspondante ajoutée à la page Aide
  (même commit).
- **Reporté — détail par colonne** pour les métadonnées : les `lecture_*`
  retournent `NULL` en cas d'échec, sans canal de retour de la raison
  (feuille absente vs colonnes manquantes vs fichier corrompu). Le signaler
  imposerait de changer leur type de retour (ripple sur tous les appelants)
  ou un état mutable par session — même contrainte que **A16** (reporté). À
  reprendre avec un mécanisme d'alerte dédié si le besoin se confirme.

Vérifications : 45 chunks parsés, suite testthat **140 tests au vert**,
équivalence ventilation simulée (2 scénarios).

### Chantier C — en cours (performance)

#### C2 Page Détails MAP (boucle par dépense) — ✅ traité le 25/12/2026

Profilage d'abord (le conseil de l'audit) : **27,569 s par rendu** sur le pire
cas (dotation f1, 213 dépenses), dont **~19 s pour `calcul_consommation_map()`
appelé par dépense** (~90 ms chacun — le vrai hotspot, bien plus que les
`kable`), 0,65 s pour les filtres O(n²), le reste en construction HTML.

Corrections (sortie **strictement identique**, voir vérifications) :

- **Pré-calcul de la consommation** pour toutes les dépenses en un seul
  pipeline groupé par `(id, eOTP, CFI, nature, exercice)` — la partition par
  id donne le même résultat que le calcul par dépense (mêmes sommes par
  cellule) ; `label_euro` appliqué une fois pour toute la table.
- **`split()` une seule fois** de `details`, `dep` et de la consommation
  pré-calculée (fin des filtres O(n²) et des ~90 ms × n).
- **Construction du HTML par liste** puis jointure `paste(collapse = " ")` —
  reproduit exactement la concaténation de `HTML(vecteur)` dans le pipeline
  Shiny (`processDeps` → `tagify` → `doRenderTags` insert un « » entre les
  éléments ; vérifié via le pipeline réel, y compris l'élément initial `""`
  qui produisait l'espace de tête).
- Les `kable`/`kable_styling` par dépense sont **conservés** : leur sortie
  (formatage numérique par colonne, NA, échappement) est difficile à
  reproduire au bit près — le coût restant (~2 s) relève du « détails à la
  demande » (modale), reporté au chantier D (changement visible).
- Les autres `rowwise()`/boucles de `calcul_depenses_map()` (tables
  agrégées) et la logique `statut`/`simplification` sont inchangés.

**Résultat : 27,569 s → 4,033 s (×7)**, sortie identique.

Vérifications : identité **octet par octet** de la sortie finale (via le
pipeline `tagify` → `doRenderTags`) sur 12 scénarios = 3 jeux réels
(dotation f1, PRINCESSE, fusion dotation) × 2 options (dépenses nulles,
simplification AE) — tout identique (jusqu'à 2,1 Mo de HTML) ; 45 chunks
parsés ; suite testthat 140 tests au vert.

#### C3 Parsing MAP (vectorisation) — ✅ traité le 25/12/2026

`lecture_map()` : le `rowwise()` qui rescanne toute la table par ligne via
`map_trouver_mission_depuis_commande()` / `map_verif_existance_commande()`
(O(n²)) est remplacé par deux tables de correspondance construites une seule
fois (`vapply` sur les numéros de commande distincts à résoudre), appliquées
vectoriellement dans `mutate()`. **Exactitude garantie par construction** :
mêmes fonctions appelées une fois par numéro distinct, mêmes conditions (la
propagation des NA dans `ifelse` est inchangée). Les deux helpers restent
tels quels (caractérisés par `tests/testthat/test-description.R`).

Les autres `rowwise()` de `calcul_depenses_map()` sont conservés : ils
portent sur des tables **agrégées** (une ligne par mission/commande après
`summarise`) et appellent des fonctions scalaires — pas de rescan, hors
hotspot.

Équivalence vérifiée : ancien code (git HEAD) vs nouveau sur les 3 fichiers
MAP réels + fusion dotation (identiques), et cas limites synthétiques (NA
dans `Blocage : Texte`, commande inexistante, résolutions multiples —
identiques). Gain mesuré : `lecture_map()` 0,273 s → 0,205 s sur 687 lignes
(le coût restant étant dominé par `readxl`, cf. C4).

#### C4 Double parsing MAP/SIFAC — ✅ traité le 25/12/2026

`lecture_map` scindé en `lire_map` (lecture Excel protégée) + `nettoyer_map`
(colonnes requises, ligne de totaux, dates, colonnes optionnelles, extrait
missions, bloc C3) ; `lecture_sifac` scindé en `lire_sifac` +
`verifier_sifac`. Les deux restent des **wrappers à signature inchangée**
(tests et AGENTS.md inchangés sur ce point).

Nouveaux reactives partagés `lectures_map()` / `lectures_sifac()` : liste
brune un élément par fichier (NULL si illisible), en mémoire de session —
**aucune persistance** (règle absolue). `depenses_map_brutes` dérive via
`nettoyer_map`, `depenses_map_non_nettoyees` via `Filter(Negate(is.null))` ;
idem SIFAC. Chaque fichier Excel n'est plus parsé que **une fois** quand les
deux usages sont sollicités (cas courant : diagnostics sidebar + chaîne de
calcul).

Équivalence vérifiée par simulation des anciennes vs nouvelles logiques
reactives, 5 scénarios MAP (fichier valide, 2 fichiers dotation, valide +
corrompu, valide + sans colonnes, 2 corrompus) + SIFAC (y compris fichier
corrompu) : tous identiques, sémantique NULL préservée (diagnostics A17).
À noter : la fusion PRINCESSE + dotation échoue **de la même façon dans les
deux versions** (`Exercice` character vs double dans `bind_rows`) — limite
préexistante, non concernée par C4. Gain mesuré : import 4 fichiers
0,705 s → 0,484 s (×1,46).

#### C5 Tableaux DT → reactable + exports serveur — ✅ traité le 25/12/2026

Décision **D4** (reactable + exports serveur avec ODS) implémentée : les
4 `renderDataTable` (détail des dépenses, consommation MAP, synthèse MAP,
détails SIFAC) migrent vers **reactable** avec pagination native (corrige
`pageLength = 100000` qui envoyait/rendait toutes les lignes : seule la page
courante est rendue dans le DOM), interface en français, recherche et tri.
`DT` retiré ; `reactable` + `readODS` ajoutés (dépendances : README,
AGENTS.md et `install_packages.R` mis à jour dans le même commit).

**Exports serveur** (remplacent les Buttons client-side csv/excel/pdf/print
de DT) : pour chaque tableau, boutons **CSV** (format français `write.csv2` :
« ; » et « , »), **Excel** (`writexl`), **ODS** (`readODS` — enjeu LibreOffice
de l'unité) + **Imprimer** (impression navigateur, équivalent des anciens
boutons pdf/print). L'export contient la table affichée (réactif partagé
`tbl_depenses()` pour les dépenses, avec la ventilation ; les autres tables
utilisent directement leur réactif).

**Nouveaux helpers** (chunk setup, remplacent `datatable_std`) : `lang_fr`
(interface française), `reactable_std()` (table standard : pagination,
recherche, `colonnes_euro` → `colFormat(digits = 2, separators = FALSE)`
identique à l'ancien `formatRound(mark = "")`, `colonnes_grasses` → gras),
`boutons_export_std()`, `nom_export_tableau()` (même convention que les
autres exports), `ecrire_export_tableau()` (csv/xlsx/ods, facteurs → texte),
`enregistrer_exports_tableau()` (3 downloadHandler par tableau).

**Vérifications préalables** (testées pour de vrai, pas supposées) :
- reactable dans `renderUI` se rend correctement (flexdashboard place les
  `renderUI` nus ; widget initialisé — vérifié au navigateur). Le motif
  `return(NULL)` « pas de données » (zone vide) est donc préservé, cohérent
  avec l'app.
- `output[[nom]] <- downloadHandler()` dans une **fonction helper** fonctionne
  sous flexdashboard (le setter `shinyoutput` mutte l'objet `output` partagé —
  contrairement à une `shinyApp` classique où `output` est un argument du
  serveur). Vérifié : bouton lié + téléchargement CSV OK.
- NA de reactable → cellule vide, identique à DT (NA → JSON `null` → vide).

**Mises en forme fidèles** : tableaux dépenses/MAP conservent gras + euros ;
la table SIFAC reste **sans formatage** (comme avant — pas de `formatRound` /
`formatStyle`), C5 étant une migration performance, pas une refonte
esthétique.

**Validation** : suite testthat **161 tests au vert** (le test `datatable_std`
remplacé par des tests `reactable_std` / `boutons_export_std` /
`ecrire_export_tableau`) ; 45 chunks parsés ; rendu réel + vérification
navigateur. CSS d'impression ajouté à `styles.css` (`@media print` : masque
navigation et sidebar).

**Limites connues** (notées pour D) : l'impression navigateur n'imprime que la
page courante du tableau paginé (pour l'intégralité des données → exports
CSV/Excel/ODS) ; reactable envoie toutes les données en JSON (pagination
client-side) mais ne rend que la page courante — le vrai goulot (rendu DOM de
100 000 lignes) est corrigé.

**Correctif layout (vérification navigateur, écran large)** : les boutons
d'export et le reactable placés dans **deux sorties distinctes d'un même
chunk** sont alignés **côte à côte** par flexdashboard (la section « Tableau »
est un conteneur flex **row** `dashboard-row-flex`, `flex-direction: row`) :
boutons comprimés à ~80 px et empilés verticalement, tableau (1 102 px)
débordant du conteneur (827 px). **Correctif** : regrouper boutons + tableau
dans **une seule sortie `renderUI`** (`tagList` : `tags$div` des boutons, puis
reactable) pour les 4 tableaux → empilement pleine largeur quelle que soit la
largeur de l'écran. (Piège consigné dans AGENTS.md « Pièges connus ».)

#### C1 Ventilation des dépenses — filtres + affectation par lot (D7) — ✅ traité le 25/12/2026

Décision **D7** implémentée (filtre pour réduire les inputs montés +
affectation par lot ; Excel source de vérité conservé) :

- **Filtres** (année / nature / rubrique / recherche id+description) : seules
  les lignes retenues montent leurs `selectInput`/`textInput` de saisie.
  Défaut : rubrique « Non ventilées (import) » (jeu dotation : 155 lignes au
  lieu de 477, soit 310 inputs au lieu de 954). Comparaison sur la ventilation
  **importée** (pas la saisie en cours) pour ne pas re-rendre la page à chaque
  changement d'un input.
- **Persistance vérifiée par test** (app Shiny minimale dédiée) : Shiny
  **conserve `input$` après le démontage** de l'élément DOM ; la valeur n'est
  écrasée que par le **remontage** (valeur par défaut renvoyée par le
  binding). D'où : ré-initialisation au montage via `isolate(input$...)`
  (repli : valeur importée) — `isolate()` évite qu'une dépendance aux inputs
  de saisie ne re-rende toute la page à chaque frappe (perte de focus).
- **Affectation par lot** : « Rubrique du lot » + boutons « Appliquer aux
  lignes affichées » / « Vider… » → `updateSelectInput()` sur les ids montés.
  Boutons `<button>` brut + `onclick="Shiny.setInputValue(..., Math.random())"`
  (pas `actionButton` : recréé à chaque rendu, son compteur réinitialisé
  rejouerait le déclenchement).
- **Repli par ligne sur l'import** dans `ventilation()` /
  `ventilation_mapping()` (input `NULL` = jamais monté → valeur importée) :
  corrige une perte silencieuse introduite par le démontage partiel (les
  ventilations importées des lignes non affichées disparaîtraient du
  graphique / de l'export). Une valeur vidée par l'utilisateur (« ») est
  respectée (l'ancien repli « tout vide → import » est supprimé).
- `import_ventilation_depenses()` : colonne `nature` ajoutée (filtre).
- **Sentinelles « __toutes__ » / « __vide__ »** (valeurs non vides) pour les
  options « Tout » / « (aucune) » : selectize.js gère mal les
  `<option value="">` (libellé perdu, option masquée de la liste déroulante —
  constaté en validation navigateur). `filtrer_lignes_ventilation()` traite ces
  sentinelles comme « pas de filtre ».
- Tests : `test-ventilation.R` (fonction pure `filtrer_lignes_ventilation`,
  dont sentinelle « __toutes__ ») — suite **176 tests au vert**.
- Documentation : page Aide (nouvelle section « Saisie de la ventilation des
  dépenses »), AGENTS.md/PLAN.md.
- Validation navigateur (jeu dotation, app dev 7800) : filtre année → table
  filtrée + compteur ; non-perte de saisie en changeant le filtre rubrique
  (aller-retour) ; « Appliquer aux lignes affichées » → les 155 lignes passent
  à la rubrique du lot **et le graphique suit** ; « Vider… » → lignes remises à
  vide **et graphique suit** (axe 1 44 662,54 € → 766,10 € = seul l'import
  subsiste, ce qui prouve le repli par ligne sur les lignes non montées).

#### C6 Graphiques — ggplot statique partout (D5) — ✅ traité le 25/12/2026

Décision **D5** implémentée (ggplot statique par défaut ; l'utilisateur a
confirmé « statique partout » plutôt que de conserver le graphique annuel en
plotly) :

- « Consommation par année » passée de `renderPlotly()`/`ggplotly()` à
  `renderPlot()` (ggplot statique), comme « Consommation par rubrique » :
  cohérence des deux graphiques **et** suppression de la conversion
  `ggplotly()` à chaque recalcul (hotspot de performance).
- Les info-bulles plotly (montants non formatés en € — problème D5)
  disparaissent avec plotly ; les montants exacts restent dans les tableaux de
  synthèse sous chaque graphique.
- **`plotly` retiré des dépendances** (plus aucune utilisation) : `library()`
  dans `index_dev.Rmd`, `install_packages.R`, `README.md`, `AGENTS.md` mis à
  jour dans le même commit. `manifest.json` sera régénéré à la promotion v05.
- `index.Rmd` (production) utilise encore plotly ; il sera aligné à la
  promotion v05 (copie de `index_dev.Rmd`).

#### C8 Indicateurs de chargement — indicateurs *busy* intégrés de Shiny — ✅ traité le 25/12/2026

**Aucun paquet ajouté ni code à écrire** : Shiny (≥ 1.16, ici 1.16.1) fournit
des *busy indicators* **intégrés et activés par défaut**. Vérifié dans le HTML
servi par l'app de dev : dépendance `shiny-busy-indicators[1.16.1]` chargée et
`document.documentElement.dataset.shinyBusySpinners`/`shinyBusyPulse` à
`'true'`. Ils donnent :

- un **spinner** sur chaque output en cours de calcul/recalcul (couvre p. ex.
  la page Détails MAP quand elle recalcule) ;
- une **bannière pulsante** en haut de page quand le serveur est occupé
  (couvre p. ex. la génération du PDF, qui affiche de plus sa progression via
  le bouton d'export) ;
- l'atténuation (fade) des outputs recalculés.

Ajustement possible sans paquet via `shiny::busyIndicatorOptions()` (ex.
`spinner_delay` contre le clignotement sur calculs rapides) si un défaut était
constaté — non nécessaire à ce jour.

#### C7 Caching — ❌ écarté tel quel (règle absolue), couvert par C4

`bindCache` sérialise les valeurs **au-delà de la session** (mémoire du
processus Shiny) : conservation de données importées sur le serveur →
contraire à la règle absolue (AGENTS.md). Le besoin réel (ne pas repars­er un
fichier déjà lu dans la session) est couvert par C4 : les reactives
partagées `lectures_map()` / `lectures_sifac()` jouent le rôle de cache
**limité à la session**. Un cache de session par contenu de fichier
(hash) reste possible en C si un hotspot persiste, sans `bindCache`.

#### Retours de test (déc. 2026) — ajustements d'affichage post-C — ✅ traité le 25/12/2026

Retours de l'utilisateur sur l'app de dev (avant promotion v05) :

- **Tableau « Détail des Dépenses » à 100 % de la largeur** : dans les
  sections `data-orientation=rows`, une sortie placée directement dans la
  row (sans level3/chart-wrapper) est un élément flex **sans flex-grow** —
  le reactable restait à sa largeur de contenu. Corrigé par
  `.dashboard-row > .shiny-html-output { flex: 1 1 0; min-width: 0 }`
  (`styles_dev.css`) ; reactable redistribue ses colonnes via son
  ResizeObserver.
- **Police des tableaux reactable réduite** (`0.85em`, tous les tableaux)
  pour la lisibilité (tableaux denses, libellés longs).
- **Boutons d'export des pages Détails MAP / SIFAC étirés à 100 %** : les
  `downloadButton` portent la classe `shiny-bound-output` et la règle
  flexdashboard `.chart-stage .shiny-bound-output { width/height: 100%
  !important }` (conçue pour les graphiques) les étirait. Corrigé par
  `.chart-stage a.shiny-download-link { width/height: auto !important }`
  (généralisation de la règle dédiée à `#export_ventilation`).
- **Filtre « Rubrique » de la ventilation : « Toutes » par défaut** (au
  lieu de « Non ventilées (import) », choisi à C1) — page Aide mise à jour
  dans le même commit.

#### Promotion v05 — chantier C en production — ✅ le 25/12/2026

Promotion v05 effectuée : la production (`index.Rmd` / `rapport.Rmd` /
`styles.css`) contient désormais l'état **chantier B + C** (C1 ventilation
filtres + lot, C2–C4 vectorisation, C5 reactable + exports serveur, C6 ggplot
statique, C8 busy indicators, + correctifs des retours de test) ; archives
`index_v05.Rmd` + `rapport_v05.Rmd` + `styles_v05.css` (état chantier B).

**Nouvelle convention d'archivage** (demande de l'utilisateur, workflow AGENTS.md
mis à jour) : `styles.css` est désormais archivé (`styles_vNN.css`) et chaque
archive `index_vNN.Rmd` est **reroutée** vers ses versions archivées
(`css: styles_vNN.css`, `rapport_gabarit <- "rapport_vNN.Rmd"`) pour rester
autoportante. Migration rétroactive : `index_v01`–`v04` reroutés
(`styles_v01`–`v04.css` extraits de l'historique git — v01=v02 et v03=v04,
`styles.css` n'ayant pas changé entre les paires ; `index_v04` pointait aussi
sur `rapport.Rmd` → rerouté vers `rapport_v04.Rmd`). `manifest.json`
régénéré (7 fichiers de déploiement — ni archives, ni `_dev`, ni
`exemples_donnees` ; `plotly` absent, `shinyjs` présent à juste titre :
dépendance transitive de `DataEditR`).

### Réorganisation du dépôt (v1/ · v2/ · archives/) — ✅ le 25/12/2026

Préparation du chantier D (refonte bslib, décision **D.5**). Le dépôt est
réorganisé pour faire cohabiter **les deux versions** de l'app dans un seul
dépôt, déployées en sous-répertoires sur Shiny Server :

- **`v1/`** — version stable (flexdashboard) : `index.Rmd`, `rapport.Rmd`,
  `styles.css` + le couple `_dev`.
- **`v2/`** — version de développement (bslib, chantier D) : `app.R`
  (production depuis la promotion v06 du 26/12/2026, ex-`app_dev.R`) +
  `rapport.R` / `rapport_tableaux.R` (E5) + `www/` (polices, marque,
  modèle).
- **`archives/`** — versions archivées (`index_v01`–`v05`, `rapport_v03`–`v05`,
  `styles_v01`–`v05`).
- **`index.html`** à la racine — page d'accueil statique (« Version stable » →
  `v1/`, « Version de développement » → `v2/` ; libellés passant à « Version
  historique » / « Version moderne » une fois la v2 finalisée). **Aucune app à la
  racine** : c'est ce qui permet à Shiny Server de servir chaque sous-répertoire
  indépendamment (mécanisme vérifié par l'utilisateur sur
  `…/Joseph.Larmarange/test/`).
- Les ressources partagées (docs, tests, `metadonnees_modele.xlsx`,
  `TBB_fiche_procedure.pdf`, `exemples_donnees/`) restent à la racine ; les liens
  GitHub raw de la page Aide sont inchangés (absolus, vers des fichiers restés à
  la racine).

Ajustements techniques : le harnais testthat (`helper-app.R`, `testthat.R`) cible
`v1/index_dev.Rmd` et `d_exemples()` pointe vers `exemples_donnees/` **à la
racine** ; **176 tests verts**. Documentation mise à jour dans le même commit
(`AGENTS.md` structure/workflow/lancement, `README.md` URL, `install_packages.R`).

**Dette des archives v01–v03 — corrigée dans la foulée (25/12/2026)** : ces
archives pointaient en dur sur `"rapport.Rmd"` ; elles sont reroutées vers leur
propre `rapport_vNN.Rmd` (`rapport_v01`/`v02` extraits de l'historique git —
identiques à `rapport_v03.Rmd`, gabarit inchangé entre v01 et v03). Les **cinq**
archives (v01–v05) sont désormais autoportantes : export PDF fonctionnel et
consultation via URL intacts.

`manifest.json` est périmé (cible l'ancien `index.Rmd` à la racine) ; à régénérer
pour `v2/app.R` à la promotion v06.
