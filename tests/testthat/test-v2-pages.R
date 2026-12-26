# Tests v2 — pages E1 : consommation annuelle + détail des dépenses.
#
# Vérifie le portage depuis la v1 en FONCTIONS PURES (tableau de synthèse,
# alerte D9, grapge ggplot, table du détail, mécanisme d'export) —
# obtenues via tbb_v2_charger() (évaluation de v2/app.R hors session
# Shiny). Les rendus Shiny (plot/tableau/alerte) sont vérifiés au
# navigateur ; ici on teste la logique.

# Jeu de dépenses synthétique (formes attendues par consommation_annuelle)
dep_syn <- function() {
  tibble::tibble(
    annee       = c(2025, 2025, 2026),
    nature      = c("Fonctionnement", "Fonctionnement", "Missions"),
    reserve     = c(1000, 0, 500),
    engage      = c(200, 0, 0),
    paye        = c(100, 0, 0),
    bloque      = c(0, 0, 0),
    montant     = c(1300, 0, 500),
    id          = c("dep_1", "dep_2", "dep_3"),
    description = c("d1", "d2", "d3"),
    notes       = c("note dep 1", NA_character_, "note dep 3")
  )
}

rep_syn <- function() {
  tibble::tibble(
    annee  = c(2025, 2025),
    type   = c("Fonctionnement", "Missions"),
    montant = c(2000, 400)
  )
}

test_that("v2 consommation_annuelle : agrégation par (année, nature)", {
  env <- tbb_v2_charger()
  conso <- env$consommation_annuelle(dep_syn())
  expect_null(env$consommation_annuelle(NULL))
  expect_equal(nrow(conso), 2)
  expect_equal(
    conso |> dplyr::arrange(annee, nature) |> dplyr::pull(consomme),
    c(1300, 500)
  )
})

test_that("v2 tableau_consommation_annuelle : une colonne par année, Total (non transposé)", {
  env <- tbb_v2_charger()
  conso <- env$consommation_annuelle(dep_syn())

  # Orientation NON transposée (décision utilisateur du 26/12/2026) :
  # une ligne par nature, UNE colonne par année + « Total » ; montants
  # NUMÉRIQUES (décision du 26/12/2026 — tri numérique ; formatage
  # colFormat côté rendu). Les indicateurs (Prévisionnel, Part
  # consommée, Disponible) ont été retirés de ce tableau.
  tbl <- env$tableau_consommation_annuelle(conso)
  expect_equal(names(tbl),
               c("Nature des dépenses", "2025", "2026", "Total"))
  expect_equal(tbl$`Nature des dépenses`, c("Fonctionnement", "Missions"))
  expect_type(tbl$`2025`, "double")
  # Fonctionnement : 2025 = 1300, 2026 = 0, Total = 1300
  expect_equal(tbl$`2025`[1], 1300)
  expect_equal(tbl$`2026`[1], 0)
  expect_equal(tbl$Total[1], 1300)
  # Missions : 2025 = 0, 2026 = 500, Total = 500
  expect_equal(tbl$`2025`[2], 0)
  expect_equal(tbl$`2026`[2], 500)
  expect_equal(tbl$Total[2], 500)
  expect_null(env$tableau_consommation_annuelle(NULL))
})

test_that("v2 tableau_conso_budget : agrégé par nature + ligne Total", {
  env <- tbb_v2_charger()
  tbl <- env$tableau_conso_budget(dep_syn(), rep_syn())
  expect_equal(
    names(tbl),
    c("Nature des dépenses", "Prévisionnel", "Consommé",
      "Part consommée", "Disponible")
  )
  expect_equal(tbl$`Nature des dépenses`,
               c("Fonctionnement", "Missions", "Total"))
  # Fonctionnement : prévisionnel 2000, consommé 1300, part 65 %, dispo 700
  expect_type(tbl$Prévisionnel, "double")
  expect_equal(tbl$Prévisionnel[1], 2000)
  expect_equal(tbl$Consommé[1], 1300)
  expect_equal(tbl$`Part consommée`[1], env$div_protegee(1300, 2000))
  expect_equal(tbl$Disponible[1], 700)
  # Missions : consommée 500 > prévisionnel 400 → part > 100 %, dispo < 0
  expect_equal(tbl$`Part consommée`[2], env$div_protegee(500, 400))
  expect_equal(tbl$Disponible[2], -100)
  # Ligne Total : ratio des TOTAUX (1800 / 2400), PAS somme des ratios
  expect_equal(tbl$Prévisionnel[3], 2400)
  expect_equal(tbl$Consommé[3], 1800)
  expect_equal(tbl$`Part consommée`[3], env$div_protegee(1800, 2400))
  expect_equal(tbl$Disponible[3], 600)
})

test_that("v2 tableau_conso_budget : modes partiels (sans rep / sans dépenses)", {
  env <- tbb_v2_charger()
  # Sans prévisionnel : colonnes Prévisionnel / Part / Disponible omises
  tbl <- env$tableau_conso_budget(dep_syn(), NULL)
  expect_equal(names(tbl), c("Nature des dépenses", "Consommé"))
  expect_equal(tbl$Consommé[3], 1800)  # ligne Total
  # Sans dépenses mais avec prévisionnel : Consommé = 0 (budget non entamé)
  tbl2 <- env$tableau_conso_budget(NULL, rep_syn())
  expect_equal(
    names(tbl2),
    c("Nature des dépenses", "Prévisionnel", "Consommé",
      "Part consommée", "Disponible")
  )
  expect_equal(tbl2$Consommé, c(0, 0, 0))
  expect_equal(tbl2$Disponible, c(2000, 400, 2400))
  expect_equal(tbl2$`Part consommée`, c(0, 0, 0))
  # Rien du tout → NULL
  expect_null(env$tableau_conso_budget(NULL, NULL))
})

test_that("v2 tableau_conso_budget : nature sans prévisionnel (A10)", {
  env <- tbb_v2_charger()
  # Feuille repartition ne couvrant que Fonctionnement : Missions est
  # consommée sans prévisionnel → Prévisionnel = 0 (sémantique D9),
  # Part consommée = NA (« — » au rendu), Disponible négatif.
  rep_part <- tibble::tibble(annee = 2025, type = "Fonctionnement", montant = 2000)
  tbl <- env$tableau_conso_budget(dep_syn(), rep_part)
  idx <- which(tbl$`Nature des dépenses` == "Missions")
  expect_equal(tbl$Prévisionnel[idx], 0)
  expect_true(is.na(tbl$`Part consommée`[idx]))
  expect_equal(tbl$Disponible[idx], -500)
})

test_that("v2 creer_style_part_consommee : rouge > 100 % + barre bornée 0–100 %", {
  env <- tbb_v2_charger()
  style <- env$creer_style_part_consommee()
  rouge <- unname(env$couleurs_depenses$bloque)

  # 65 % : barre de 65 %, pas de rouge
  s65 <- style(0.65, 1)
  expect_null(s65$color)
  expect_match(s65$background, "linear-gradient", fixed = TRUE)
  expect_true(grepl("65.0%", s65$background, fixed = TRUE))

  # 125 % : rouge + barre BORNÉE à 100 %
  s125 <- style(1.25, 1)
  expect_equal(s125$color, rouge)
  expect_true(grepl("100.0%", s125$background, fixed = TRUE))

  # Négatif : rouge, barre à 0 (absente)
  sneg <- style(-0.1, 1)
  expect_equal(sneg$color, rouge)
  expect_null(sneg$background)

  # NA (A10) et 0 : aucun style
  expect_null(style(NA_real_, 1))
  expect_null(style(0, 1))
})

