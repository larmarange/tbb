# Tests v2 — Rapport PDF (chantier E5) : sérialiseur, générateur .qmd,
# constructeurs gt.
#
# Deux environnements :
#   - les fonctions du générateur (v2/rapport.R) vivent dans l'environnement
#     de l'app (tbb_v2_charger() — app.R le source avec local = TRUE) ;
#   - les constructeurs gt (v2/rapport_tableaux.R) sont sourcés par le .qmd
#     du rapport (PAS par app.R — il tourne hors Shiny) : chargés ici
#     dans un env dédié (sys.source).
#
# La compilation Quarto/Typst est testée en bout en bout (skip si quarto
# absent) — elle vérifie la chaîne complète : .qmd généré → PDF.

# --- Environnement des constructeurs gt -------------------------------

tab_rapport <- function() {
  rac <- getOption("tbb_racine")
  skip_if(is.null(rac))
  f <- file.path(rac, "v2", "rapport_tableaux.R")
  skip_if_not(file.exists(f))
  e <- new.env(parent = globalenv())
  sys.source(f, envir = e)
  e
}

# Dépenses simulées (forme de tbl_depenses — colonnes françaises, dont
# « Engagé (non payé) » avec U+00A0).
dep_rapport <- function() {
  n <- 3
  dep <- tibble::tibble(
    Année = c(2025, 2026, 2025),
    Description = c("d1", NA, "d3"),
    Total = c(1300, 0, 500),
    Réservé = c(1000, 0, NA),
    Payé = c(100, 0, 200),
    Bloqué = c(0, 0, 0),
    `Nature de la dépense` = c("Fonctionnement", "Personnel", "Missions"),
    Identifiant = paste0("map_", seq_len(n)),
    Notes = c("note", NA_character_, "")
  )
  dep[[rapport_col_engage_simulee()]] <- c(200, 0, 300)
  dep
}

# Colonne « Engagé (non payé) » — U+00A0 (le helper vit dans
# rapport_tableaux.R ; reconstitué ici par échappement pour ne pas
# dépendre de l'ordre de chargement).
rapport_col_engage_simulee <- function()
  paste0("Engagé (non\u00a0payé)")

# --- Sérialisation et YAML --------------------------------------------

test_that("v2 rapport : sérialisation R (dput) — aller-retour", {
  env <- tbb_v2_charger()
  x <- tibble::tibble(
    a = c(1.5, NA, -3),
    b = c("accenté — « Test »", NA, "espace insécable :\u00a0x"),
    c = factor(c("ok", "non", NA))
  )
  y <- eval(parse(text = env$serialiser_objet_r(x)))
  expect_identical(y, x)
})

test_that("v2 rapport : échappement YAML (guillemets, accents, NULL)", {
  env <- tbb_v2_charger()
  expect_equal(env$echapper_yaml('il dit "bonjour"'),
               "\"il dit \\\"bonjour\\\"\"")
  expect_equal(env$echapper_yaml("accenté — « Test »"),
               "\"accenté — « Test »\"")
  expect_equal(env$echapper_yaml(NULL), "\"\"")
  # U+00A0 conservé (littéral UTF-8 ou échappé \uXXXX — les deux sont
  # valides dans un scalaire YAML double-quotté).
  s <- env$echapper_yaml(paste0("a\u00a0b"))
  expect_true(grepl("^\"a.*b\"$", s))
})

test_that("v2 rapport : nom du fichier PDF (convention v1)", {
  env <- tbb_v2_charger()
  expect_equal(env$nom_fichier_rapport(NULL, as.Date("2026-12-26")),
               "tbb_2026-12-26.pdf")
  expect_equal(
    env$nom_fichier_rapport("ANRS 12381 PRINCESSE", as.Date("2026-12-26")),
    "tbb_ANRS_12381_PRINCESSE_2026-12-26.pdf"
  )
})

# --- Helpers de formatage / couleur ------------------------------------

