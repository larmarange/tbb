# install_packages.R — installation des paquets R requis par TBB
# (Tableau de Bord Budgétaire, UMR 196 Ceped).
#
# Usage : Rscript install_packages.R   (depuis la racine du dépôt)
#
# Liste des dépendances directes (v1 : v1/index_dev.Rmd / v1/rapport_dev.Rmd ;
# v2 : v2/app_dev.R — framework bslib). Les dépendances transitives — dplyr,
# tibble, tidyr, stringr, stringi, purrr, ggplot2, forcats (via tidyverse) ;
# htmltools, jsonlite, … (via shiny / flexdashboard / bslib) — sont installées
# automatiquement par R.
#
# Note système : le rapport PDF (v1/rapport.Rmd) nécessite en plus LaTeX
# (pdfLaTeX, format landscape). Le rapport v2 (Quarto/Typst, E5) nécessite
# en plus **quarto** + **typst** (compilation via `quarto render --to typst`
# — attention : `--to pdf` force LaTeX, NE PAS utiliser).

paquets <- c(
  "flexdashboard", # framework du tableau de bord (v1)
  "bslib",         # framework de l'interface v2 (chantier D — Bootstrap 5)
  "tidyverse",     # manipulation de données et graphiques
  "reactable",     # tableaux interactifs (C5/D4 — remplace DT)
  "gt",            # tableaux du rapport PDF v2 (E5 — Quarto/Typst)
  "readODS",       # export des tableaux au format ODS / LibreOffice (C5/D4)
  "shiny",         # framework applicatif
  "shinyWidgets",  # widgets d'interface (materialSwitch, …) — v1
  "kableExtra",    # tableaux HTML (rapport PDF, Détails MAP)
  "DataEditR",     # saisie de la configuration de la ventilation
  "readxl",        # lecture des fichiers Excel
  "writexl",       # écriture des fichiers Excel (exports)
  "lubridate",     # dates (year(), today(), as_datetime())
  "scales",        # formatage des montants (label_dollar)
  "knitr",         # rendu des chunks (kable)
  "rmarkdown"      # rendu du document .Rmd
)

manquants <- paquets[!vapply(paquets, requireNamespace, logical(1), quietly = TRUE)]

if (length(manquants) == 0) {
  cat("Tous les paquets requis sont déjà installés.\n")
} else {
  cat("Installation des paquets manquants :", paste(manquants, collapse = ", "), "\n")
  install.packages(manquants)
}