test_that("v2 plot_conso_annuelle : ggplot statique (D5), sans TOTAL", {
  env <- tbb_v2_charger()
  conso <- env$consommation_annuelle(dep_syn())
  p <- env$plot_conso_annuelle(conso, rep_syn())
  expect_true(ggplot2::is_ggplot(p))
  # Pas de colonne « TOTAL » dans le graphe (décision du 26/12/2026) :
  # seules les années réelles sont facettées (la ligne TOTAL reste dans
  # le tableau de synthèse).
  expect_false("TOTAL" %in% p$data$annee)
  # Sans repartition : le graphe se construit aussi (prévisionnel absent)
  p2 <- env$plot_conso_annuelle(conso, NULL)
  expect_true(ggplot2::is_ggplot(p2))
  expect_false("TOTAL" %in% p2$data$annee)
  expect_false("prévisionnel" %in% p2$data$groupe)
})

test_that("v2 plot_conso_annuelle : prévisionnel seul sans dépense", {
  env <- tbb_v2_charger()
  # Aucune dépense mais métadonnées (feuille repartition) : le graphe
  # affiche SEULEMENT le prévisionnel (décision du 26/12/2026).
  p <- env$plot_conso_annuelle(NULL, rep_syn())
  expect_true(ggplot2::is_ggplot(p))
  expect_equal(as.character(unique(p$data$groupe)), "prévisionnel")
  expect_equal(as.character(unique(p$data$type)), "prévisionnel")
  # Ni NULL des deux côtés
  expect_null(env$plot_conso_annuelle(NULL, NULL))
})

test_that("v2 plot_conso_annuelle : thème moderne + grille claire, sans bordure (26/12/2026)", {
  env <- tbb_v2_charger()
  p <- env$plot_conso_annuelle(env$consommation_annuelle(dep_syn()),
                               rep_syn())
  # PAS de bordure sur les segments : l'échange de couleurs
  # (echelle_conso — cyan/pétrole) a supprimé le besoin de délimiter
  # bleu/vert (la bordure blanche envisagée a été écartée).
  expect_null(p$layers[[1]]$aes_params$colour)
  # Barres HORIZONTALES (harmonisation, 26/12/2026) : grille claire sur
  # l'axe des valeurs (x) SEULEMENT ; l'axe catégoriel (y) est éteint.
  expect_identical(p$theme$panel.grid.major.x$colour, "grey90")
  expect_s3_class(p$theme$panel.grid.major.y, "element_blank")
  # Thème moderne (theme_gg_tbb) : ni ticks, ni grille mineure,
  # police Open Sans, légende en BAS.
  expect_s3_class(p$theme$axis.ticks, "element_blank")
  expect_s3_class(p$theme$panel.grid.minor, "element_blank")
  expect_identical(p$theme$text$family, "Open Sans")
  expect_identical(p$theme$legend.position, "bottom")
  # Bandeaux de facettes HORIZONTAUX (angle = 0 — décision 26/12/2026 ;
  # le défaut theme_minimal 90° rognait les libellés).
  expect_identical(p$theme$strip.text.y.left$angle, 0)
})

test_that("v2 graphes : texte global réduit si >= 10 facettes (26/12/2026)", {
  env <- tbb_v2_charger()
  # Helper PUR : seuil >= 10 facettes → base_size réduit (9 au lieu de
  # 12 — retours utilisateur du 26/12/2026).
  expect_equal(env$taille_base_ggplot(9), 12)
  expect_equal(env$taille_base_ggplot(10), 9)
  expect_equal(env$taille_base_ggplot(33), 9)

  # Câblage plot_conso_annuelle : un bandeau par exercice — la taille de
  # base RÉSOLUE du thème (ggplot_build) reflète le seuil.
  conso_an <- function(annees)
    tibble::tibble(annee = annees, nature = "Fonctionnement",
                   reserve = 0, engage = 100, paye = 50, bloque = 0,
                   consomme = 150)
  p10 <- env$plot_conso_annuelle(conso_an(2015:2024), NULL)
  p9 <- env$plot_conso_annuelle(conso_an(2015:2023), NULL)
  expect_equal(ggplot2::ggplot_build(p10)$plot$theme$text$size, 9)
  expect_equal(ggplot2::ggplot_build(p9)$plot$theme$text$size, 12)
})

test_that("v2 tbl_depenses : sans ventilation ni avec", {
  env <- tbb_v2_charger()
  dep <- dep_syn()

  expect_null(env$tbl_depenses(NULL))

  # Sans ventilation : Identifiant, pas de Ventilation
  tbl <- env$tbl_depenses(dep)
  expect_true("Identifiant" %in% names(tbl))
  expect_false("Ventilation" %in% names(tbl))
  expect_equal(tbl$Identifiant[1], "dep_1")

  # Avec ventilation : colonnes Ventilation + notes concaténées.
  # dep_1 : note dépense + note ventilation ; dep_2 : note dépense NA →
  # note de ventilation seule (correctif « NA | note ») ; dep_3 non
  # ventillée : Notes d'origine conservées (correctif NA effacé).
  vent <- tibble::tibble(
    id_depense     = c("dep_1", "dep_2"),
    id_ventilation = c("v1", "v2"),
    notes          = c("note vent", "note vent 2")
  )
  config <- tibble::tibble(
    id_ventilation = c("v1", "v2"),
    rubrique       = c("Rubrique A", "Rubrique B"),
    groupe         = c("g1", "g1"),
    previsionnel   = c(1, 2),
    notes          = c(NA, NA)
  )
  tbl2 <- env$tbl_depenses(dep, vent, config)
  expect_true("Ventilation" %in% names(tbl2))
  expect_equal(tbl2$Ventilation[1], "Rubrique A")
  expect_equal(tbl2$`Notes`[1], "note dep 1  |  note vent")
  expect_equal(tbl2$`Notes`[2], "note vent 2")
  expect_equal(tbl2$`Notes`[3], "note dep 3")
})

test_that("v2 tbl_depenses : colonnes auxiliaires ae/cp/bf/sr exclues (mémoire seule)", {
  env <- tbb_v2_charger()
  dep <- dep_syn()
  # Colonnes auxiliaires de depenses() (ae/cp/bf/sr des MAP — sommes
  # brutes des AE/CP/blocages/réservations, décision du 26/12/2026) :
  # conservées en mémoire mais JAMAIS affichées ni exportées (cf.
  # cols_tbl_depenses).
  dep$ae <- c(1000, NA, 500)
  dep$cp <- c(100, NA, 0)
  dep$bf <- c(0, NA, 50)
  dep$sr <- c(1200, NA, 500)

  # Sans ventilation : contrat figé, ni ae ni cp ni bf ni sr.
  tbl <- env$tbl_depenses(dep)
  expect_false("ae" %in% names(tbl))
  expect_false("cp" %in% names(tbl))
  expect_false("bf" %in% names(tbl))
  expect_false("sr" %in% names(tbl))
  expect_equal(
    names(tbl),
    c("Année", "Description", "Total", "Réservé", "Engagé (non payé)",
      "Payé", "Bloqué", "Nature de la dépense", "Identifiant", "Notes")
  )

  # Avec ventilation : même exclusion + « Ventilation » en suffixe.
  vent <- tibble::tibble(id_depense = "dep_1", id_ventilation = "v1",
                         notes = "note")
  config <- tibble::tibble(id_ventilation = "v1", rubrique = "Rubrique A",
                           groupe = "g1", previsionnel = 1, notes = NA)
  tbl2 <- env$tbl_depenses(dep, vent, config)
  expect_false("ae" %in% names(tbl2))
  expect_false("cp" %in% names(tbl2))
  expect_false("bf" %in% names(tbl2))
  expect_false("sr" %in% names(tbl2))
  expect_equal(names(tbl2), c(names(tbl), "Ventilation"))
})