test_that("v2 rapport : formatage des montants et proportions", {
  tab <- tab_rapport()
  expect_equal(tab$formater_euro(c(1234.5, NA, -12.5)),
               c("1 234,50 €", "—", "-12,50 €"))
  expect_equal(tab$formater_pourcent(c(0.452, NA, 1.2)),
               c("45,2%", "—", "120,0%"))
})

test_that("v2 rapport : pré-formatage montants / textes", {
  tab <- tab_rapport()
  tbl <- tibble::tibble(Total = c(1.5, NA), Réservé = c(NA, 2))
  out <- tab$rapport_formater_montants(tbl, c("Total", "Réservé"))
  expect_equal(out$Total, c("1,50 €", "—"))
  expect_equal(out$`Réservé`, c("—", "2,00 €"))

  # Textes : NA / vide → « — » (colonnes rendues visibles dans le rapport).
  txt <- tibble::tibble(Notes = c("note", NA_character_, "", "  "),
                        num = 1:4)
  out2 <- tab$rapport_formater_textes(txt)
  expect_equal(out2$Notes, c("note", "—", "—", "—"))
  expect_equal(out2$num, 1:4)   # colonnes numériques intactes
})

test_that("v2 rapport : couleur de la « Part consommée »", {
  tab <- tab_rapport()
  expect_true(is.na(tab$rapport_couleur_part(NA)))
  # Hors [0 ; 100 %] → rouge danger (pas de teinte de sévérité).
  expect_equal(tab$rapport_couleur_part(1.2), tab$rapport_rouge)
  expect_equal(tab$rapport_couleur_part(-0.1), tab$rapport_rouge)
  # Dans l'intervalle → couleur de sévérité (assombrie), jamais NA.
  expect_false(is.na(tab$rapport_couleur_part(0.3)))
  expect_false(is.na(tab$rapport_couleur_part(0.9)))
})

# --- Constructeurs gt ---------------------------------------------------

test_that("v2 rapport : constructeurs gt — gardes NULL", {
  tab <- tab_rapport()
  expect_null(tab$rapport_gt_2col(NULL))
  expect_null(tab$rapport_gt_conso_budget(NULL))
  expect_null(tab$rapport_gt_annees(NULL))
  expect_null(tab$rapport_gt_conso_exercice(NULL))
  expect_null(tab$rapport_gt_depenses(NULL))
})

test_that("v2 rapport : constructeurs gt — objets gt_tbl", {
  tab <- tab_rapport()

  g <- tab$rapport_gt_2col(
    tibble::tibble(a = c("x", "Total"), b = c(1.5, 2.5)),
    labels = c("Indicateur", "Valeur")
  )
  expect_s3_class(g, "gt_tbl")

  conso <- tibble::tibble(
    `Nature des dépenses` = c("Fonctionnement", "Total"),
    Prévisionnel = c(41000, 143000),
    Consommé = c(17500, 44500),
    `Part consommée` = c(0.4268, 0.3112),
    Disponible = c(23500, 98500)
  )
  expect_s3_class(tab$rapport_gt_conso_budget(conso), "gt_tbl")
  # Avec type_ligne (tableau de ventilation) : la colonne technique est
  # écartée et les lignes de groupe stylées.
  tl <- conso
  tl$type_ligne <- c("rubrique", "total")
  expect_s3_class(tab$rapport_gt_conso_budget(tl, tl$type_ligne), "gt_tbl")

  annees <- tibble::tibble(
    `Nature des dépenses` = c("Fonctionnement", "Personnel"),
    `2025` = c(20000, 50000), `2026` = c(21000, 52000),
    Total = c(41000, 102000)
  )
  expect_s3_class(tab$rapport_gt_annees(annees), "gt_tbl")

  # Table dense : colonne « Engagé (non payé) » (U+00A0) + statuts.
  ex <- tibble::tibble(
    Exercice = c(2025, 2026),
    `Nature de la dépense` = c("Personnel", "Fonctionnement"),
    CFI = c("196R02", "196R02"), eOTP = c("H02R196", "H02R196"),
    Total = c(4036.47, 2209.11), Réservé = c(693.5, 1237.68),
    Payé = c(2709.11, 850), Bloqué = c(254.91, 72.16),
    `AE consommés` = 1000, `CP consommés` = 400
  )
  ex[[rapport_col_engage_simulee()]] <- c(1941.93, 486.17)
  st <- list(label = c("Fonds bloqués", ""), couleur = c("#B24C59", NA))
  expect_s3_class(tab$rapport_gt_conso_exercice(ex, st), "gt_tbl")
  # Sans statuts (NULL) : toujours un objet gt.
  expect_s3_class(tab$rapport_gt_conso_exercice(ex, NULL), "gt_tbl")

  # Détail des dépenses (colonnes visibles — décision E5).
  expect_s3_class(tab$rapport_gt_depenses(dep_rapport()), "gt_tbl")
})

