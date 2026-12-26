# Tests v2 — Rapport PDF (chantier E5) : sérialiseur, générateur .qmd,
# constructeurs gt.
#
# Deux environnements :
#   - les fonctions du générateur (v2/rapport.R) vivent dans l'environnement
#     de l'app (tbb_v2_charger() — app_dev.R le source avec local = TRUE) ;
#   - les constructeurs gt (v2/rapport_tableaux.R) sont sourcés par le .qmd
#     du rapport (PAS par app_dev.R — il tourne hors Shiny) : chargés ici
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

  # Tout NULL : aucune section, titre par défaut, PAS de bloc paysage.
  env$generer_qmd_rapport(donnees_min, q, d)
  txt <- paste(readLines(q, warn = FALSE), collapse = "\n")
  expect_true(grepl("Tableau de bord budgétaire", txt, fixed = TRUE))
  expect_false(grepl("Détail des dépenses", txt, fixed = TRUE))
  expect_false(grepl("297mm", txt, fixed = TRUE))
  # YAML : police + sommaire + numérotation.
  expect_true(grepl('mainfont: "Open Sans"', txt, fixed = TRUE))
  expect_true(grepl("section-numbering: \"1.1\"", txt, fixed = TRUE))
  expect_true(grepl("font-paths: polices", txt, fixed = TRUE))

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

  # Avec graphes : blocs Typst #figure.
  donnees3 <- utils::modifyList(donnees2, list(graphes = list(
    annuel = list(fichier = "g.png", legende = "Légende test.")
  )))
  env$generer_qmd_rapport(donnees3, q, d)
  txt3 <- paste(readLines(q, warn = FALSE), collapse = "\n")
  expect_true(grepl("#figure(", txt3, fixed = TRUE))
  expect_true(grepl('image("g.png", width: 100%)', txt3, fixed = TRUE))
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

# --- Compilation bout en bout (skip si quarto absent) --------------------

test_that("v2 rapport : compilation Quarto/Typst — PDF produit", {
  skip_if_not(nzchar(Sys.which("quarto")), "quarto absent du PATH")
  skip_if_not(requireNamespace("gt", quietly = TRUE), "gt absent")

  env <- tbb_v2_charger()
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