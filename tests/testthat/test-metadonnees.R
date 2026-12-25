# Tests de caractérisation — métadonnées (correctif A2 du chantier A).

test_that("transformer_metas : pivot large + conversions numérique/date", {
  metas_long <- tibble::tibble(
    id = c("nom", "budget", "frais_gestion", "debut", "fin"),
    valeur = c("X", "54500", "2180", "43709", "45463")
  )
  m <- transformer_metas(metas_long)
  expect_equal(m$nom, "X")
  expect_true(is.numeric(m$budget))
  expect_equal(m$budget, 54500)
  expect_equal(m$frais_gestion, 2180)
  expect_equal(m$debut, as.Date(43709, origin = "1899-12-30"))
  expect_equal(m$fin, as.Date(45463, origin = "1899-12-30"))
})

test_that("transformer_metas : tolère les colonnes absentes (A2)", {
  metas_long <- tibble::tibble(id = c("nom", "porteur"), valeur = c("X", "Y"))
  m <- transformer_metas(metas_long)
  expect_equal(names(m), c("nom", "porteur"))
})

test_that("transformer_metas : NULL -> NULL", {
  expect_null(transformer_metas(NULL))
})

test_that("dotation : métadonnées réelles — conversions et champ cfi (A2)", {
  f <- file.path(d_exemples(), "dotation_ceped/metadonnees_dotations_IRD-INSERM-UPC_2026.xlsx")
  skip_if_not(file.exists(f), "jeu d'exemple dotation_ceped absent")
  m <- transformer_metas(lecture_metadonnees(list(datapath = f)))
  expect_true("cfi" %in% names(m))
  expect_true(is.numeric(m$budget))
  expect_s3_class(m$debut, "Date")
  expect_s3_class(m$fin, "Date")
  expect_true(m$debut < m$fin)
})