test_that("v2 rapport : gt_annees — police réduite si >= 5 années (26/12/2026)", {
  # Retours utilisateur du 26/12/2026 : les tableaux « une colonne par
  # année » se densifient en portrait A4 — px(10) au lieu de px(12) dès
  # 5 années (vérifié via le HTML intermédiaire de gt).
  tab <- tab_rapport()
  annees <- function(n) {
    yrs <- as.character(2021 + seq_len(n) - 1)
    cols <- setNames(as.list(rep(1, n)), yrs)
    c(list(L = c("Fonct", "Total")), cols, list(Total = n * 2)) |>
      tibble::as_tibble()
  }
  h4 <- paste(gt::as_raw_html(tab$rapport_gt_annees(annees(4))),
              collapse = "")
  h5 <- paste(gt::as_raw_html(tab$rapport_gt_annees(annees(5))),
              collapse = "")
  expect_true(grepl("font-size: 12px", h4, fixed = TRUE))
  expect_false(grepl("font-size: 10px", h4, fixed = TRUE))
  expect_true(grepl("font-size: 10px", h5, fixed = TRUE))
  expect_false(grepl("font-size: 12px", h5, fixed = TRUE))
})

test_that("v2 rapport : en-têtes de colonnes beige de l'app (ex-pétrole)", {
  # Retours utilisateur du 26/12/2026 : le pétrole « c'est fort » — fond
  # beige du thème (bg de theme_tbb) + texte noir. Vérifié via le HTML
  # intermédiaire de gt (hex en MAJCUSCULES). NB : rapport_gt_2col ne
  # s'y prête plus (ligne d'en-tête retirée — test dédié plus bas).
  tab <- tab_rapport()
  conso <- tibble::tibble(
    `Nature des dépenses` = c("Fonctionnement", "Total"),
    Prévisionnel = c(41000, 143000),
    Consommé = c(17500, 44500),
    `Part consommée` = c(0.4268, 0.3112),
    Disponible = c(23500, 98500)
  )
  g <- tab$rapport_gt_conso_budget(conso)
  html <- paste(gt::as_raw_html(g), collapse = "")
  expect_true(grepl("#F9F7F3", html, fixed = TRUE))
  expect_false(grepl("background-color: #003D4C", html, fixed = TRUE))
})

test_that("v2 rapport : gt_2col — sans en-tête de colonnes, 1re colonne grasse", {
  # Retour utilisateur du 26/12/2026 (tableau 1.2 « Informations
  # générales ») : ligne d'en-tête des colonnes SUPPRIMÉE
  # (tab_options(column_labels.hidden) — vérifié : plus de <thead> dans
  # le HTML gt) + première colonne (les libellés) en GRAS.
  tab <- tab_rapport()
  g <- tab$rapport_gt_2col(
    tibble::tibble(a = c("x", "y"), b = c("1 €", "2 €")),
    labels = c("Information", "Valeur"))
  html <- paste(gt::as_raw_html(g), collapse = "")
  expect_false(grepl("<thead", html, fixed = TRUE))
  expect_true(grepl("font-weight: bold", html, fixed = TRUE))
})

