# Socle v2 (chantier D, D.0) — test de fumée.
#
# Vérifie que l'application bslib (v2/app_dev.R, à défaut v2/app.R) se
# construit hors session Shiny, que les polices sont auto-hébergées
# (RGPD : aucun appel Google/CDN à l'exécution) et que les éléments de
# structure du socle sont présents (marque, badge confidentialité,
# tiroir d'aide, lien « Version stable »).
#
# Le pipeline de données (étapes E1+) aura ses propres tests.

test_that("le socle v2 se construit sans erreur", {
  env <- tbb_v2_charger()
  expect_false(is.null(env$ui),
               label = "l'UI v2 est définie")
  expect_true(is.function(env$server),
              label = "le serveur v2 est une fonction")
})

test_that("l'UI v2 est rendue, polices auto-hébergées (RGPD)", {
  env <- tbb_v2_charger()
  rt   <- htmltools::renderTags(env$ui)
  corps <- paste(rt$html, collapse = "\n")
  tete  <- paste(rt$head, collapse = "\n")

  # polices locales uniquement (v2/www/fonts/fonts.css) — jamais Google
  expect_match(tete, "fonts/fonts.css", fixed = TRUE)
  expect_false(grepl("googleapis", corps), label = "pas d'appel à Google Fonts")
  expect_false(grepl("gstatic", corps), label = "pas de CDN gstatic")

  # éléments de structure du socle D.0
  expect_match(corps, "marque-tbb", fixed = TRUE, label = "marque TBB")
  expect_match(corps, "brand/logo-navbar.svg", fixed = TRUE, label = "logo navbar (variante crème)")
  expect_match(corps, "badge-confid", fixed = TRUE,
               label = "badge confidentialité (sidebar)")
  expect_match(corps, "tiroir_aide", fixed = TRUE,
               label = "tiroir d'aide (offcanvas)")
  expect_match(corps, "Version stable", fixed = TRUE,
               label = "lien vers la version stable (v1)")
})