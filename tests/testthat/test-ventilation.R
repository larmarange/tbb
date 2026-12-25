# Tests de caractérisation — C1/D7 : filtrage des lignes de la page
# « Ventilation des dépenses » (fonction pure filtrer_lignes_ventilation).

test_that("filtrer_lignes_ventilation : aucun filtre = table intacte", {
  dep <- tibble::tibble(
    id_depense = c("d1", "d2", "d3"),
    annee = c("2019", "2021", "2022"),
    nature = c("Fonctionnement", "Investissement", "Fonctionnement"),
    description = c("Aaa", "Bbb", "Ccc"),
    montant = c(10, 20, 30),
    ventilation = c("[1] Fonctionnement", NA, "[2] Investissement"),
    notes = c(NA, NA, NA)
  )
  expect_identical(
    filtrer_lignes_ventilation(dep, "", "", "", ""),
    dep
  )
  expect_identical(
    filtrer_lignes_ventilation(dep, NULL, NULL, NULL, NULL),
    dep
  )
  # sentinelle « Tout » (valeurs non vides imposées par selectize.js)
  expect_identical(
    filtrer_lignes_ventilation(dep, "__toutes__", "__toutes__", "__toutes__", ""),
    dep
  )
})

test_that("filtrer_lignes_ventilation : année et nature", {
  dep <- tibble::tibble(
    id_depense = c("d1", "d2", "d3"),
    annee = c("2019", "2021", "2022"),
    nature = c("Fonctionnement", "Investissement", "Fonctionnement"),
    description = c("Aaa", "Bbb", "Ccc"),
    montant = c(10, 20, 30),
    ventilation = c(NA, NA, NA),
    notes = c(NA, NA, NA)
  )
  expect_identical(
    filtrer_lignes_ventilation(dep, "2021", "", "", "")$id_depense,
    "d2"
  )
  expect_identical(
    filtrer_lignes_ventilation(dep, "", "Fonctionnement", "", "")$id_depense,
    c("d1", "d3")
  )
  # combinaison + résultat vide
  expect_equal(
    nrow(filtrer_lignes_ventilation(dep, "2019", "Investissement", "", "")),
    0
  )
})

test_that("filtrer_lignes_ventilation : filtre rubrique (dont non ventilées)", {
  dep <- tibble::tibble(
    id_depense = c("d1", "d2", "d3"),
    annee = c("2019", "2019", "2019"),
    nature = c("F", "F", "F"),
    description = c("Aaa", "Bbb", "Ccc"),
    montant = c(10, 20, 30),
    ventilation = c("[1] F", "", NA),
    notes = c(NA, NA, NA)
  )
  # "" (toutes) = tout ; "__non_ventilees__" = NA ou chaîne vide
  expect_equal(nrow(filtrer_lignes_ventilation(dep, "", "", "", "")), 3)
  expect_identical(
    filtrer_lignes_ventilation(dep, "", "", "__non_ventilees__", "")$id_depense,
    c("d2", "d3")
  )
  expect_identical(
    filtrer_lignes_ventilation(dep, "", "", "[1] F", "")$id_depense,
    "d1"
  )
})

test_that("filtrer_lignes_ventilation : recherche insensible à la casse, sur id et description", {
  dep <- tibble::tibble(
    id_depense = c("map_001", "sifac_002", "rh_003"),
    annee = rep("2019", 3),
    nature = rep("F", 3),
    description = c("Mission Dakar", "achat MATERIEL", "vacataire"),
    montant = c(10, 20, 30),
    ventilation = c(NA, NA, NA),
    notes = c(NA, NA, NA)
  )
  expect_identical(
    filtrer_lignes_ventilation(dep, "", "", "", "dakar")$id_depense,
    "map_001"
  )
  expect_identical(
    filtrer_lignes_ventilation(dep, "", "", "", "MATERIEL")$id_depense,
    "sifac_002"
  )
  expect_identical(
    filtrer_lignes_ventilation(dep, "", "", "", "00")$id_depense,
    c("map_001", "sifac_002", "rh_003")
  )
  # recherche littérale : pas d'interprétation regex
  expect_equal(nrow(filtrer_lignes_ventilation(dep, "", "", "", "a|b")), 0)
})

test_that("filtrer_lignes_ventilation : dep NULL ou vide", {
  expect_null(filtrer_lignes_ventilation(NULL, "", "", "", ""))
  vide <- tibble::tibble(
    id_depense = character(0), annee = character(0),
    nature = character(0), description = character(0),
    montant = numeric(0), ventilation = character(0),
    notes = character(0)
  )
  expect_equal(
    nrow(filtrer_lignes_ventilation(vide, "2019", "", "", "")),
    0
  )
})