test_that("v2 rapport : tuiles Typst de la Synthèse", {
  tab <- tab_rapport()
  expect_identical(tab$rapport_typst_tuiles(NULL), character(0))

  # Mapping des fonds (couleurs de marque + composantes).
  expect_identical(tab$rapport_fond_tuile("Disponible"), "#3b9e95")
  expect_identical(tab$rapport_fond_tuile("Payé"), "#228833")
  expect_identical(tab$rapport_fond_tuile("Inconnu"), "#BBBBBB")

  syn <- tibble::tibble(
    groupe = c("Budget", "Budget", "Composantes de la dépense"),
    label = c("Budget total (hors frais de gestion)", "Disponible",
              "Réservé"),
    valeur = c("284 814,36 €", "5 399,77 €", "369,73 €")
  )
  l <- tab$rapport_typst_tuiles(syn, taux = 0.98)
  # Bloc COMPLET : clôtures ```{=typst} + une grille par groupe. Un #v
  # d'air en tête (le bloc suit le titre de niveau 1 de la section).
  expect_identical(l[[1]], "```{=typst}")
  expect_identical(l[[2]], "#v(0.9em)")
  expect_identical(l[length(l)], "```")
  txt <- paste(l, collapse = "\n")
  expect_equal(sum(grepl("#grid(", l, fixed = TRUE)), 2)
  expect_true(grepl("#003d4c", txt, fixed = TRUE))   # pétrole (marque)
  expect_true(grepl("#3b9e95", txt, fixed = TRUE))   # teal (Disponible)
  expect_true(grepl("#CCBB44", txt, fixed = TRUE))   # jaune (Réservé)
  # Échappement Typst : # et @ neutralisés.
  syn2 <- tibble::tibble(groupe = "Budget", label = "Coûts #1 @x",
                         valeur = "1 €")
  expect_true(grepl("Coûts \\#1 \\@x",
                    paste(tab$rapport_typst_tuiles(syn2), collapse = "\n"),
                    fixed = TRUE))
})

# --- Générateur .qmd ----------------------------------------------------

