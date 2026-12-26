# Socle v2 (chantier D, D.0) — test de fumée.
#
# Vérifie que l'application bslib (v2/app.R, à défaut v2/app_dev.R) se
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

test_that("v2 : navbar simplifiée — Synthèse / Vue annuelle / Dépenses en liens directs", {
  env <- tbb_v2_charger()
  rt <- htmltools::renderTags(env$ui)
  corps <- paste(rt$html, collapse = "\n")
  # Zone navbar : du <nav> à sa fermeture (le reste du corps — tiroir,
  # contenu des pages — ne sert pas à ces assertions ; le titre de carte
  # « Détail des dépenses » de la page vit en dehors du <nav>).
  i_nav <- regexpr("<nav", corps)[1]
  j_nav <- regexpr("</nav>", corps)[1]
  expect_gt(i_nav, 0)
  expect_gt(j_nav, i_nav)
  nav <- substr(corps, i_nav, j_nav)

  # Décision utilisateur du 26/12/2026 : les pages « Détails MAP » /
  # « Détails SIFAC » ayant été supprimées (S10), « Synthèse »,
  # « Vue annuelle » et « Dépenses » passent en LIENS DIRECTS (menus
  # « Vue d'ensemble » et « Dépenses » supprimés) ; l'onglet
  # « Détail des dépenses » est renommé « Dépenses ». Les entrées sont
  # cibles par data-value (robuste à l'icône qui précède le texte).
  expect_match(nav, 'data-value="Synthèse"', fixed = TRUE)
  expect_match(nav, 'data-value="Vue annuelle"', fixed = TRUE)
  expect_match(nav, 'data-value="Dépenses"', fixed = TRUE)
  expect_false(grepl("Vue d'ensemble", nav, fixed = TRUE))
  expect_false(grepl("Détail des dépenses", nav, fixed = TRUE))
  # Icônes des trois entrées racine (mêmes icônes que le tiroir d'aide).
  # Synthèse : « gauge-high » (tableau de bord — S21, décision
  # utilisateur du 26/12/2026 ; ex-« house »).
  expect_match(nav, "fa-gauge-high", fixed = TRUE)
  expect_match(nav, "fa-chart-simple", fixed = TRUE)
  expect_match(nav, "fa-euro-sign", fixed = TRUE)
  # « Ventilation » reste le seul menu déroulant — avec SES TROIS
  # sous-pages (décision E4.3 du 26/12/2026 : Rubriques (configuration),
  # Affectation des dépenses, Consommation par rubrique — l'ancienne
  # entrée unique « Ventilation budgétaire » (placeholder E4) a été
  # remplacée). Le toggle du menu porte une icône entre « > » et le
  # texte : on le cible par son data-value (propre au toggle).
  expect_match(nav, "dropdown", fixed = TRUE)
  expect_match(nav, 'data-value="Ventilation"', fixed = TRUE)
  expect_match(nav, 'data-value="Rubriques (configuration)"', fixed = TRUE)
  expect_match(nav, 'data-value="Affectation des dépenses"', fixed = TRUE)
  expect_match(nav, 'data-value="Consommation par rubrique"', fixed = TRUE)
  expect_false(grepl("Ventilation budgétaire", nav, fixed = TRUE),
               label = "l'ancien placeholder « Ventilation budgétaire » a disparu")
  # « Aide » en lien direct (inchangé, sans icône).
  expect_match(nav, 'data-value="Aide"', fixed = TRUE)
})

test_that("v2 : lien « Rapport » (PDF, E5) dans la navbar — plus dans la sidebar", {
  env <- tbb_v2_charger()
  rt <- htmltools::renderTags(env$ui)
  corps <- paste(rt$html, collapse = "\n")
  tete <- paste(rt$head, collapse = "\n")
  i_nav <- regexpr("<nav", corps)[1]
  j_nav <- regexpr("</nav>", corps)[1]
  nav <- substr(corps, i_nav, j_nav)
  # Décision utilisateur du 26/12/2026 : le bouton du rapport PDF passe
  # de la sidebar (repliable, souvent masquée) à la NAVBAR (toujours
  # visible) — item de droite (nav_item + renderUI output$export_pdf_zone,
  # rendu conditionnel : lien absent sans métadonnée ni dépense).
  expect_match(nav, "export_pdf_zone", fixed = TRUE,
               label = "zone de rendu du lien dans la navbar")
  # Classe d'aspect « tbb-lien-nav » (PAS « nav-link » : le plugin Tab de
  # Bootstrap résoudrait le href comme sélecteur de panneau) + espacement
  # icône file-pdf / texte.
  expect_match(tete, "rapport-nav-link", fixed = TRUE,
               label = "CSS du lien Rapport")
  # La sidebar ne contient plus de zone d'export PDF : le seul
  # « export_pdf_zone » de l'UI est celui de la navbar.
  expect_length(gregexpr("export_pdf_zone", corps)[[1]], 1)
})