test_that("v2 slug_projet + nom_export_tableau", {
  env <- tbb_v2_charger()
  expect_equal(env$slug_projet("ANRS 12381 PRINCESSE"), "ANRS_12381_PRINCESSE")
  expect_equal(
    env$slug_projet("Dotations UPC, IRD & INSERM 2026"),
    "Dotations_UPC__IRD___INSERM_2026"
  )
  expect_equal(env$slug_projet("Étudeôle-test"), "Etudeole_test")

  nom <- env$nom_export_tableau("depenses", "csv")
  expect_match(nom, "^tbb_depenses_[0-9]{4}-[0-9]{2}-[0-9]{2}\\.csv$")
  nom2 <- env$nom_export_tableau("depenses", "xlsx", "ANRS 12381 PRINCESSE")
  expect_match(
    nom2,
    "^tbb_depenses_ANRS_12381_PRINCESSE_[0-9]{4}-[0-9]{2}-[0-9]{2}\\.xlsx$"
  )
})

test_that("v2 ecrire_export_tableau : csv2 / xlsx / ods, facteurs en texte", {
  env <- tbb_v2_charger()
  dir <- tempfile("export_test"); dir.create(dir)
  tbl <- tibble::tibble(
    a = c(1.5, 2),
    b = factor(c("x", "y")),
    c = c(NA_real_, 3)
  )

  f_csv <- file.path(dir, "t.csv")
  env$ecrire_export_tableau(tbl, f_csv, "csv")
  lu <- read.csv2(f_csv, stringsAsFactors = FALSE)
  expect_equal(lu$a[1], 1.5)          # décimale « , » relue correctement
  expect_equal(lu$b, c("x", "y"))     # facteur exporté en texte
  expect_true(is.na(lu$c[1]))

  f_x <- file.path(dir, "t.xlsx")
  env$ecrire_export_tableau(tbl, f_x, "xlsx")
  expect_equal(readxl::read_excel(f_x)$b[1], "x")

  f_o <- file.path(dir, "t.ods")
  env$ecrire_export_tableau(tbl, f_o, "ods")
  expect_equal(readODS::read_ods(f_o)$b[1], "x")

  # Table NULL → fichier vide (pas d'erreur) ; format inconnu → erreur
  f_vide <- file.path(dir, "vide.csv")
  env$ecrire_export_tableau(NULL, f_vide, "csv")
  expect_true(file.exists(f_vide))
  expect_error(env$ecrire_export_tableau(tbl, file.path(dir, "t.pdf"), "pdf"))
})

test_that("v2 enregistrer_exports_tableau : chaque handler écrit SON format", {
  # Régression (bug de prod du 26/12/2026 — les TROIS boutons produisaient
  # un fichier ODS) : `fmt` est une promesse évaluée paresseusement — sans
  # force(fmt) dans creer_handler, filename/content lisaient la DERNIÈRE
  # valeur de la boucle au moment du clic (« ods »). On extrait la clôture
  # du handler enregistré (structure shiny : h → renderFunc → {filename,
  # content}) et on vérifie nom ET contenu de chaque format.
  env <- tbb_v2_charger()
  out <- new.env()
  dat <- function() tibble::tibble(a = 1.5, b = "x")
  env$enregistrer_exports_tableau("test", dat, out, function() NULL)
  dir <- tempfile("export_handlers"); dir.create(dir)
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)

  for (fmt in c("csv", "xlsx", "ods")) {
    h <- get(paste0("export_test_", fmt), envir = out)
    e <- environment(get("renderFunc", envir = environment(h)))
    filename <- get("filename", envir = e)
    content <- get("content", envir = e)

    # Nom de fichier = LE bon format (pas tous .ods).
    expect_match(filename(), paste0("\\.", fmt, "$"))

    # Contenu = LE bon format (relu avec le lecteur correspondant).
    target <- file.path(dir, paste0("t.", fmt))
    content(target)
    lu <- switch(fmt,
      csv = read.csv2(target, stringsAsFactors = FALSE),
      xlsx = readxl::read_excel(target),
      ods = readODS::read_ods(target))
    expect_equal(lu$a[1], 1.5)
    expect_equal(lu$b[1], "x")
  }
})

test_that("v2 reactable_std + boutons_export_std : widgets et boutons", {
  env <- tbb_v2_charger()
  rt <- env$reactable_std(tibble::tibble(a = 1:3), colonnes_euro = "a")
  expect_true(inherits(rt, "htmlwidget"))
  expect_true("reactable" %in% class(rt))

  # colonnes_largeur : les largeurs passent dans les définitions de colonnes
  # (colDef width) ; les noms absents du tableau sont filtrés par
  # reactable_std (reactable erroit sur un nom inconnu — cf. colonne
  # « Ventilation » conditionnelle du tableau des dépenses)
  rt2 <- env$reactable_std(
    tibble::tibble(a = 1:3),
    colonnes_largeur = c(a = 80, absente = 50)
  )
  expect_true(inherits(rt2, "htmlwidget"))

  btns <- env$boutons_export_std("depenses")
  html <- as.character(btns)
  expect_match(html, "export_depenses_csv", fixed = TRUE)
  expect_match(html, "export_depenses_xlsx", fixed = TRUE)
  expect_match(html, "export_depenses_ods", fixed = TRUE)
  expect_match(html, "window.print", fixed = TRUE)   # sans cible : page entière
  # icône d'impression (Font Awesome) dans le bouton « Imprimer »
  # (décision utilisateur du 26/12/2026)
  expect_match(html, "fa-print", fixed = TRUE)

  # Avec cible : « Imprimer » n'imprime que le tableau (imprimer_tableau).
  # Les quotes du sélecteur sont échappées par htmltools dans l'attribut
  # onclick (&#39; / &quot;) — le navigateur les décode ; on vérifie donc la
  # présence de l'appel et de la cible, pas le style de quote.
  html2 <- as.character(env$boutons_export_std("depenses", cible = "#depenses_table"))
  expect_true(grepl("imprimer_tableau(", html2, fixed = TRUE))
  expect_true(grepl("#depenses_table", html2, fixed = TRUE))
  expect_false(grepl("window.print", html2, fixed = TRUE))
})

test_that("v2 : slug_projet fonctionne avec uniquement les paquets de l'app", {
  # Régression (exports) : `fixed` (stringr) était appelé SANS espace de
  # noms dans slug_projet. Dans la session de test, stringr est attaché
  # (chunks v1 du harnais → tidyverse) ; dans l'app, stringr n'est PAS
  # attaché (seuls shiny/bslib/readxl/readODS/dplyr/tidyr/ggplot2/reactable
  # le sont) → erreur 500 « impossible de trouver la fonction fixed » au
  # clic sur un export. On évalue donc l'app dans un sous-processus R frais
  # (--vanilla : aucun .Rprofile) — seuls les library() de l'app y sont
  # attachés, comme dans l'application réelle.
  f <- getOption("tbb_v2_fichier")
  skip_if(is.null(f))
  script <- paste0(
    # cwd = répertoire de l'app — comme dans l'application réelle (Shiny
    # exécute app.R avec cwd = répertoire de l'app) : app.R y source
    # « rapport.R » par chemin relatif (E5). test_dir() évalue sinon les
    # tests depuis tests/testthat/ (cwd hérité par le sous-processus).
    "setwd(dirname(", shQuote(f), ")); ",
    # SONDE DE DÉMARRAGE de app.R (trace l'état de Quarto dans le log —
    # voir le bloc E5) : neutralisée ici via l'option du harnais, sinon
    # son message polluerait la sortie capturée de CE test de pureté
    # (slug_projet) — le sous-processus --vanilla n'a pas l'option posée.
    "options(tbb_v2_fichier = ", shQuote(f), "); ",
    "env <- new.env(parent = globalenv()); ",
    # suppressPackageStartupMessages : les messages library() (« Attachement
    # du package », conflits masqués) pollueraient la sortie capturée
    "for (e in parse(", shQuote(f), ")) suppressPackageStartupMessages(eval(e, env)); ",
    'cat(env$slug_projet("ANRS 12381 PRINCESSE"))'
  )
  # Via un fichier temporaire (pas de -e : évite tout problème de citation
  # shell du script, qui contient des quotes).
  sf <- tempfile("tbb_slug_")
  on.exit(unlink(sf), add = TRUE)
  writeLines(script, sf)
  out <- suppressWarnings(system2("Rscript", c("--vanilla", sf),
                                  stdout = TRUE, stderr = TRUE))
  expect_equal(attr(out, "status") %||% 0L, 0L,
               info = paste(out, collapse = "\n"))
  expect_equal(paste(out, collapse = ""), "ANRS_12381_PRINCESSE")
})