test_that("v2 rapport : générateur .qmd — sections conditionnelles", {
  env <- tbb_v2_charger()
  d <- tempfile("qmd_")
  dir.create(d)
  on.exit(unlink(d, recursive = TRUE), add = TRUE)

  donnees_min <- list(
    titre = NULL, sous_titre = NULL, synthese = NULL, conso_budget = NULL,
    infos = NULL, repartition = NULL, conso_annuelle = NULL,
    conso_exercice = NULL, statuts_exercice = NULL, vent_conso_budget = NULL,
    vent_conso_annuelle = NULL, depenses = NULL, statuts_depenses = NULL,
    graphes = NULL
  )
  q <- file.path(d, "rapport.qmd")

  # Tout NULL : aucune section, PAS de titre (plus de repli « Tableau de
  # bord budgétaire » — le template affiche le surtitre seul), pas de
  # bloc paysage, PAS de table des matières (retirée — 26/12/2026).
  env$generer_qmd_rapport(donnees_min, q, d)
  lignes_q <- readLines(q, warn = FALSE)
  txt <- paste(lignes_q, collapse = "\n")
  expect_false(any(grepl("^title:", lignes_q)))
  expect_false(grepl("Détail des dépenses", txt, fixed = TRUE))
  expect_false(grepl("297mm", txt, fixed = TRUE))
  expect_false(grepl("#outline", txt, fixed = TRUE))
  # YAML : police + numérotation + template personnalisé + marges réduites.
  expect_true(grepl('mainfont: "Open Sans"', txt, fixed = TRUE))
  expect_true(grepl("section-numbering: \"1.1\"", txt, fixed = TRUE))
  expect_true(grepl("font-paths: polices", txt, fixed = TRUE))
  expect_true(grepl("template: rapport-template.typ", txt, fixed = TRUE))
  expect_true(grepl("toc: false", txt, fixed = TRUE))
  expect_true(grepl("x: 0.75in", txt, fixed = TRUE))

  # Avec dépenses : section « Détail des dépenses » + bascule PAYSAGE.
  dep <- tibble::tibble(Année = 2025, Description = "d", Total = 1)
  donnees2 <- utils::modifyList(
    donnees_min, list(depenses = dep, titre = "Projet X"))
  env$generer_qmd_rapport(donnees2, q, d)
  txt2 <- paste(readLines(q, warn = FALSE), collapse = "\n")
  expect_true(grepl("Détail des dépenses", txt2, fixed = TRUE))
  expect_true(grepl("297mm", txt2, fixed = TRUE))   # paysage
  expect_true(grepl("210mm", txt2, fixed = TRUE))   # retour portrait
  expect_true(grepl("Projet X", txt2, fixed = TRUE))
  expect_true(grepl('title: "Projet X"', txt2, fixed = TRUE))

  # Avec graphes : blocs Typst #figure — SANS titre de niveau 2 (la figure
  # introduit la section — retours utilisateur du 26/12/2026).
  donnees3 <- utils::modifyList(donnees2, list(graphes = list(
    annuel = list(fichier = "g.png", legende = "Légende test.")
  )))
  env$generer_qmd_rapport(donnees3, q, d)
  txt3 <- paste(readLines(q, warn = FALSE), collapse = "\n")
  expect_true(grepl("#figure(", txt3, fixed = TRUE))
  expect_true(grepl('image("g.png", width: 100%)', txt3, fixed = TRUE))
  expect_false(grepl("## Graphe de synthèse", txt3, fixed = TRUE))

  # Avec synthese : chunk tuiles (asis_output — le cat() normal ferait
  # échapper le bloc brut) et PAS de titre « Synthèse budgétaire ».
  donnees4 <- utils::modifyList(donnees2, list(
    synthese = tibble::tibble(
      groupe = "Budget", label = "Disponible", valeur = "5 399,77 €"),
    taux_conso = 0.98
  ))
  env$generer_qmd_rapport(donnees4, q, d)
  txt4 <- paste(readLines(q, warn = FALSE), collapse = "\n")
  expect_true(grepl("knitr::asis_output(paste(rapport_typst_tuiles", txt4,
                    fixed = TRUE))
  expect_false(grepl("## Synthèse budgétaire", txt4, fixed = TRUE))
})

# --- Assemblage des données ---------------------------------------------

test_that("v2 rapport : construire_donnees_rapport — gardes et tables", {
  env <- tbb_v2_charger()

  # Tout NULL : tables NULL, sous-titre daté.
  d <- env$construire_donnees_rapport(
    metas = NULL, repartition = NULL, depenses = NULL, tbl_inter = NULL)
  expect_null(d$synthese)
  expect_null(d$conso_budget)
  expect_null(d$depenses)
  expect_equal(d$sous_titre,
               paste0("Rapport généré le ", env$format_date_fr(Sys.Date())))

  # Métadonnées seules (repartition) : tuiles + conso budget (Consommé 0).
  rep <- tibble::tibble(annee = 2025, type = "Fonctionnement", montant = 2000)
  d2 <- env$construire_donnees_rapport(
    metas = NULL, repartition = rep, depenses = NULL, tbl_inter = NULL)
  expect_s3_class(d2$synthese, "tbl_df")
  expect_s3_class(d2$conso_budget, "tbl_df")
  expect_true("Total" %in% d2$conso_budget$`Nature des dépenses`)

  # Avec dépenses : détail des dépenses + statuts.
  dep <- tibble::tibble(
    id = "map_1", annee = 2025, nature = "Fonctionnement",
    description = "d1", reserve = 1000, engage = 200, paye = 100,
    bloque = 0, montant = 1300, notes = NA_character_
  )
  d3 <- env$construire_donnees_rapport(
    metas = NULL, repartition = rep, depenses = dep, tbl_inter = NULL)
  expect_s3_class(d3$depenses, "tbl_df")
  expect_true("Total" %in% names(d3$depenses))
  expect_false(is.null(d3$statuts_depenses))
  expect_equal(d3$titre, NULL)   # pas de métadonnées → titre par défaut
})

