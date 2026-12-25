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
racine <- getwd()
while (
  !file.exists(file.path(racine, "index_dev.Rmd")) &&
    !file.exists(file.path(racine, "index.Rmd")) &&
    racine != dirname(racine)
) {
  racine <- dirname(racine)
}

test_dir(file.path(racine, "tests", "testthat"), stop_on_failure = TRUE)