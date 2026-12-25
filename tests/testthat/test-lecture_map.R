# Tests de caractérisation — lecture_map (correctifs A7, A8 du chantier A).

# construit un petit fichier MAP valide (10 colonnes requises), avec ou sans
# ligne de totaux en tête (comme les vrais exports MAP : Exercice vide,
# colonnes numériques = sommes)
ecrire_map_test <- function(chemin, avec_totaux = TRUE) {
  donnees <- tibble::tibble(
    `Exercice` = c(2026L, 2026L),
    `Nature de dépenses` = c("Fonctionnement", "Fonctionnement"),
    `AE consommés` = c(100, 200),
    `CP consommés` = c(50, 60),
    `Solde réservations` = c(10, 20),
    `Dépl. : N° déplacement` = c("264293", "264293"),
    `Cde achat : Num pièce` = c("-", "-"),
    `Résa : Texte` = c(
      "Mat.: 212361 M. X Dép.: 264293",
      "Mat.: 212361 M. X Dép.: 264293"
    ),
    `Blocage de fond` = c(0, 0),
    `Fact : Num pièce FI` = c("-", "-")
  )
  if (avec_totaux) {
    totaux <- tibble::tibble(
      `Exercice` = NA_integer_,
      `Nature de dépenses` = NA_character_,
      `AE consommés` = 300,
      `CP consommés` = 110,
      `Solde réservations` = 30,
      `Dépl. : N° déplacement` = NA_character_,
      `Cde achat : Num pièce` = NA_character_,
      `Résa : Texte` = NA_character_,
      `Blocage de fond` = 0,
      `Fact : Num pièce FI` = NA_character_
    )
    donnees <- dplyr::bind_rows(totaux, donnees)
  }
  writexl::write_xlsx(donnees, chemin)
  invisible(chemin)
}

test_that("lecture_map : fichier NULL -> NULL", {
  expect_null(lecture_map(NULL))
})

test_that("lecture_map : fichier corrompu -> NULL (A7)", {
  f <- tempfile(fileext = ".xlsx")
  writeLines("ceci n'est pas un excel", f)
  expect_null(lecture_map(f))
})

test_that("lecture_map : colonne requise manquante -> NULL", {
  f <- tempfile(fileext = ".xlsx")
  writexl::write_xlsx(tibble::tibble(`Exercice` = 2026), f)
  expect_null(lecture_map(f))
})

test_that("lecture_map : retire la ligne de totaux (A8)", {
  f <- ecrire_map_test(tempfile(fileext = ".xlsx"), avec_totaux = TRUE)
  m <- lecture_map(f)
  expect_equal(nrow(m), 2)
  expect_false(any(is.na(m$`Exercice`)))
})

test_that("lecture_map : sans ligne de totaux, aucune donnée perdue (A8)", {
  f <- ecrire_map_test(tempfile(fileext = ".xlsx"), avec_totaux = FALSE)
  m <- lecture_map(f)
  expect_equal(nrow(m), 2)
})

test_that("lecture_map : nettoyage = FALSE conserve la ligne de totaux", {
  f <- ecrire_map_test(tempfile(fileext = ".xlsx"), avec_totaux = TRUE)
  m <- lecture_map(f, nettoyage = FALSE)
  expect_equal(nrow(m), 3)
})

test_that("lecture_map : construit les id par type de dépense", {
  f <- ecrire_map_test(tempfile(fileext = ".xlsx"), avec_totaux = FALSE)
  m <- lecture_map(f)
  expect_true(all(c("dplt", "cmde", "fact", "type_depense", "id") %in% names(m)))
  expect_equal(unique(m$type_depense), "deplacement")
  expect_equal(unique(m$id), "dplt_264293")
})

test_that("lecture_map : fichier réel PRINCESSE — ligne de totaux retirée", {
  f <- file.path(d_exemples(), "depenses_MAP_PRINCESSE_septembre_2025.xlsx")
  skip_if_not(file.exists(f), "jeu d'exemple PRINCESSE absent")
  brut <- readxl::read_excel(f)
  # avertissements « NAs introduits lors de la conversion » : colonnes de
  # dates contenant « - » (comportement actuel, sans impact)
  m <- suppressWarnings(lecture_map(f))
  expect_equal(nrow(m), nrow(brut) - 1)
})