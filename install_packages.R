# install_packages.R — installation des paquets R requis par TBB
# (Tableau de Bord Budgétaire, UMR 196 Ceped).
#
# Usage : Rscript install_packages.R   (depuis la racine du dépôt)
#
# Liste des dépendances directes de la version de développement actuelle
# (index_dev.Rmd / rapport_dev.Rmd). Les dépendances transitives — dplyr,
# tibble, tidyr, stringr, stringi, purrr, ggplot2, forcats (via tidyverse) ;
# htmltools, jsonlite, … (via shiny / flexdashboard) — sont installées
# automatiquement par R.
#
# Note système : le rapport PDF (rapport.Rmd) nécessite en plus LaTeX
# (pdfLaTeX, format landscape).

paquets <- c(
  "flexdashboard", # framework du tableau de bord
  "tidyverse",     # manipulation de données et graphiques
  "reactable",     # tableaux interactifs (C5/D4 — remplace DT)
  "readODS",       # export des tableaux au format ODS / LibreOffice (C5/D4)
  "plotly",        # graphiques interactifs
  "shiny",         # framework applicatif
  "shinyWidgets",  # widgets d'interface (materialSwitch, …)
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