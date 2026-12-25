# Tests de caractérisation — lecture_sifac et calcul_depenses_sifac.

test_that("lecture_sifac : NULL -> NULL", {
  expect_null(lecture_sifac(NULL))
})

test_that("lecture_sifac : fichier corrompu -> NULL (A7)", {
  f <- tempfile(fileext = ".xlsx")
  writeLines("ceci n'est pas un excel", f)
  expect_null(lecture_sifac(f))
})

test_that("lecture_sifac : colonne requise manquante -> NULL", {
  f <- tempfile(fileext = ".xlsx")
  writexl::write_xlsx(tibble::tibble(a = 1), f)
  expect_null(lecture_sifac(f))
})

test_that("lecture_sifac : nettoyage = FALSE retourne le fichier brut", {
  f <- tempfile(fileext = ".xlsx")
  donnees <- tibble::tibble(
    `Numéro de flux` = "F1",
    `Libellé du flux` = "L1",
    `Date initiale de l'engagement` = as.Date("2026-01-15"),
    `Nom du tiers` = "T1",
    `Libellé Compte général` = "C1",
    `Montant engagé HTR` = 100,
    `Montant payé HTR` = 40,
    `Centre fin.` = "CF1",
    `Elément d'OTP` = "E1",
    `Rubrique de la pièce` = "R1"
  )
  writexl::write_xlsx(donnees, f)
  brut <- lecture_sifac(f, nettoyage = FALSE)
  expect_equal(nrow(brut), 1)
  expect_equal(lecture_sifac(f), brut)
})

test_that("calcul_depenses_sifac : regroupe par n° de flux et somme", {
  # plusieurs lignes par flux -> une dépense par flux, montants sommés
  dep <- tibble::tibble(
    `Numéro de flux` = c("F1", "F1", "F2"),
    `Libellé du flux` = c("L1", "L1b", "L2"),
    `Date initiale de l'engagement` = as.Date(c("2026-01-15", "2026-02-20", "2026-03-10")),
    `Nom du tiers` = c("T1", "T1", "T2"),
    `Libellé Compte général` = c("C1", "C1", "C2"),
    `Montant engagé HTR` = c(100, 200, 50),
    `Montant payé HTR` = c(40, 60, 50),
    `Centre fin.` = c("CF1", "CF1", "CF2"),
    `Elément d'OTP` = c("E1", "E1", "E2"),
    `Rubrique de la pièce` = c("R1", "R1", "R2")
  )
  d <- calcul_depenses_sifac(dep)
  expect_equal(nrow(d), 2)
  expect_equal(d$id, c("sifac_F1", "sifac_F2"))
  expect_equal(d$montant, c(300, 50))
  expect_equal(d$paye, c(100, 50))
  expect_equal(d$engage, c(200, 0))
  expect_true(all(d$nature == "Fonctionnement"))
  expect_equal(d$annee, c(2026, 2026))
  expect_equal(d$description[1], "T1 / L1, L1b / C1")
  expect_equal(d$notes[1], "CFI : CF1, eOTP : E1")
})

test_that("dotation : SIFAC réel — regroupement par flux, ids uniques", {
  f <- file.path(d_exemples(), "dotation_ceped/depenses_sifac_H02R196_v2026-12-07.xlsx")
  skip_if_not(file.exists(f), "jeu d'exemple dotation_ceped absent")
  brut <- lecture_sifac(f)
  d <- calcul_depenses_sifac(brut)
  # une dépense par n° de flux distinct
  expect_equal(nrow(d), nrow(dplyr::distinct(brut, `Numéro de flux`)))
  expect_equal(sum(duplicated(d$id)), 0)
  expect_true(all(d$nature == "Fonctionnement"))
  # années réelles du fichier : 2019-2026 (exercice le plus ancien des dates
  # d'engagement du flux), aucune NA
  expect_false(any(is.na(d$annee)))
  expect_true(all(d$annee >= 2019 & d$annee <= 2026))
})