test_that("v2 rapport : section Ventilation omise si aucune ventilation définie (26/12/2026)", {
  # Bug conceptuel constaté sur le PDF de prod : la section 3 « Ventilation
  # budgétaire » s'affichait même sans que la ventilation ait été touchée —
  # conso_vent() est non NULL dès qu'il y a des dépenses (tout tombe en
  # « Non ventilées »). Helper PUR ventilation_definie() : au moins UNE
  # rubrique (configuration) OU UNE affectation.
  env <- tbb_v2_charger()

  expect_false(env$ventilation_definie(NULL, NULL))
  expect_false(env$ventilation_definie(tibble::tibble(), tibble::tibble()))
  cfg <- tibble::tibble(id_ventilation = "1", rubrique = "R1")
  aff <- tibble::tibble(id_depense = "d1", id_ventilation = "1",
                        notes = NA_character_)
  expect_true(env$ventilation_definie(cfg, NULL))    # rubriques seules
  expect_true(env$ventilation_definie(NULL, aff))    # affectations seules
  expect_true(env$ventilation_definie(cfg, aff))

  # construire_donnees_rapport : conso_vent non NULL MAIS ventilation non
  # définie → tables NULL → section « Ventilation budgétaire » omise.
  conso <- tibble::tibble(annee = 2019, id_ventilation = NA_character_,
                          reserve = 2, engage = 4, paye = 6, bloque = 8,
                          consomme = 20)
  d <- env$construire_donnees_rapport(
    metas = NULL, repartition = NULL, depenses = NULL, tbl_inter = NULL,
    affectations = NULL, config_vent = NULL, conso_vent = conso,
    non_ventile = NULL)
  expect_null(d$vent_conso_budget)
  expect_null(d$vent_conso_annuelle)

  # ... alors qu'avec une rubrique définie, les tables sont construites.
  d2 <- env$construire_donnees_rapport(
    metas = NULL, repartition = NULL, depenses = NULL, tbl_inter = NULL,
    affectations = aff, config_vent = cfg, conso_vent = conso,
    non_ventile = NULL)
  expect_s3_class(d2$vent_conso_budget, "tbl_df")
  expect_s3_class(d2$vent_conso_annuelle, "tbl_df")
})

# --- Compilation bout en bout (skip si quarto absent) --------------------

test_that("v2 rapport : chemin_quarto — option tbb_quarto prioritaire (PATH restreint Shiny Server)", {
  # Bug de prod du 26/12/2026 : « quarto --version » fonctionnait en
  # terminal mais pas dans l'app — Shiny Server lance l'app via
  # « su --login », dont le PATH vient du profil de CONNEXION et non du
  # ~/.bashrc interactif. L'option tbb_quarto (ou la variable
  # TBB_QUARTO) permet de forcer le chemin ; sinon PATH puis emplacements
  # d'installation courants.
  env <- tbb_v2_charger()
  old <- getOption("tbb_quarto")
  on.exit(options(tbb_quarto = old), add = TRUE)

  # Option existante → utilisée en PRIORITÉ.
  options(tbb_quarto = "/bin/echo")
  expect_equal(env$chemin_quarto(), "/bin/echo")

  # Option absente → repli PATH/emplacements courants : soit un chemin
  # existant, soit NULL (jamais une chaîne vide ni un chemin relatif).
  options(tbb_quarto = NULL)
  q <- env$chemin_quarto()
  expect_true(is.null(q) ||
                (is.character(q) && length(q) == 1L &&
                   nzchar(q) && file.exists(q)))

  # Diagnostic (log de prod) : chaine multiligne avec l'environnement du
  # processus et l'état des candidats — aucune donnée utilisateur (RGPD).
  diag <- env$diagnostic_quarto()
  expect_true(is.character(diag) && length(diag) == 1L)
  expect_match(diag, "Diagnostic Quarto", fixed = TRUE)
  expect_match(diag, "PATH", fixed = TRUE)
  expect_match(diag, "/usr/local/bin/quarto", fixed = TRUE)
  expect_match(diag, "package quarto", fixed = TRUE)
})