# --- Statut de dépense + tags de la colonne « Total » (E1, décision du
# --- 26/12/2026) ------------------------------------------------------------
# statut_depense() : règles métier CALCULÉES APRÈS SIMPLIFICATION (les
# composantes reçues sont celles affichées). Les statuts v1 « exercice
# précédent » / « remboursement » sont écartés (états compensés par la
# simplification). Les rendus (tags colorés, info-bulles) sont vérifiés au
# navigateur ; ici la logique pure + le renderer de cellule.

test_that("v2 est_virtuellement_nul : tolérance demi-centime, NA ≠ nul", {
  env <- tbb_v2_charger()
  expect_equal(env$tolerance_euros, 0.005)
  expect_true(env$est_virtuellement_nul(0.004))
  expect_true(env$est_virtuellement_nul(0))
  expect_false(env$est_virtuellement_nul(0.006))
  expect_false(env$est_virtuellement_nul(NA_real_))
})

test_that("v2 statut_depense : les règles métier (+ pas de statut)", {
  env <- tbb_v2_charger()
  sd <- env$statut_depense
  cd <- env$couleurs_depenses

  # Dépense nulle (gris) — remplace le « totalement payé » accidentel de
  # la v1 (0 == 0)
  s <- sd(0, 0, 0, 0)
  expect_equal(s$label, "Dépense nulle")
  expect_equal(s$couleur, cd$inconnu)

  # Totalement payée (vert — fin du processus)
  s <- sd(0, 0, 100, 0)
  expect_equal(s$label, "Totalement payée")
  expect_equal(s$couleur, cd$paye)

  # Fonds bloqués (rouge) — priorité sur réservé et engagé
  s <- sd(30, 20, 50, 10)
  expect_equal(s$label, "Fonds bloqués")
  expect_equal(s$couleur, cd$bloque)

  # En attente (réservation non soldée) (jaune — vigilance)
  s <- sd(30, 0, 70, 0)
  expect_equal(s$label, "En attente (réservation non soldée)")
  expect_equal(s$couleur, cd$reserve)

  # Engagée, non payée (bleu — point de départ)
  s <- sd(0, 100, 0, 0)
  expect_equal(s$label, "Engagée, non payée")
  expect_equal(s$couleur, cd$engage)

  # Engagée, partiellement payée (MÊME bleu — état intermédiaire)
  s <- sd(0, 100, 40, 0)
  expect_equal(s$label, "Engagée, partiellement payée")
  expect_equal(s$couleur, cd$engage)

  # Solde négatif (gris) — engagement négatif non compensable par la
  # simplification (plus grand que bloque + payé)
  s <- sd(0, -50, 0, 0)
  expect_equal(s$label, "Solde négatif")
  expect_equal(s$couleur, cd$inconnu)

  # Pas de statut (label "" + couleur NA) : total NA (défensif)
  s <- sd(NA_real_, 0, 0, 0)
  expect_equal(s$label, "")
  expect_true(is.na(s$couleur))
  # Pas de statut : réserve négative (total < payé, répartition atypique)
  s <- sd(-10, 0, 100, 0)
  expect_equal(s$label, "")
  expect_true(is.na(s$couleur))
})

test_that("v2 statut_depense : tolérance d'un demi-centime", {
  env <- tbb_v2_charger()
  sd <- env$statut_depense
  # Résidu de 0,4 centime entre total et payé → toujours « Totalement payée »
  expect_equal(sd(0.004, 0, 99.996, 0)$label, "Totalement payée")
  # Résidu de 1 centime → PAS « Totalement payée » → réservé (jaune)
  expect_equal(sd(0.01, 0, 99.99, 0)$label,
               "En attente (réservation non soldée)")
  # Bloqué de 0,4 centime → virtuellement nul → pas « Fonds bloqués »
  expect_equal(sd(0, 49.99, 50, 0.004)$label,
               "Engagée, partiellement payée")
  # Payé de 0,4 centime sur une dépense engagée → « non payée »
  expect_equal(sd(0, 100, 0.004, 0)$label, "Engagée, non payée")
})

test_that("v2 statut_depense : vectorisée (une ligne par dépense)", {
  env <- tbb_v2_charger()
  s <- env$statut_depense(c(0, 30, 0, 0),    # réserve
                          c(0, 0, 100, -5),  # engagé
                          c(100, 70, 0, 0),  # payé
                          c(0, 0, 0, 0))     # bloqué
  expect_equal(s$label,
               c("Totalement payée",
                 "En attente (réservation non soldée)",
                 "Engagée, non payée",
                 "Solde négatif"))
})

test_that("v2 creer_cellule_statut : tag coloré + info-bulle, ou valeur brute", {
  env <- tbb_v2_charger()
  statuts <- list(
    label = c("Totalement payée", ""),
    couleur = c("#228833", NA_character_)
  )
  cellule <- env$creer_cellule_statut(statuts)

  # Avec statut : tag .badge-statut, fond = couleur du statut, texte lisible
  # (fg_lisible — vert payé → blanc, décision du 26/12/2026), libellé en
  # info-bulle native (title), montant NUMÉRIQUE formaté en label_euro
  tag <- cellule(1234.5, 1)
  expect_s3_class(tag, "shiny.tag")
  expect_equal(tag$attribs$class, "badge-statut")
  expect_equal(tag$attribs$title, "Totalement payée")
  expect_match(tag$attribs$style, "background-color: #228833")
  expect_match(tag$attribs$style, "color: #ffffff")
  expect_equal(as.character(tag$children[[1]]), "1 234,50 €")

  # Sans statut : valeur numérique formatée en label_euro (pas de tag)
  expect_equal(cellule(99.9, 2), "99,90 €")

  # Cellule DÉJÀ formatée pour l'affichage (chaîne label_euro — décision
  # du 26/12/2026) : reprise telle quelle, avec ou sans statut
  tag2 <- cellule("1 234,50 €", 1)
  expect_equal(as.character(tag2$children[[1]]), "1 234,50 €")
  expect_equal(cellule("99,90 €", 2), "99,90 €")
})

test_that("v2 creer_style_surbrillance : non-nuls détectés en numérique ET en chaînes label_euro", {
  env <- tbb_v2_charger()
  style <- env$creer_style_surbrillance("#eeeeee")

  # numérique (comportement historique) : 0 et NA non surbrillés
  expect_null(style(0, 1))
  expect_null(style(NA_real_, 1))
  expect_equal(style(12.5, 1), list(background = "#eeeeee",
                                    fontWeight = "bold"))

  # chaînes label_euro (décision du 26/12/2026) : « 0,00 € » et « — »
  # (marqueurs du vide et du zéro) non surbrillés ; montants non nuls
  # (y compris négatifs) surbrillés
  expect_null(style("0,00 €", 1))
  expect_null(style("—", 1))
  expect_equal(style("1 234,50 €", 1), list(background = "#eeeeee",
                                            fontWeight = "bold"))
  expect_equal(style("-20,51 €", 1), list(background = "#eeeeee",
                                          fontWeight = "bold"))
})

test_that("v2 style_rouge_negatif : rouge du thème sur les négatifs (chaînes label_euro et numériques)", {
  env <- tbb_v2_charger()
  style <- env$style_rouge_negatif()
  rouge <- list(color = unname(env$couleurs_depenses$bloque))

  # chaînes label_euro : le signe moins préfixe la chaîne -> rouge
  expect_equal(style("-3 374,00 €", 1), rouge)
  expect_equal(style("-0,50 €", 1), rouge)
  # positifs / zéro / vide : pas de style
  expect_null(style("150,00 €", 1))
  expect_null(style("0,00 €", 1))
  expect_null(style("—", 1))
  expect_null(style(NA_character_, 1))

  # numériques : value < 0 -> rouge
  expect_equal(style(-3374, 1), rouge)
  expect_null(style(150, 1))
  expect_null(style(0, 1))
  expect_null(style(NA_real_, 1))
})

