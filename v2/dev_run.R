# =============================================================
# Lanceur de développement — v2 (bslib, chantier D)
# =============================================================
#
# Depuis la promotion v06 (26/12/2026), v2/app.R EXISTE (ex-app_dev.R) :
# l'app est lancée par shiny::runApp("v2") — www/ est servi nativement
# (plus besoin du shim addResourcePath de l'ancien dev_run, qui
# n'émulait shinyAppDir que pour runApp(appobj)) et le cwd = v2/ (comme
# sur le serveur Shiny — cf. la résolution de chemin du bloc E5 de
# app.R). Convention de ports :
#   7801 = dev v2 (bslib)   ← celui-ci
#   7800 = dev flexdashboard v1
#   7790 = prod (helper de test, NE PAS UTILISER)
#
# Usage : Rscript v2/dev_run.R   (depuis la racine du dépôt ;
#         fonctionne aussi depuis v2/)
# =============================================================

dossier_app <- if (dir.exists("v2")) "v2" else "." # depuis v2/
shiny::runApp(dossier_app, port = 7801, host = "127.0.0.1",
              launch.browser = FALSE)