test_that("v2 rapport : candidats_quarto_details — origine des chemins", {
  # La liste des chemins candidats pour l'exécutable Quarto porte L'ORIGINE
  # de chaque candidat (option, variable d'environnement, PATH, emplacement
  # courant, gisement) — candidats_quarto_details() est la source unique,
  # consommée aussi par chemins_quarto_candidats().
  env <- tbb_v2_charger()
  old <- getOption("tbb_quarto")
  on.exit(options(tbb_quarto = old), add = TRUE)

  options(tbb_quarto = NULL)
  d <- env$candidats_quarto_details()
  expect_s3_class(d, "data.frame")
  expect_identical(names(d), c("chemin", "origine"))
  expect_identical(env$chemins_quarto_candidats(), d$chemin)
  # Aucun chemin vide/NA : chaque candidat porte une origine explicite.
  expect_true(all(nzchar(d$chemin)))
  expect_true(all(nzchar(d$origine)))

  # L'option tbb_quarto est le PREMIER candidat (ordre de priorité).
  options(tbb_quarto = "/bin/echo")
  d2 <- env$candidats_quarto_details()
  expect_equal(d2$chemin[1], "/bin/echo")
  expect_equal(d2$origine[1], "option tbb_quarto")
})

test_that("v2 rapport : compilation Quarto/Typst — PDF produit", {
  env <- tbb_v2_charger()
  skip_if(is.null(env$chemin_quarto()),
          "quarto introuvable (PATH + emplacements courants)")
  skip_if_not(requireNamespace("gt", quietly = TRUE), "gt absent")

  rac <- getOption("tbb_racine")
  skip_if(is.null(rac))

  d <- tempfile("cmp_")
  dir.create(d)
  on.exit(unlink(d, recursive = TRUE), add = TRUE)

  # Ressources du rapport (comme le downloadHandler de l'app).
  file.copy(file.path(rac, "v2", "rapport_tableaux.R"), d)
  dir.create(file.path(d, "polices"))
  file.copy(list.files(file.path(rac, "v2", "polices"), full.names = TRUE),
            file.path(d, "polices"))
  file.copy(file.path(rac, "v2", "rapport", "rapport-template.typ"), d)
  file.copy(file.path(rac, "v2", "www", "brand", "logo.svg"), d)

  donnees <- env$construire_donnees_rapport(
    metas = list(nom = "Projet « Compilation »"),
    repartition = tibble::tibble(annee = 2025, type = "Fonctionnement",
                                 montant = 2000),
    depenses = tibble::tibble(
      id = "map_1", annee = 2025, nature = "Fonctionnement",
      description = "d1", reserve = 1000, engage = 200, paye = 100,
      bloque = 0, montant = 1300, notes = NA_character_
    ),
    tbl_inter = NULL,
    date_rapport = as.Date("2026-12-26")
  )
  env$generer_qmd_rapport(donnees, file.path(d, "rapport.qmd"), d)

  pdf <- env$compiler_rapport(d)
  expect_true(file.exists(pdf))
  expect_gt(file.info(pdf)$size, 0)
})