test_that("v2 style_rouge_negatif(gris_si_nul = TRUE) : zéros grisés, négatifs toujours rouges", {
  env <- tbb_v2_charger()
  style <- env$style_rouge_negatif(gris_si_nul = TRUE)
  rouge <- list(color = unname(env$couleurs_depenses$bloque))
  gris  <- list(color = "#9a938c")

  # chaînes label_euro : négatif -> rouge (priorité) ; « 0,00 € » -> gris ;
  # positif / vide -> pas de style
  expect_equal(style("-3 374,00 €", 1), rouge)
  expect_equal(style("0,00 €", 1), gris)
  expect_null(style("150,00 €", 1))
  expect_null(style("—", 1))
  expect_null(style(NA_character_, 1))

  # numériques : value < 0 -> rouge ; value == 0 -> gris ; positif -> NULL
  expect_equal(style(-3374, 1), rouge)
  expect_equal(style(0, 1), gris)
  expect_null(style(150, 1))
  expect_null(style(NA_real_, 1))
})

test_that("v2 reactable_std : paramètre styles (composition gras + rouge si négatif)", {
  env <- tbb_v2_charger()
  tbl <- tibble::tibble(
    Exercice = c(2025L, 2026L),
    Total = c(70, -3374),
    `Réservé` = c(0, 100),
    `Engagé (non payé)` = c(0, -3374)
  )
  # « Total » cumule gras (colonnes_grasses) et rouge si négatif (styles) ;
  # « Réservé » cumule surbrillance des non-nuls et rouge ; « Engagé » :
  # rouge seul.
  rt <- env$reactable_std(
    tbl,
    colonnes_grasses = c("Exercice", "Total"),
    surbrillance_non_nul = c(`Réservé` = "#DDCC77"),
    styles = list(
      Total = env$style_rouge_negatif(),
      `Réservé` = env$style_rouge_negatif(),
      `Engagé (non payé)` = env$style_rouge_negatif()
    )
  )
  expect_s3_class(rt, "reactable")
  # RÉGRESSION (closure en boucle + évaluation PARESSEUSE des arguments —
  # bug du 26/12/2026 : `fragments` réaffecté à chaque itération de la
  # boucle, la closure composée lisait sa DERNIÈRE valeur au rendu —
  # styles vides ou uniformes). Chaque colonne doit recevoir SES fragments
  # à elle. On inspecte les styles ÉVALUÉS stockés dans le widget
  # (att$columns[[i]]$style = liste de listes CSS, une par ligne).
  att <- rt$x$tag$attribs
  styles_col <- function(id)
    att$columns[[which(vapply(att$columns,
                              function(c) c$id == id, logical(1)))]]$style
  # Exercice (fragment unique : gras)
  expect_equal(styles_col("Exercice")[[1]]$fontWeight, "bold")
  # Total (2 fragments : gras + rouge) : gras SUR TOUTES les lignes,
  # rouge SEULEMENT sur la ligne négative ; PAS de background (la
  # surbrillance n'est pas demandée sur « Total » — un background
  # trahirait les fragments d'une AUTRE colonne)
  st <- styles_col("Total")
  expect_equal(st[[1]]$fontWeight, "bold")
  expect_null(st[[1]]$color)
  expect_null(st[[1]]$background)
  expect_equal(st[[2]]$fontWeight, "bold")
  expect_equal(st[[2]]$color, unname(env$couleurs_depenses$bloque))
  # Réservé (2 fragments : surbrillance + rouge) : zéro → pas de style
  # (gris_si_nul FALSE) ; non nul → fond pastel + gras
  st_r <- styles_col("Réservé")
  expect_length(st_r[[1]], 0)
  expect_equal(st_r[[2]]$background, env$teinte_cellule("#DDCC77"))
  expect_equal(st_r[[2]]$fontWeight, "bold")
  # Engagé (1 fragment : rouge) — DERNIÈRE colonne de la boucle ici :
  # avec le bug, les colonnes précédentes hériteraient de SES fragments
  st_e <- styles_col("Engagé (non payé)")
  expect_length(st_e[[1]], 0)
  expect_equal(st_e[[2]]$color, unname(env$couleurs_depenses$bloque))
})

test_that("v2 creer_cellule_lien_description : lien cliquable vers la modale", {
  env <- tbb_v2_charger()
  tbl <- tibble::tibble(
    Description = c("Mission Dakar", NA_character_),
    Identifiant = c("map_dplt_251241", "dep_2")
  )
  cellule <- env$creer_cellule_lien_description(tbl)

  # Lien <a> SANS href (pas d'action par défaut — reactR/React ignore
  # `return false`, cf. commentaire du renderer) : classe .description-lien
  # (curseur pointeur via CSS) + onclick ->
  # Shiny.setInputValue('depense_clic', <id>, priorité event)
  tag <- cellule("Mission Dakar", 1)
  expect_s3_class(tag, "shiny.tag")
  expect_equal(tag$name, "a")
  expect_equal(tag$attribs$class, "description-lien")
  expect_null(tag$attribs$href)
  expect_match(tag$attribs$onclick, "depense_clic")
  expect_match(tag$attribs$onclick, "map_dplt_251241")
  expect_match(tag$attribs$onclick, "priority: 'event'")
  expect_equal(as.character(tag$children[[1]]), "Mission Dakar")

  # Description NA -> « — » (lien conservé, l'id existe)
  tag2 <- cellule(NA, 2)
  expect_equal(tag2$name, "a")
  expect_equal(as.character(tag2$children[[1]]), "—")

  # Identifiant NA -> valeur brute (pas de lien)
  tbl3 <- tibble::tibble(Description = "x", Identifiant = NA_character_)
  c3 <- env$creer_cellule_lien_description(tbl3)
  expect_equal(c3("x", 1), "x")

  # Colonne Identifiant absente -> valeur brute
  tbl4 <- tibble::tibble(Description = "y")
  c4 <- env$creer_cellule_lien_description(tbl4)
  expect_equal(c4("y", 1), "y")
})

test_that("v2 rubrique_depense : jointure id_depense -> rubrique", {
  env <- tbb_v2_charger()
  vent <- tibble::tibble(id_ventilation = c("V1", "V2"),
                         id_depense = c("map_1", "map_2"),
                         notes = c("", ""))
  config <- tibble::tibble(id_ventilation = c("V1", "V2"),
                           rubrique = c("Rubrique A", "Rubrique B"),
                           groupe = c("g", "g"),
                           previsionnel = c(0, 0), notes = c("", ""))
  expect_equal(env$rubrique_depense("map_1", vent, config), "Rubrique A")
  expect_equal(env$rubrique_depense("map_2", vent, config), "Rubrique B")
  # dépense absente de la ventilation -> NULL
  expect_null(env$rubrique_depense("map_999", vent, config))
  # pas de fichier de ventilation -> NULL
  expect_null(env$rubrique_depense("map_1", NULL, config))
  expect_null(env$rubrique_depense("map_1", vent, NULL))
  # rubrique vide -> NULL
  config2 <- config
  config2$rubrique[1] <- ""
  expect_null(env$rubrique_depense("map_1", vent, config2))
})

