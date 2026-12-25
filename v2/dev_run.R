# =============================================================
# Lanceur de développement — v2 (bslib, chantier D)
# =============================================================
#
# Évalue v2/app_dev.R (qui se termine par shinyApp(ui, server)) puis
# lance l'application obtenue. Convention de ports :
#   7801 = dev v2 (bslib)   ← celui-ci
#   7800 = dev flexdashboard v1
#   7790 = prod (helper de test, NE PAS UTILISER)
#
# Usage : Rscript v2/dev_run.R   (depuis la racine du dépôt ;
#         fonctionne aussi depuis v2/)
#
# Note : shiny::runApp("v2") ne fonctionne pas tant que v2/app.R
# n'existe pas (il cherche app.R / index.Rmd) — la promotion v06
# renomme app_dev.R en app.R, à ce moment-là runApp("v2") marchera.
# =============================================================

fichier <- if (file.exists(file.path("v2", "app_dev.R"))) {
  file.path("v2", "app_dev.R")
} else {
  file.path("app_dev.R") # lancement depuis v2/
}

exprs <- parse(fichier)
env <- new.env(parent = globalenv())
for (e in exprs) eval(e, envir = env)
app <- eval(exprs[[length(exprs)]], envir = env) # shinyApp(ui, server)

# Émule le service statique de shinyAppDir (qui mappe www/ à la racine) :
# runApp(appobj) ne connaît pas le répertoire de l'app — on enregistre
# explicitement chaque sous-dossier de v2/www/ (préfixe URL = nom du
# dossier). À étendre si www/ gagne d'autres dossiers ; ce shim disparaît
# à la promotion v06, où runApp("v2") servira www/ nativement.
d_www <- if (dir.exists(file.path("v2", "www"))) "v2/www" else "www"
for (d in list.files(d_www, full.names = TRUE, no.. = TRUE)) {
  if (dir.exists(d)) shiny::addResourcePath(basename(d), normalizePath(d))
}

shiny::runApp(app, port = 7801, host = "127.0.0.1", launch.browser = FALSE)