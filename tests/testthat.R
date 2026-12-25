# Point d'entrée de la suite de tests (chantier B.0 — filet de sécurité
# avant refactoring, décision D2).
#
# Lancer depuis la racine du projet :
#   Rscript tests/testthat.R
#
# Les tests characterisent le comportement DES FONCTIONS PURES de l'application
# (sans session Shiny) — voir tests/testthat/helper-app.R pour le harnais.

library(testthat)

# localisation de la racine du projet, quel que soit le répertoire courant
# (marqueur : v1/index_dev.Rmd ou v1/index.Rmd — l'app flexdashboard vit dans v1/)
racine <- getwd()
while (
  !file.exists(file.path(racine, "v1", "index_dev.Rmd")) &&
    !file.exists(file.path(racine, "v1", "index.Rmd")) &&
    racine != dirname(racine)
) {
  racine <- dirname(racine)
}

test_dir(file.path(racine, "tests", "testthat"), stop_on_failure = TRUE)