test_that("v2 modale_depense : sections par source + id inconnu", {
  env <- tbb_v2_charger()
  dep <- tibble::tibble(
    nature = c("Fonctionnement", "Personnel"),
    annee = c(2020, 2025),
    id = c("map_251241", "rh_3"),
    description = c("Mission Dakar", "Salaires"),
    reserve = c(0, 100), engage = c(-3374, 0), paye = c(0, 50),
    bloque = c(0, 0),
    ae = c(-3374, NA_real_), cp = c(0, NA_real_),
    bf = c(0, NA_real_), sr = c(0, NA_real_),
    notes = c("", ""), montant = c(-3374, 150)
  )
  inter <- tibble::tibble(
    id = c("map_251241", "map_251241"), annee = c(2020, 2021),
    nature = c("Fonctionnement", "Fonctionnement"),
    cfi = c("196CVN", "—"), eotp = c("—", "196CVN"),
    description = c("", ""), notes = c("", ""),
    reserve = c(0, 0), engage = c(-3374, 0), paye = c(0, 0), bloque = c(0, 0),
    ae = c(-3374, 0), cp = c(0, 0), bf = c(0, 0), sr = c(0, 0)
  )
  map_brut <- tibble::tibble(
    id = "251241", Exercice = 2020,
    `Nature de dépenses` = "Fonctionnement",
    `AE consommés` = -3374, `CP consommés` = 0,
    `Solde réservations` = 0, `Blocage de fond` = 0,
    `Dépl. : N° déplacement` = "DPL1",
    `Cde achat : Num pièce` = "CDE1", `Résa : Texte` = "résa",
    `Fact : Num pièce FI` = "FI1"
  )
  # MAP : badge source, auxiliaires (une ligne), répartition stylée, lignes
  # brutes, négatif en rouge, tag de statut Total (solde négatif), croix de
  # fermeture, ligne de synthèse, mini-tuiles des composantes
  html <- as.character(env$modale_depense(dep, "map_251241", inter, map_brut))
  expect_match(html, "modale-badge")
  expect_match(html, "Auxiliaires \\(valeurs brutes\\)")
  expect_match(html, "AE consommés")   # auxiliaires sur une ligne
  expect_match(html, "Répartition par compte")
  expect_match(html, "Lignes brutes MAP")
  expect_match(html, "DPL1")           # contenu des lignes brutes MAP
  expect_match(html, "modale-rouge")   # négatif en rouge
  expect_match(html, "badge-statut")   # tag de statut Total
  expect_match(html, "Solde négatif")  # libellé du statut (info-bulle)
  # Disposition compacte (décision du 26/12/2026)
  expect_match(html, "modale-fermer-haut")     # croix haut droite
  expect_match(html, "modale-resume")          # ligne de synthèse
  expect_match(html, "modale-composantes")     # mini-tuiles composantes
  expect_match(html, "modale-titre-section")   # titres sous-section (style sidebar)
  expect_match(html, "modale-brutes")          # lignes brutes compactes
  # Composantes SANS simplification modifiée -> UNE seule ligne de tuiles
  expect_equal(lengths(regmatches(html, gregexpr("modale-composantes", html,
                                                  fixed = TRUE))), 1)
  # Métadonnées · Personnel : badge + lignes brutes, PAS d'auxiliaires
  pers <- tibble::tibble(id = "3", annee = 2025, description = "Salaires",
                         reserve = 100, paye = 50, notes = "")
  html2 <- as.character(env$modale_depense(dep, "rh_3", NULL, NULL, pers))
  expect_match(html2, "Métadonnées · Personnel")
  expect_match(html2, "Lignes brutes — personnel")
  # Pas d'auxiliaires pour les métadonnées (section + colonnes AE/CP).
  expect_false(grepl("Auxiliaires", html2, fixed = TRUE))
  expect_false(grepl("AE consommés", html2, fixed = TRUE))
  # id inconnu -> NULL (défensif)
  expect_null(env$modale_depense(dep, "inconnu_999"))
})

test_that("v2 modale_depense : lignes brutes SIFAC (toutes colonnes) + MAP (hors colonnes internes)", {
  env <- tbb_v2_charger()

  # SIFAC : la section « Lignes brutes SIFAC » présente TOUTES les colonnes
  # du fichier importé (y compris une colonne non pipeline), dans le
  # conteneur défilant.
  dep <- tibble::tibble(
    nature = "Fonctionnement", annee = 2025, id = "sifac_F1",
    description = "T1 / L1 / 601", reserve = 0, engage = 100, paye = 50,
    bloque = 0, ae = 150, cp = 50, bf = NA_real_, sr = NA_real_,
    notes = "CFI : H02R196", montant = 150)
  sifac_brut <- tibble::tibble(
    `Numéro de flux` = c("F1", "F1"),
    `Nom du tiers` = c("T1", "T1"),
    `Montant engagé HTR` = c(100, 50),
    `Montant payé HTR` = c(30, 20),
    `Colonne specifique` = c("oui", "non"))
  html <- as.character(env$modale_depense(dep, "sifac_F1", NULL, NULL, NULL,
                                          NULL, sifac_brut))
  expect_match(html, "Lignes brutes SIFAC")
  expect_match(html, "Colonne specifique")  # toutes les colonnes du fichier
  expect_match(html, "modale-defile")       # conteneur défilant horizontal
  expect_match(html, "Montant engagé HTR")

  # MAP : toutes les colonnes du FICHIER, hors colonnes INTERNES ajoutées
  # par nettoyer_map (clés / champs extraits).
  dep2 <- tibble::tibble(
    nature = "Achat", annee = 2020, id = "map_cmde_X",
    description = "Cde", reserve = 15, engage = 70, paye = 80, bloque = 0,
    ae = 150, cp = 80, bf = 0, sr = 15, notes = "", montant = 165)
  map_brut <- tibble::tibble(
    id = "cmde_X", type_depense = "commande", dplt = "-", cmde = "X",
    fact = "-", e_matricule = "-", e_nom = "-", e_deplacement = "-",
    Exercice = 2020, `Nature de dépenses` = "Achat",
    `AE consommés` = 150, `Colonne fichier` = "brute")
  html2 <- as.character(env$modale_depense(dep2, "map_cmde_X", NULL, map_brut))
  expect_match(html2, "Lignes brutes MAP")
  expect_match(html2, "Colonne fichier")   # colonne du fichier présente
  expect_false(grepl("type_depense", html2, fixed = TRUE))  # interne exclue
  expect_false(grepl("e_matricule", html2, fixed = TRUE))   # interne exclue
})

test_that("v2 table_modale : garde logique (colonnes vides) + conteneur défilant", {
  env <- tbb_v2_charger()
  # Colonne logique NA (vide en Excel) : ne doit PAS planter (label_euro)
  # et doit être enveloppée dans .modale-defile (défilement horizontal).
  df <- tibble::tibble(Montant = as.logical(NA), Txt = "x")
  h <- env$table_modale(df, euros = "Montant")
  expect_s3_class(h, "shiny.tag")
  expect_equal(h$name, "div")
  expect_equal(h$attribs$class, "modale-defile")
  # La table interne est bien présente
  expect_equal(h$children[[1]]$name, "table")
  expect_match(as.character(h), "—") # NA logique -> « — »
})

test_that("v2 statuts_colonne_total : aligné sur les colonnes de tbl_depenses", {
  env <- tbb_v2_charger()
  tbl <- tibble::tibble(
    `Total` = c(200, 100),
    `Réservé` = c(0, 30),
    `Engagé (non payé)` = c(0, 0),
    `Payé` = c(200, 70),
    `Bloqué` = c(0, 0)
  )
  ts <- env$statuts_colonne_total(tbl)
  expect_equal(ts$colonne, "Total")
  expect_equal(ts$label,
               c("Totalement payée", "En attente (réservation non soldée)"))
  expect_equal(ts$couleur,
               c(env$couleurs_depenses$paye, env$couleurs_depenses$reserve))
})
# --- Filtres globaux + modale compacte (décision du 26/12/2026) -------------

