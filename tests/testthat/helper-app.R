# B.0 — Harnais de tests : charge les fonctions de l'application
# (v1/index_dev.Rmd, à défaut v1/index.Rmd) sans session Shiny.
#
# L'application (v1) est un Rmd flexdashboard mono-fichier : les chunks R sont
# extraits puis évalués dans l'ordre, dans un environnement dédié. Les chunks
# nécessitant une session Shiny (UI, input$..., dataEditServer...) échouent
# silencieusement et sont ignorés — seules les fonctions pures et leurs
# dépendances (helpers, constantes, labelers, pipelines magrittr) subsistent.
#
# Les fonctions sont ensuite accessibles directement dans les tests
# (environnement « tbb_app » attaché au chemin de recherche).
#
# Usage :
#   getOption("tbb_app_fichier")  -> chemin du fichier Rmd chargé (v1/)
#   getOption("tbb_racine")       -> racine du dépôt (où vivent exemples_donnees/)
#   d_exemples()                  -> dossier des jeux de données locaux
#                                    (exemples_donnees/, ignoré par git)

local({
  # localisation de la racine du projet (marqueur : v1/index_dev.Rmd ou
  # v1/index.Rmd — l'ancienne version flexdashboard vit dans v1/)
  racine <- getwd()
  while (
    !file.exists(file.path(racine, "v1", "index_dev.Rmd")) &&
      !file.exists(file.path(racine, "v1", "index.Rmd")) &&
      racine != dirname(racine)
  ) {
    racine <- dirname(racine)
  }

  fichier_app <- if (file.exists(file.path(racine, "v1", "index_dev.Rmd"))) {
    file.path(racine, "v1", "index_dev.Rmd")
  } else {
    file.path(racine, "v1", "index.Rmd")
  }
  options(tbb_app_fichier = normalizePath(fichier_app))
  options(tbb_racine = normalizePath(racine))

  # jeux de données locaux (peuvent être absents : les tests concernés
  # utilisent skip_if_not) — ils vivent à la racine du dépôt, pas à côté de
  # l'app (v1/)
  d_exemples_fonc <- function() {
    file.path(getOption("tbb_racine"), "exemples_donnees")
  }
  assign("d_exemples", d_exemples_fonc, envir = globalenv())

  # --- v2 (bslib, chantier D) : application mono-fichier ----------
  # app.R (production depuis la promotion v06 du 26/12/2026, ex-app_dev.R)
  # à défaut app_dev.R (couple de développement recréé éventuellement).
  # Le fichier se termine par shinyApp(ui, server) : on évalue l'intégralité
  # du fichier (sans effet de bord — shinyApp() ne fait que construire
  # l'objet) puis on récupère `ui` et `server` directement dans
  # l'environnement d'évaluation (shinyApp() les capture dans son
  # httpHandler, inacessibles par ailleurs).
  fichier_v2 <- if (file.exists(file.path(racine, "v2", "app.R"))) {
    file.path(racine, "v2", "app.R")
  } else if (file.exists(file.path(racine, "v2", "app_dev.R"))) {
    file.path(racine, "v2", "app_dev.R")
  } else {
    NULL
  }
  options(tbb_v2_fichier = fichier_v2)

  tbb_v2_charger_fonc <- function() {
    f <- getOption("tbb_v2_fichier")
    if (is.null(f)) {
      skip("v2/app.R (ou v2/app_dev.R) absent")
    }
    env <- new.env(parent = globalenv())
    for (e in parse(f)) eval(e, envir = env)
    env
  }
  assign("tbb_v2_charger", tbb_v2_charger_fonc, envir = globalenv())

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

  # `input` factice (liste vide) : deux chunks v1 évaluent au premier plan
  # des observeEvent(input$vent_lot_appli / vent_lot_vider) ; ils sont
  # enregistrés dans l'environnement réactif par défaut et s'exécutent à
  # CHAQUE flushReact() ultérieur — y compris ceux déclenchés par
  # shiny::testServer (tests v2, E1.6). Sans `input`, leur eventExpr échoue
  # (« objet 'input' introuvable ») ; avec une liste vide il vaut NULL et le
  # handler est ignoré (ignoreNULL). Même logique pour tout chunk lisant
  # input$... au premier plan.
  assign("input", list(), envir = env_app)

  attach(env_app, name = "tbb_app", warn.conflicts = FALSE)
})