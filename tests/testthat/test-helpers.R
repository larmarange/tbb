# Tests de caractérisation — helpers UI extraits en B.1/B.2, migés en C5/D4
# (reactable_std, boutons_export_std, ecrire_export_tableau, value_box_std,
# slug_projet).

test_that("reactable_std : reactable paginé, recherche et interface en français", {
  dat <- tibble::tibble(Année = c(2025L, 2026L), Total = c(1234.5, 678.9), Nom = c("a", "b"))
  rt <- reactable_std(dat,
    colonnes_euro = "Total",
    colonnes_grasses = c("Année", "Total")
  )
  expect_s3_class(rt, "reactable")
  expect_s3_class(rt, "htmlwidget")
  att <- rt$x$tag$attribs
  # pagination native (corrige l'ancien pageLength = 100000)
  expect_equal(att$defaultPageSize, 25)
  expect_setequal(att$pageSizeOptions, c(10, 25, 50, 100))
  expect_true(att$searchable)
  # interface en français
  expect_equal(att$language$searchPlaceholder, "Rechercher")
  expect_equal(att$language$noData, "Aucune donnée")
  # mises en forme par colonne (cherchées par `id`, la liste est positionnelle)
  col_def <- function(id) att$columns[[which(vapply(att$columns, function(c) c$id == id, logical(1)))]]
  expect_equal(col_def("Total")$style$fontWeight, "bold")          # gras + euro
  expect_s3_class(col_def("Total")$format$cell, "colFormat")       # montant
  expect_equal(col_def("Année")$style$fontWeight, "bold")          # gras seul
  expect_null(col_def("Année")$format)
  expect_null(col_def("Nom")$style)                                # sans mise en forme
  expect_null(col_def("Nom")$format)
})

test_that("boutons_export_std : CSV/Excel/ODS + impression navigateur", {
  html <- as.character(boutons_export_std("demo"))
  expect_true(grepl("export_demo_csv", html, fixed = TRUE))
  expect_true(grepl("export_demo_xlsx", html, fixed = TRUE))
  expect_true(grepl("export_demo_ods", html, fixed = TRUE))
  expect_true(grepl("window.print()", html, fixed = TRUE))         # bouton Imprimer
  # libellés visibles (les ids sont en minuscules ; les libellés majuscules
  # n'apparaissent que comme texte des boutons)
  expect_true(grepl("CSV", html, fixed = TRUE))
  expect_true(grepl("Excel", html, fixed = TRUE))
  expect_true(grepl("ODS", html, fixed = TRUE))
  expect_true(grepl("Imprimer", html, fixed = TRUE))
  expect_true(grepl("Exporter le tableau", html, fixed = TRUE))
})

test_that("ecrire_export_tableau : CSV français, Excel et ODS (facteurs en texte)", {
  dat <- tibble::tibble(
    Nom = c("a", "b"),
    Montant = c(1.5, 2.25),
    Categorie = factor(c("deplacement", "commande"))
  )
  d <- tempfile("tbb_export_"); dir.create(d)
  on.exit(unlink(d, recursive = TRUE), add = TRUE)

  # CSV : write.csv2 → séparateur « ; » et décimale « , » (format français)
  f_csv <- file.path(d, "t.csv")
  ecrire_export_tableau(dat, f_csv, "csv")
  lignes <- readLines(f_csv, warn = FALSE, encoding = "UTF-8")
  expect_true(grepl(";", lignes[1], fixed = TRUE))                 # en-tête séparé par « ; »
  expect_true(any(grepl("1,5", lignes, fixed = TRUE)))             # décimale « , »
  expect_true(any(grepl("deplacement", lignes, fixed = TRUE)))     # facteur → étiquette

  # Excel (writexl) et ODS (readODS) : fichiers non vides
  f_xlsx <- file.path(d, "t.xlsx")
  ecrire_export_tableau(dat, f_xlsx, "xlsx")
  expect_gt(file.info(f_xlsx)$size, 0)
  f_ods <- file.path(d, "t.ods")
  ecrire_export_tableau(dat, f_ods, "ods")
  expect_gt(file.info(f_ods)$size, 0)

  # format inconnu → erreur explicite
  expect_error(ecrire_export_tableau(dat, file.path(d, "t.txt"), "pdf"))
})

test_that("value_box_std : rendu shiny.tag, repli « - » si total absent", {
  expect_s3_class(value_box_std(NULL, "fa-euro"), "shiny.tag")
  html <- as.character(value_box_std(1500, "fa-ban", "#DDDDDD"))
  # le montant formaté apparaît dans le HTML de la boîte
  expect_true(grepl("1 500,00", html, fixed = TRUE))
})

test_that("slug_projet : slug ASCII pour les noms de fichiers (B.1)", {
  # comportement caractérisé : stri_trans_general (Latin-ASCII) puis
  # make.names (espaces -> points, préfixe X si début par un chiffre) puis
  # points -> underscores
  expect_equal(slug_projet("Convention CEPED 1.2 (IRD)"),
               "Convention_CEPED_1_2__IRD_")
  expect_equal(slug_projet("Été 2026"), "Ete_2026")
  expect_equal(slug_projet("a.b c"), "a_b_c")
  expect_equal(slug_projet("MONNAIE-MALGACHÉE"), "MONNAIE_MALGACHEE")
  expect_equal(slug_projet("100% RPC"), "X100__RPC")
})

test_that("opérateurs %p% et %add% : définitions uniques du setup (B.2)", {
  expect_equal("a" %p% "b" %p% "c", "abc")
  expect_equal(list(1) %add% "x", list(1, "x"))
})

test_that("constantes de couleurs et offsets skip (B.2)", {
  expect_length(echelle_conso, 5)
  expect_equal(echelle_conso, c("#008CBA", "#999999", "#DDCC77", "#EE99AA", "#BB5566"))
  expect_named(couleurs_tbb, c("disponible", "reserve", "engage", "paye", "bloque", "inconnu"))
  expect_equal(c(skip_feuille_metadonnees, skip_feuille_repartition,
                 skip_feuille_personnel, skip_feuille_autres_depenses),
               c(2, 2, 6, 7))
})