test_that("v2 filtres Détail des dépenses : source_depense / ids_cfi_eotp / filtrer_tbl_depenses", {
  env <- tbb_v2_charger()

  # source_depense : préfixe -> source (rh_/dep_ regroupés « Métadonnées »)
  expect_equal(env$source_depense("map_x"), "MAP")
  expect_equal(env$source_depense("sifac_x"), "SIFAC")
  expect_equal(env$source_depense("rh_x"), "Métadonnées")
  expect_equal(env$source_depense("dep_x"), "Métadonnées")
  expect_equal(env$source_depense("zzz_x"), "—")

  tbl <- tibble::tibble(
    `Année` = c(2020, 2021, 2020),
    Description = c("A", "B", "C"),
    Total = c(100, 200, 300),
    `Réservé` = c(0, 0, 0),
    `Engagé (non payé)` = c(100, 200, 300),
    `Payé` = c(0, 0, 0),
    `Bloqué` = c(0, 0, 0),
    `Nature de la dépense` = c("Fonct.", "Fonct.", "RH"),
    Identifiant = c("map_1", "sifac_2", "dep_3"),
    Notes = c("", "", ""),
    Ventilation = c("Rub1", NA, "Rub1")
  )

  # ids_cfi_eotp : sentinelle « __tous__ » -> NULL (pas de restriction)
  inter <- tibble::tibble(id = c("map_1", "sifac_2", "dep_3"),
                          cfi = c("C1", "C1", "C2"),
                          eotp = c("E1", "E2", "E2"))
  expect_null(env$ids_cfi_eotp(inter, "__tous__", "__tous__"))
  expect_equal(env$ids_cfi_eotp(inter, "C1"), c("map_1", "sifac_2"))
  expect_equal(env$ids_cfi_eotp(inter, eotp = "E2"), c("sifac_2", "dep_3"))
  expect_equal(env$ids_cfi_eotp(inter, "C1", "E2"), "sifac_2")
  expect_null(env$ids_cfi_eotp(NULL, "C1"))

  # filtrer_tbl_depenses : chaque critère + sentinelles
  f <- function(...) env$filtrer_tbl_depenses(tbl, list(...))
  expect_equal(nrow(f()), 3)  # liste vide = pas de filtre
  expect_equal(nrow(f(annee = "2020")), 2)
  expect_equal(nrow(f(nature = "RH")), 1)
  expect_equal(nrow(f(source = "SIFAC")), 1)
  expect_equal(nrow(f(rubrique = "Rub1")), 2)
  expect_equal(nrow(f(rubrique = "__non_ventilees__")), 1)
  # statut : les 3 lignes sont « Engagée, non payée » (engage > 0, payé nul)
  st <- env$statut_depense(tbl$`Réservé`, tbl$`Engagé (non payé)`,
                           tbl$`Payé`, tbl$`Bloqué`)
  expect_equal(st$label[[1]], "Engagée, non payée")
  expect_equal(nrow(f(statut = "Engagée, non payée")), 3)
  # restriction par identifiants (CFI/eOTP via ids_cfi_eotp)
  expect_equal(nrow(env$filtrer_tbl_depenses(tbl, list(), c("map_1"))), 1)

  # UI : un select par critère présent ; la rubrique n'apparaît que si la
  # colonne Ventilation existe ; option « Tous » présente.
  ui <- as.character(env$filtres_depenses_ui(tbl, inter))
  for (id in c("filtre_annee", "filtre_nature", "filtre_cfi", "filtre_eotp",
               "filtre_statut", "filtre_source", "filtre_rubrique"))
    expect_match(ui, id, fixed = TRUE)
  expect_match(ui, "Tous")
  # RÉGRESSION (bug du 26/12/2026, même famille que filtres_affectation_ui) :
  # le garde-fou « Tous » testait names() (libellés) au lieu des valeurs →
  # doublon d'options « __tous__ » pour statut / rubrique. Un select = UNE
  # option « __tous__ » : 7 selects → 7 occurrences.
  n_tous <- lengths(regmatches(ui, gregexpr('value="__tous__"', ui)))[[1]]
  expect_equal(n_tous, 7)
  tbl_sans_vent <- tbl |> dplyr::select(-Ventilation)
  ui2 <- as.character(env$filtres_depenses_ui(tbl_sans_vent, inter))
  expect_false(grepl("filtre_rubrique", ui2, fixed = TRUE))
  # sans la colonne Ventilation : 6 selects → 6 occurrences
  n_tous2 <- lengths(regmatches(ui2, gregexpr('value="__tous__"', ui2)))[[1]]
  expect_equal(n_tous2, 6)
})

test_that("v2 modale_depense : note de ventilation (style Note, juste après) + deux lignes de tuiles si simplification", {
  env <- tbb_v2_charger()
  dep <- tibble::tibble(
    nature = "Fonctionnement", annee = 2025, id = "map_x",
    description = "D", reserve = 0, engage = 0, paye = 50, bloque = 0,
    ae = 100, cp = 50, bf = 0, sr = 0, notes = "Note interne",
    montant = 50)
  # AVANT simplification : engage = -100 (report), payé = 150 ; APRÈS :
  # engage = 0, payé = 50 -> la simplification a corrigé le report.
  inter <- tibble::tibble(
    id = "map_x", annee = 2025, nature = "Fonctionnement",
    cfi = "—", eotp = "—", description = "", notes = "",
    reserve = 0, engage = -100, paye = 150, bloque = 0,
    ae = 100, cp = 50, bf = 0, sr = 0)
  vent <- tibble::tibble(id_ventilation = "V1", id_depense = "map_x",
                         notes = "Note de ventilation")
  config <- tibble::tibble(id_ventilation = "V1", rubrique = "Rubrique A",
                           groupe = "G", previsionnel = 1000, notes = "")
  html <- as.character(env$modale_depense(dep, "map_x", inter,
                                          vent = vent, config = config))
  # Note de ventilation : MÊME style que le champ Note (.note-explicative)
  # et placée JUSTE APRÈS (décision utilisateur du 26/12/2026).
  expect_match(html, "Note de ventilation")
  pos_note <- regexpr("Note interne", html)[1]
  pos_vent <- regexpr("Note de ventilation", html)[1]
  expect_gt(pos_note, 0)
  expect_gt(pos_vent, pos_note)
  # Rubrique dans la ligne de synthèse
  expect_match(html, "Rubrique A")
  # Simplification modifiant des valeurs -> DEUX lignes de tuiles
  expect_equal(lengths(regmatches(html,
                                  gregexpr("modale-composantes", html,
                                           fixed = TRUE))), 2)
  expect_match(html, "Sans simplification")
  expect_match(html, "Avec simplification")
})

test_that("v2 modale_depense : colonnes clés des lignes brutes en premier (MAP / SIFAC)", {
  env <- tbb_v2_charger()
  dep <- tibble::tibble(
    nature = "Fonctionnement", annee = 2025, id = "map_x",
    description = "D", reserve = 0, engage = 0, paye = 0, bloque = 0,
    ae = 5, cp = 0, bf = 0, sr = 0, notes = "", montant = 5)
  map_brut <- tibble::tibble(
    id = "x", `Résa : Texte` = "r", `Exercice` = 2025,
    `CF - Code` = "H02R196", `eOTP : Code` = "E1",
    `AE consommés` = 5, `CP consommés` = 0,
    `Solde réservations` = 0, `Blocage de fond` = 0)
  html <- as.character(env$modale_depense(dep, "map_x", NULL, map_brut))
  # Unique table (lignes brutes) : exercice, CFI, eOTP puis les composantes
  # brutes en premier (décision du 26/12/2026).
  entetes <- regmatches(html, gregexpr("<th>[^<]*</th>", html))[[1]]
  expect_equal(head(entetes, 7),
               paste0("<th>", c("Exercice", "CF - Code", "eOTP : Code",
                                "AE consommés", "CP consommés",
                                "Solde réservations", "Blocage de fond"),
                      "</th>"))

  dep2 <- tibble::tibble(
    nature = "Fonctionnement", annee = 2025, id = "sifac_F1",
    description = "D", reserve = 0, engage = 0, paye = 0, bloque = 0,
    ae = NA_real_, cp = NA_real_, bf = NA_real_, sr = NA_real_,
    notes = "", montant = 0)
  sifac_brut <- tibble::tibble(
    `Numéro de flux` = "F1", `Nom du tiers` = "T",
    `Date initiale de l'engagement` = as.POSIXct("2025-03-01", tz = "UTC"),
    `Centre fin.` = "H02R196", `Elément d'OTP` = NA_character_,
    `Montant engagé HTR` = 10, `Montant payé HTR` = 0)
  html2 <- as.character(env$modale_depense(dep2, "sifac_F1", NULL,
                                           sifac_brut = sifac_brut))
  entetes2 <- regmatches(html2, gregexpr("<th>[^<]*</th>", html2))[[1]]
  # Date d'engagement, centre fin., élément d'OTP puis les deux montants.
  expect_equal(head(entetes2, 5),
               paste0("<th>", c("Date initiale de l'engagement",
                                "Centre fin.", "Elément d'OTP",
                                "Montant engagé HTR", "Montant payé HTR"),
                      "</th>"))
})

