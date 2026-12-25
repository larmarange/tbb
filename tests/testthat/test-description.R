# Tests de caractérisation — descriptions et helpers MAP/SIFAC.

test_that("description_dplt : mission complète (dates en français, A5)", {
  expect_equal(
    description_dplt("LARMARANGE", "JOSEPH", "Mission de recherche", "Mali",
                     as.Date("2019-09-01"), as.Date("2019-09-15")),
    "Mission LARMARANGE JOSEPH, 1er sept. 2019 à 15 sept. 2019 @ Mali, Mission de recherche"
  )
})

test_that("description_dplt : sans prénom ni pays", {
  expect_equal(
    description_dplt("LARMARANGE", "-", "Formation", "-",
                     as.Date("2020-01-05"), as.Date("2020-01-06")),
    "Mission LARMARANGE, 5 janv. 2020 à 6 janv. 2020, Formation"
  )
})

test_that("description_dplt : sans dates", {
  expect_equal(description_dplt("X", "Y", "-", "-", NA, NA), "Mission X Y")
})

test_that("description_cmde : champs « - » ignorés, séparateur « / »", {
  expect_equal(
    description_cmde(as.Date("2026-01-15"), "FOUR", "-", "P1", "-", "CG"),
    "15 janv. 2026 / FOUR / P1 / CG"
  )
})

test_that("description_cmde : tout manquant -> chaîne vide", {
  expect_equal(description_cmde(NA, "-", "-", "-", "-", "-"), "")
})

test_that("notes_map : récap CF / eOTP (comportement actuel, cf. A27)", {
  expect_equal(notes_map(c("CF1", "CF1", "CF2"), c("E1", NA, "E2")),
               "CFI : CF1,CF2, eOTP : E1,NA,E2")
  expect_equal(notes_map("-", "-"), "CFI : -, eOTP : -")
})

test_that("resume_champ : valeurs uniques concaténées", {
  expect_equal(resume_champ(c("a", "b", "a", NA)), "a, b, NA")
})

test_that("NA_to_tiret : NA character -> « - », non-character intacte", {
  expect_equal(NA_to_tiret(c("x", NA)), c("x", "-"))
  expect_equal(NA_to_tiret(42), 42)
})

test_that("map_verif_existance_commande : présente -> n°, absente -> « - »", {
  d <- tibble::tibble(`Cde achat : Num pièce` = c("123", "456"))
  expect_equal(map_verif_existance_commande(d, "123"), "123")
  expect_equal(map_verif_existance_commande(d, "999"), "-")
})

test_that("noms_ventilation : « [id] rubrique », NA si id manquant", {
  expect_equal(
    noms_ventilation(c("v1", NA), c("Rub A", "Rub B"), c("g1", "g2")),
    c("[v1] Rub A", NA_character_)
  )
})