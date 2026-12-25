# Tests de caractérisation — calcul_depenses_map (regroupements, id, A12).

test_that("calcul_depenses_map : NULL -> NULL", {
  expect_null(calcul_depenses_map(NULL))
})

test_that("calcul_depenses_map : regroupe par n° de déplacement et somme", {
  # deux lignes même n° de déplacement -> une seule dépense, montants sommés
  map <- tibble::tibble(
    `Nature de dépenses` = c("Fonctionnement", "Fonctionnement"),
    Exercice = c(2026L, 2026L),
    `Solde réservations` = c(10, 20),
    `AE consommés` = c(100, 200),
    `CP consommés` = c(50, 60),
    `Blocage de fond` = c(0, 0),
    dplt = c("264293", "264293"),
    cmde = c("-", "-"),
    fact = c("-", "-"),
    type_depense = c("deplacement", "deplacement"),
    id = c("dplt_264293", "dplt_264293"),
    `Dépl :  Nom` = c("-", "-"),
    `Dépl :  Prénom` = c("-", "-"),
    `Dépl. : Motif` = c("-", "-"),
    `Dépl : Pays` = c("-", "-"),
    `Dépl. : Date de début` = as.Date(c(NA, NA)),
    `Dépl. : Date de fin` = as.Date(c(NA, NA)),
    `CF - Code` = c("-", "-"),
    `eOTP : Code` = c("-", "-")
  )
  d <- calcul_depenses_map(map)
  expect_equal(nrow(d), 1)
  expect_equal(d$id, "dplt_264293")
  expect_equal(d$nature, "Fonctionnement")
  expect_equal(d$annee, 2026L)
  expect_equal(d$reserve, 30)
  expect_equal(d$paye, 110)
  expect_equal(d$bloque, 0)
  expect_equal(d$engage, round(300 - 110 - 0, 2))
  expect_equal(d$description, "Mission")
  expect_equal(names(d),
               c("nature", "annee", "id", "description", "reserve",
                 "engage", "paye", "bloque", "notes"))
})

test_that("calcul_depenses_map : dépenses non identifiées (type « autre »)", {
  map <- tibble::tibble(
    `Nature de dépenses` = c("Fonctionnement", "Fonctionnement"),
    Exercice = c(2026L, 2026L),
    `Solde réservations` = c(10, 20),
    `AE consommés` = c(100, 200),
    `CP consommés` = c(50, 60),
    `Blocage de fond` = c(0, 0),
    dplt = c("-", "-"),
    cmde = c("-", "-"),
    fact = c("-", "-"),
    type_depense = c("autre", "autre"),
    id = c("autr_Fonctionnement_2026", "autr_Fonctionnement_2026"),
    `CF - Code` = c("CF1", "CF1"),
    `eOTP : Code` = c("E1", "E1")
  )
  d <- calcul_depenses_map(map)
  expect_equal(nrow(d), 1)
  expect_equal(d$id, "autr_Fonctionnement_2026")
  # A35 (corrigé) : la description était tronquée à « Dépenses » (mutate
  # invalide) — le texte voulu est « Dépenses <année> non identifiées de <nature> »
  expect_equal(d$description, "Dépenses 2026 non identifiées de Fonctionnement")
  expect_equal(d$engage, round(300 - 110 - 0, 2))
})

test_that("dotation : deux fichiers MAP partageant des commandes -> ids uniques (A12)", {
  d <- d_exemples()
  f1 <- file.path(d, "dotation_ceped/depenses_MAP_196R02_v2026-12-11.xlsx")
  f2 <- file.path(d, "dotation_ceped/depenses_MAP_8144A2_v2026-12-11.xlsx")
  skip_if_not(file.exists(f1) && file.exists(f2),
              "jeu d'exemple dotation_ceped absent")
  # les avertissements « NAs introduits lors de la conversion » proviennent
  # des colonnes de dates contenant « - » (comportement actuel, sans impact)
  m <- suppressWarnings(dplyr::bind_rows(lecture_map(f1), lecture_map(f2)))
  dep <- calcul_depenses_map(m)
  expect_equal(sum(duplicated(dep$id)), 0)
  # les 2 commandes communes aux deux fichiers sont fusionnées (1 ligne chacune)
  expect_equal(sum(dep$id == "cmde_4500313796"), 1)
  expect_equal(sum(dep$id == "cmde_4500321307"), 1)
})