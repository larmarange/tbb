# Tests v2 — données E1.1 : dates + import métadonnées (+ ODS).
#
# Vérifie que le PORTAGE À L'IDENTIQUE depuis la v1 est fidèle (mêmes
# résultats que les tests de caractérisation v1 : test-dates.R,
# test-metadonnees.R) et que l'import ODS des métadonnées fonctionne
# (structure identique à l'Excel, seul le conteneur change — note ODS du
# PLAN). Les fonctions v2 sont obtenues via tbb_v2_charger() (évaluation
# de v2/app_dev.R hors session Shiny).

test_that("v2 dates : recoder_dates_excel (série Excel + POSIX, identique v1)", {
  env <- tbb_v2_charger()
  # numéros de série Excel (époque 1900)
  expect_equal(env$recoder_dates_excel(43709), as.Date("2019-09-01"))
  # timestamps POSIX (époque 1970)
  x <- as.numeric(as.POSIXct("2020-01-01 12:00", tz = "UTC"))
  expect_equal(env$recoder_dates_excel(x), as.Date("2020-01-01"))
  # Date intacte + NA géré (A15 : limite documentée)
  d <- as.Date("2020-01-01")
  expect_equal(env$recoder_dates_excel(d), d)
  expect_true(is.na(env$recoder_dates_excel(NA_real_)))
})

test_that("v2 dates : format_date_fr (français indépendant de la locale, A5)", {
  env <- tbb_v2_charger()
  expect_equal(env$format_date_fr(as.Date("2019-09-01")), "1er septembre 2019")
  expect_equal(env$format_date_fr(as.Date("2019-09-15")), "15 septembre 2019")
  expect_equal(env$format_date_fr(as.Date("2019-09-15"), abbrevie = TRUE),
               "15 sept. 2019")
  expect_equal(env$format_date_fr(as.Date("2020-03-01"), abbrevie = TRUE),
               "1er mars 2020")
  expect_equal(env$format_date_fr(NA), NA_character_)
})

test_that("v2 transformer_metas : pivot large + conversions (identique v1)", {
  env <- tbb_v2_charger()
  metas_long <- tibble::tibble(
    id = c("nom", "budget", "frais_gestion", "debut", "fin"),
    valeur = c("X", "54500", "2180", "43709", "45463")
  )
  m <- env$transformer_metas(metas_long)
  expect_equal(m$nom, "X")
  expect_true(is.numeric(m$budget))
  expect_equal(m$budget, 54500)
  expect_equal(m$frais_gestion, 2180)
  expect_equal(m$debut, as.Date(43709, origin = "1899-12-30"))
  expect_equal(m$fin, as.Date(45463, origin = "1899-12-30"))
  # NULL -> NULL ; colonnes absentes tolérées (A2)
  expect_null(env$transformer_metas(NULL))
  m2 <- env$transformer_metas(
    tibble::tibble(id = c("nom", "porteur"), valeur = c("X", "Y"))
  )
  expect_equal(names(m2), c("nom", "porteur"))
})

test_that("v2 lecture_metadonnees : Excel réel (portage v1, A2)", {
  env <- tbb_v2_charger()
  f <- file.path(d_exemples(),
                 "dotation_ceped/metadonnees_dotations_IRD-INSERM-UPC_2026.xlsx")
  skip_if_not(file.exists(f), "jeu d'exemple dotation_ceped absent")
  m <- env$transformer_metas(env$lecture_metadonnees(list(datapath = f)))
  expect_true("cfi" %in% names(m))
  expect_true(is.numeric(m$budget))
  expect_s3_class(m$debut, "Date")
  expect_s3_class(m$fin, "Date")
  expect_true(m$debut < m$fin)
})

test_that("v2 lecture_metadonnees : import ODS (structure identique à l'Excel)", {
  env <- tbb_v2_charger()
  skip_if_not_installed("readODS")
  # Feuille « metadonnees » synthétique : 2 lignes d'en-tête (skip = 2),
  # puis id/description/valeur, puis données — même structure que le
  # gabarit Excel. write_ods pose les noms de colonnes en ligne 1.
  ods_df <- tibble::tibble(
    c1 = c("skip", "id",          "nom",    "budget"),
    c2 = c("skip", "description", "Projet X", "Budget"),
    c3 = c("skip", "valeur",      "X",      "54500")
  )
  tf <- tempfile(fileext = ".ods")
  readODS::write_ods(ods_df, tf, sheet = "metadonnees")

  # Lecture longue : détection .ods par extension, mêmes colonnes validées
  long <- env$lecture_metadonnees(list(datapath = tf, name = "metadonnees.ods"))
  expect_false(is.null(long))
  expect_true(all(c("id", "description", "valeur") %in% names(long)))
  expect_equal(nrow(long), 2L)

  # Transformation : même résultat que via Excel
  m <- env$transformer_metas(long)
  expect_equal(m$nom, "X")
  expect_equal(m$budget, 54500)

  # Fichier invalide (mauvaise extension + feuille absente) -> NULL
  expect_null(env$lecture_metadonnees(list(datapath = tf, name = "x.xlsx")))
})