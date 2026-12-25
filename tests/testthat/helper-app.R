# B.0 — Harnais de tests : charge les fonctions de l'application
# (index_dev.Rmd, à défaut index.Rmd) sans session Shiny.
#
# L'application est un Rmd flexdashboard mono-fichier : les chunks R sont
# extraits puis évalués dans l'ordre, dans un environnement dédié. Les chunks
# nécessitant une session Shiny (UI, input$..., dataEditServer...) échouent
# silencieusement et sont ignorés — seules les fonctions pures et leurs
# dépendances (helpers, constantes, labelers, pipelines magrittr) subsistent.
#
# Les fonctions sont ensuite accessibles directement dans les tests
# (environnement « tbb_app » attaché au chemin de recherche).
#
# Usage :
#   getOption("tbb_app_fichier")  -> chemin du fichier Rmd chargé
#   d_exemples()                  -> dossier des jeux de données locaux
#                                    (exemples_donnees/, ignoré par git)

local({
  # localisation de la racine du projet
  racine <- getwd()
  while (
    !file.exists(file.path(racine, "index_dev.Rmd")) &&
      !file.exists(file.path(racine, "index.Rmd")) &&
      racine != dirname(racine)
  ) {
    racine <- dirname(racine)
  }

  fichier_app <- if (file.exists(file.path(racine, "index_dev.Rmd"))) {
    file.path(racine, "index_dev.Rmd")
  } else {
    file.path(racine, "index.Rmd")
  }
  options(tbb_app_fichier = normalizePath(fichier_app))

  # jeux de données locaux (peuvent être absents : les tests concernés
  # utilisent skip_if_not)
  d_exemples_fonc <- function() {
    file.path(dirname(getOption("tbb_app_fichier")), "exemples_donnees")
  }
  assign("d_exemples", d_exemples_fonc, envir = globalenv())

  lignes <- readLines(fichier_app, warn = FALSE)

  # extraction des chunks R (```{r ...} ... ```)
  dans_chunk <- FALSE
  code <- character(0)
  chunks <- list()
  for (ln in lignes) {
    if (!dans_chunk && grepl("^```\\{r", ln)) {
      dans_chunk <- TRUE
      code <- character(0)
      next
    }
    if (dans_chunk && grepl("^```\\s*$", ln)) {
      dans_chunk <- FALSE
      chunks[[length(chunks) + 1L]] <- paste(code, collapse = "\n")
      next
    }
    if (dans_chunk) code <- c(code, ln)
  }

  # évaluation séquentielle dans un environnement dédié ; les chunks Shiny
  # échouent et sont ignorés (tryCatch par chunk : un chunk en erreur ne
  # bloque pas les suivants)
  env_app <- new.env(parent = globalenv())
  for (ch in chunks) {
    # capture.output : les chunks « results='asis' » (page Aide) catent les
    # listes de colonnes MAP/SIFAC — ce bruit n'a rien à faire dans la sortie
    # des tests
    try(
      capture.output(
        suppressMessages(suppressWarnings(eval(parse(text = ch), envir = env_app))),
        type = "output"
      ),
      silent = TRUE
    )
  }

  attach(env_app, name = "tbb_app", warn.conflicts = FALSE)
})