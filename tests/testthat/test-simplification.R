# Tests de caractérisation — simplification des dépenses (A33, extrait du
# reactive depenses() en chantier B.0 pour être testable).
#
# Rappels (page Aide) : les écritures compensatoires des engagements N-1
# (paiement en N d'une commande engagée en N-1) peuvent induire des
# engagements négatifs. La simplification reporte la part d'engagement
# négatif sur les blocages de fond puis sur les paiements, sans modifier le
# montant total de chaque dépense (reserve + engage + paye + bloque).

test_that("simplification : engagement négatif couvert par les blocages", {
  # |engage| <= bloque : la totalité de l'engagement négatif est reportée
  # sur les blocages ; engage devient nul, pas de correction des paiements
  dep <- tibble::tibble(reserve = 100, engage = -50, paye = 150, bloque = 80)
  d <- simplifier_depenses(dep)
  expect_equal(d$engage, 0)
  expect_equal(d$bloque, 30)
  expect_equal(d$paye, 150)
  expect_equal(d$reserve, 100)
})

test_that("simplification : blocages insuffisants, report sur les paiements", {
  # |engage| > bloque : blocages épuisés d'abord, puis paiements
  dep <- tibble::tibble(reserve = 0, engage = -100, paye = 60, bloque = 40)
  d <- simplifier_depenses(dep)
  expect_equal(d$engage, 0)
  expect_equal(d$bloque, 0)
  expect_equal(d$paye, 0)
})

test_that("simplification : paiements insuffisants aussi, solde résiduel", {
  # |engage| > bloque ET |engage corrigé| > paye : simplification partielle,
  # il reste un engagement négatif résiduel
  dep <- tibble::tibble(reserve = 0, engage = -100, paye = 30, bloque = 10)
  d <- simplifier_depenses(dep)
  # correction_bloque = 10 -> engage = -90 ; correction_paye = 30 (paye
  # épuisé) -> engage = -60
  expect_equal(d$engage, -60)
  expect_equal(d$bloque, 0)
  expect_equal(d$paye, 0)
})

test_that("simplification : engagement positif ou nul, aucune correction", {
  dep <- tibble::tibble(reserve = 10, engage = 20, paye = 5, bloque = 0)
  d <- simplifier_depenses(dep)
  expect_equal(d$engage, 20)
  expect_equal(d$paye, 5)
  expect_equal(d$bloque, 0)

  dep0 <- tibble::tibble(reserve = 0, engage = 0, paye = 0, bloque = 0)
  expect_equal(simplifier_depenses(dep0)$engage, 0)
})

test_that("simplification : invariant — montant total préservé, par ligne", {
  dep <- tibble::tibble(
    reserve = c(100, 0, 0, 10),
    engage = c(-50, -100, -100, 20),
    paye = c(150, 60, 30, 5),
    bloque = c(80, 40, 10, 0)
  )
  d <- simplifier_depenses(dep)
  expect_equal(
    d$reserve + d$engage + d$paye + d$bloque,
    dep$reserve + dep$engage + dep$paye + dep$bloque
  )
  # les colonnes intermédiaires de correction sont retirées
  expect_false(any(c("correction_bloque", "correction_paye") %in% names(d)))
})

test_that("simplification : dotation réelle — montant total préservé", {
  d <- d_exemples()
  f1 <- file.path(d, "dotation_ceped/depenses_MAP_196R02_v2026-12-11.xlsx")
  f2 <- file.path(d, "dotation_ceped/depenses_MAP_8144A2_v2026-12-11.xlsx")
  skip_if_not(file.exists(f1) && file.exists(f2),
              "jeu d'exemple dotation_ceped absent")
  dep <- suppressWarnings(dplyr::bind_rows(lecture_map(f1), lecture_map(f2))) |>
    calcul_depenses_map() |>
    dplyr::mutate(id = paste0("map_", id))
  # il existe bien des dépenses à engagement négatif (cas d'usage de la
  # simplification) — sinon le test ne characterize rien
  expect_true(any(dep$engage < 0))

  avant <- dep$engage + dep$paye + dep$bloque + dep$reserve
  apres_d <- simplifier_depenses(dep)
  apres <- apres_d$engage + apres_d$paye + apres_d$bloque + apres_d$reserve
  expect_equal(apres, avant)
  # une dépense simplifiée ne garde un engagement négatif résiduel que si
  # blocages et paiements sont épuisés (plus rien à corriger)
  residuelles <- apres_d$engage < 0
  expect_true(all(apres_d$bloque[residuelles] == 0))
  expect_true(all(apres_d$paye[residuelles] == 0))
})