test_that("v2 modale_depense : répartition par compte — tag Total + fonds colorés + AE/CP (MAP)", {
  env <- tbb_v2_charger()
  dep <- tibble::tibble(
    nature = "Fonctionnement", annee = 2025, id = "map_x",
    description = "D", reserve = 0, engage = 50, paye = 0, bloque = 0,
    ae = 50, cp = 0, bf = 0, sr = 0, notes = "", montant = 50)
  inter <- tibble::tibble(
    id = "map_x", annee = c(2025, 2025), nature = c("F", "F"),
    cfi = c("C1", "C2"), eotp = c("—", "—"), description = "", notes = "",
    reserve = c(0, 0), engage = c(100, -50), paye = c(0, 0), bloque = c(0, 0),
    ae = c(100, -50), cp = c(0, 0), bf = c(0, 0), sr = c(0, 0))
  html <- as.character(env$modale_depense(dep, "map_x", inter))
  # Total : tags de statut (statuts par ligne : « Engagée, non payée » /
  # « Solde négatif »).
  expect_match(html, "badge-statut")
  expect_match(html, "Engagée, non payée")
  expect_match(html, "Solde négatif")
  # Composantes non nulles : fond clair de leur couleur (style inline).
  expect_match(html, "background-color: #")
  # Colonnes AE / CP consommés ajoutées (source MAP).
  expect_match(html, "AE consommés")
  expect_match(html, "CP consommés")
})

test_that("v2 table_modale : colonnes riches en texte élargies (min-width)", {
  env <- tbb_v2_charger()
  df <- tibble::tibble(
    Court = c("ab", "cd"),
    Long = c(strrep("x", 40), "y"),
    Montant = c(1000, 2000)
  )
  h <- as.character(env$table_modale(df, euros = "Montant"))
  th <- regmatches(h, gregexpr("<th[^>]*>[^<]*</th>", h))[[1]]
  expect_length(th, 3)
  # Colonne à texte long (40 car. > seuil) : largeur minimale proportionnelle
  # (plafonnée à 34ch).
  expect_match(grep("Long", th, value = TRUE), "min-width: 34ch")
  # Colonne courte : largeur naturelle (pas de min-width).
  expect_false(grepl("min-width", grep("Court", th, value = TRUE),
                     fixed = TRUE))
  # Colonne en euros : exclue de l'élargissement.
  expect_false(grepl("min-width", grep("Montant", th, value = TRUE),
                     fixed = TRUE))
  # La table reste dans le conteneur défilant.
  expect_match(h, "modale-defile")
})

test_that("v2 pied_modale_depense : bouton Imprimer (impression navigateur) + Fermer", {
  env <- tbb_v2_charger()
  pied <- env$pied_modale_depense()
  html <- as.character(pied)
  # Bouton « Imprimer » (E5.4) : impression navigateur via le JS
  # imprimer_modale (défini dans tags$head) — PAS de rendu serveur.
  # Libellé/icône alignés sur les autres boutons d'impression de l'app
  # (décision utilisateur du 26/12/2026 — ex-« Télécharger en PDF »).
  expect_match(html, ">\\s*Imprimer\\s*<")
  expect_match(html, 'onclick="imprimer_modale\\(\\)"')
  expect_match(html, "fa-print")
  # Bouton « Fermer » compact, fermeture Bootstrap native.
  expect_match(html, "modale-fermer-bas", fixed = TRUE)
  expect_match(html, 'data-bs-dismiss="modal"')
  expect_match(html, ">Fermer<", fixed = TRUE)
  # Le JS imprimer_modale est bien dans le <head> de l'UI.
  rt <- htmltools::renderTags(env$ui)
  tete <- paste(rt$head, collapse = "\n")
  expect_match(tete, "function imprimer_modale", fixed = TRUE)
  # Régression prod du 26/12/2026 : Shiny Server injecte son client JS
  # avant la PREMIÈRE occurrence de « </head> » dans la réponse — un
  # littéral « </head> » dans un script inline faisait tomber l'injection
  # DANS la chaîne document.write (script coupé en avance par le
  # « </script> » injecté + JS affiché en texte). Les document.write
  # d'impression emploient donc la forme échappée « <\/head> » (valeur JS
  # inchangée). Inobservable en local (runApp n'injecte rien).
  expect_false(grepl("</head><body>", tete, fixed = TRUE),
               label = "pas de littéral </head><body> dans les scripts inline")
  expect_true(grepl("<\\/head><body>", tete, fixed = TRUE),
              label = "forme échappée <\\/head> présente (document.write)")
  # AUCUN format d'impression forcé (décision utilisateur du
  # 26/12/2026) : plus de règle CSS « @page » (avec size orienté paysage)
  # dans le CSS injecté — l'utilisateur choisit l'orientation/marges dans
  # la fenêtre d'impression. Le déploiement des tables défilantes reste de
  # la partie. (NB : le commentaire JS mentionne « A4 landscape » pour
  # expliquer le retrait — d'où la vérification sur « @page », absent de
  # tout le fichier.)
  expect_false(grepl("@page", tete, fixed = TRUE),
               label = "pas de règle @page (format non forcé)")
  expect_match(tete, "overflow: visible", fixed = TRUE)
})

test_that("v2 Debug (D11) : page, onglet navbar et outputs serveur", {
  # Onglet « Debug » (diagnostic TEMPORAIRE de Quarto sur le serveur —
  # erreur 500 sur l'export PDF, 26/12/2026) : page construite, onglet
  # présent dans la navbar (jamais masqué — absent du JS CLES) et outputs
  # serveur rendus sans erreur.
  env <- tbb_v2_charger()

  # page_debug() : construction UI sans erreur, avec les trois zones.
  x <- env$page_debug()
  expect_s3_class(x, "shiny.tag")
  html <- as.character(x)
  expect_match(html, "debug_env", fixed = TRUE)
  expect_match(html, "debug_recherche", fixed = TRUE)
  expect_match(html, "debug_tester", fixed = TRUE)

  # L'onglet « Debug » est bien dans la navbar (attribut data-value du
  # lien d'onglet — présent dans le HTML statique, contrairement à
  # role="tab" ajouté au runtime).
  rt <- htmltools::renderTags(env$ui)
  corps <- paste(rt$html, collapse = "\n")
  expect_match(corps, 'data-value="Debug"', fixed = TRUE)

  # Outputs serveur : rendu sans erreur ; le bouton de test d'exécution
  # déclenche l'observateur (test_quarto non NULL — Quarto trouvé ou non,
  # le résultat est tracé dans tous les cas).
  shiny::testServer(env$server, {
    session$flushReact()   # échauffement (course « init »)
    w <- local({
      old <- getOption("shiny.allowoutputreads")
      options(shiny.allowoutputreads = TRUE)
      on.exit(options(shiny.allowoutputreads = old), add = TRUE)
      list(
        e = tryCatch(output[["debug_env"]], error = function(e) NULL),
        r = tryCatch(output[["debug_recherche"]], error = function(e) NULL)
      )
    })
    expect_false(is.null(w$e))
    expect_false(is.null(w$r))
    session$setInputs(debug_tester = 1)
    session$flushReact()
    expect_false(is.null(test_quarto()))
  })
})
