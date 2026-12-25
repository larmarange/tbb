# Tests de caractérisation — helpers UI extraits en B.1/B.2
# (datatable_std, value_box_std, slug_projet).

test_that("datatable_std : options standard identiques à l'ancien code dupliqué", {
  dt <- datatable_std(tibble::tibble(a = 1:2))
  expect_true("datatables" %in% class(dt))
  opt <- dt$x$options
  expect_true(opt$scrollX)
  expect_true(opt$scrollY)
  expect_true(opt$autowidth)
  expect_equal(opt$pageLength, 100000)
  expect_equal(opt$dom, "Bfrtip")
  # DT stocke buttons sous forme de liste
  expect_equal(unlist(opt$buttons), c("csv", "excel", "pdf", "print"))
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