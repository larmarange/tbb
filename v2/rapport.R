# v2/rapport.R — génération du rapport PDF Quarto/Typst (chantier E5).
#
# Ce module est CHARGÉ par app.R (source() en tête — chemin robuste au
# répertoire courant : « rapport.R » en serveur Shiny, « v2/rapport.R »
# depuis la racine du dépôt / le harnais de tests). Il ne dépend PAS de
# Shiny : toutes les fonctions sont PURES (arguments explicites) ou
# n'utilisent que le tempdir() de la session (règle absolue AGENTS.md —
# aucune donnée conservée sur le serveur).
#
# Architecture du rapport (décisions E5) :
#   - format Quarto `typst` (PAS `pdf` — « --to pdf » force LaTeX, piège
#     documenté dans AGENTS.md) ; les tableaux sont construits en **gt**
#     (v2/rapport_tableaux.R — rendu natif Typst, mise en forme complète,
#     en-têtes répétés à chaque page) ; reactable est IMPOSSIBLE en PDF
#     (Quarto rejette les widgets HTML) ;
#   - les données sont SÉRIALISÉES EN CODE R (dput) dans le .qmd — PAS de
#     saveRDS/readRDS (règle absolue) ; le .qmd et ses resources vivent
#     dans le tempdir() de la session (copié/nettoyé par Shiny) ;
#   - polices : Open Sans en TTF embarqués (v2/rapport/polices/) —
#     métadonnée `mainfont` + option de format `font-paths` (vérifié :
#    Typst les intègre au PDF) ; les woff2 de v2/www/fonts/ sont
#     inutilisables par Typst (il exige TTF/OTF) ;
#   - mise en page (retours utilisateur du 26/12/2026) : A4, marges
#     réduites, TEMPLATE Typst personnalisé (v2/rapport/rapport-template.typ
#     — option `template:` du format) : surtitre « Tableau de Bord
#     Budgétaire » (logo TBB agrandi sur la même ligne — reprise de la
#     marque du bandeau, graisse LIGHT), titre = nom du projet,
#     sous-titre « Rapport généré le <date> » en REGULAR plus petit,
#     en-tête de page « Tableau de Bord Budgétaire · <projet> » CENTRÉ et
#     MASQUÉ sur la première page, pied de
#     page « x / XX » (10 px) ; PAS de sommaire (retiré — demande
#     utilisateur du 26/12/2026), sections numérotées (« 1.1 »), texte
#     aligné à gauche ; tuiles de la Synthèse en raw Typst
#     (rapport_typst_tuiles de rapport_tableaux.R).
#
# Fonctions :
#   - construire_donnees_rapport() : assemble les tibble du rapport depuis
#     les données de l'app (appels aux fonctions pures de app.R —
#     même environnement une fois source() fait) ;
#   - generer_qmd_rapport() : écrit le .qmd (YAML + chunks R + figures) ;
#   - compiler_rapport() : `quarto render --to typst` + contrôle du PDF ;
#   - nom_fichier_rapport() : nom du PDF (convention v1 — slug_projet()).

# --- Sérialisation des données ---------------------------------------

# Sérialise un objet R en CODE R (dput — valide, reconstruit le objet
# avec ses attributs : classes tibble, facteurs, NA, attributs de
# colonnes). Utilisé pour embarquer les données du rapport dans le .qmd
# (PAS de saveRDS — règle absolue AGENTS.md). NB : dput déparse les
# chaînes sur une seule ligne (sauts de ligne échappés \n) — une ligne
# du code produit ne peut donc pas commencer par ``` (clôture accidentelle
# du chunk Quarto).
serialiser_objet_r <- function(x) {
  txt <- utils::capture.output(dput(x, control = "all"))
  paste(txt, collapse = "\n")
}

# Échappe une chaîne pour un scalaire YAML double-quotté : l'échappement
# JSON de jsonlite (\" \\ \n \uXXXX) est compatible avec les scalaires
# YAML double-quottés (y compris \uXXXX pour les accents / U+00A0).
# Classe « json » retirée (retourne du character pur).
echapper_yaml <- function(chaine) {
  if (is.null(chaine))
    return("\"\"")
  as.character(jsonlite::toJSON(as.character(chaine), auto_unbox = TRUE))
}

# --- Assemblage des données du rapport --------------------------------

# Assemble la liste `donnees` consommée par generer_qmd_rapport(). TOUT
# est calculé depuis les arguments (données de l'app) via les fonctions
# pures de app.R (tableau_conso_budget, tableau_repartition,
# tableau_consommation_annuelle, tableau_conso_exercice_cfi_eotp,
# tbl_depenses, tableau_conso_budget_rubrique,
# tableau_conso_annuelle_rubrique, lister_metas, label_euro,
# label_pourcent, statuts_colonne_total, budget_total_hors_fg,
# total_consomme, total_disponible, proportion_consomme,
# consommation_annuelle) — même environnement une fois ce fichier source()
# par app.R.
#
# Arguments :
#   metas        : liste wide des métadonnées (metas()) ou NULL ;
#   repartition  : tibble feuille repartition (repartition()) ou NULL ;
#   depenses     : tibble des dépenses APRÈS options (depenses()) ou NULL ;
#   tbl_inter    : tableau intermédiaire AVANT simplification (tbl_inter())
#                  ou NULL — tuile « Consommation par exercice, CFI et
#                  eOTP » ;
#   affectations : état d'affectation de la ventilation (rv_vent$affectations)
#                  ou NULL ;
#   config_vent  : configuration NORMALISÉE (config_ventilation_etat()) —
#                  tibble 0 ligne si absente (jamais NULL dans l'app) ;
#   conso_vent   : consommation par rubrique (consommation_ventilation(...))
#                  ou NULL ;
#   non_ventile  : budget non ventilé (alertes_config_ventilation(...)) ou
#                  NULL ;
#   graphes      : liste nommée optionnelle fichier/legende (PNG déjà
#                  écrits dans le dossier du .qmd) — ex.
#                  list(annuel = list(fichier = "…", legende = "…"),
#                       ventilation = list(...)) ;
#   date_rapport : Date du sous-titre (Sys.Date() par défaut).

# Valeur de la tuile « Consommation du budget » du rapport — même rendu
# que valeur_box_conso() de l'app (montant + taux entre parenthèses) ;
# label_euro / label_pourcent sont disponibles (même environnement une
# fois ce fichier source() par app.R / le harnais de tests).
valeur_box_conso_rapport <- function(consomme, prop) {
  if (is.null(consomme))
    consomme <- NA_real_
  if (is.null(prop)) {
    if (is.na(consomme))
      return("—")
    return(label_euro(consomme))
  }
  paste0(label_euro(consomme), " (", label_pourcent(prop), ")")
}

# La ventilation est-elle « définie » (section 3 du rapport) ? Au moins
# UNE rubrique (configuration) OU au moins UNE affectation. Sans l'un ni
# l'autre, la section « Ventilation budgétaire » est OMISE du rapport
# (bug conceptuel du 26/12/2026 : une section réduite aux « Non
# ventilées » s'affichait alors que la ventilation n'avait jamais été
# touchée — conso_vent() est non NULL dès qu'il y a des dépenses, même
# sans affectation). PURE (testable) ; consommée par
# construire_donnees_rapport() et le downloadHandler (graphe de
# ventilation — v2/rapport.R + v2/app.R, même environnement après
# source()).
ventilation_definie <- function(config_vent, affectations) {
  cfg_ok <- !is.null(config_vent) && nrow(config_vent) > 0
  aff_ok <- !is.null(affectations) && nrow(affectations) > 0
  unname(cfg_ok || aff_ok)
}

construire_donnees_rapport <- function(metas, repartition, depenses, tbl_inter,
                                       affectations = NULL, config_vent = NULL,
                                       conso_vent = NULL, non_ventile = NULL,
                                       graphes = NULL,
                                       date_rapport = Sys.Date()) {

  budget_total <- budget_total_hors_fg(repartition)
  consomme <- total_consomme(depenses)
  disponible <- total_disponible(depenses, repartition)
  proportion <- proportion_consomme(depenses, repartition)

  # --- Tuiles de l'onglet « Synthèse » (Budget + Composantes) ----------
  # Tibble (groupe / label / valeur déjà formatée) — rendu en TUILES
  # (raw Typst, rapport_typst_tuiles de rapport_tableaux.R) à la place
  # d'un tableau (retours utilisateur du 26/12/2026 : « reprendre les
  # tuiles de l'onglet Synthèse »). Gardes alignées sur les tuiles de
  # l'app (métadonnées OU dépenses) + repli : un budget seul (feuille
  # repartition) suffit à alimenter la tuile « Budget total ». La valeur
  # de la tuile « Consommation du budget » combine montant et taux
  # (valeur_box_conso_rapport — comme valeur_box_conso() de l'app).
  synthese <- NULL
  if (!is.null(metas) || !is.null(depenses) || !is.null(budget_total)) {
    lignes_budget <- list()
    if (!is.null(budget_total))
      lignes_budget <- c(lignes_budget,
                         list(c("Budget total (hors frais de gestion)",
                                label_euro(budget_total))))
    if (!is.null(disponible))
      lignes_budget <- c(lignes_budget,
                         list(c("Disponible", label_euro(disponible))))
    if (!is.null(consomme) || !is.null(proportion))
      lignes_budget <- c(lignes_budget, list(c(
        "Consommation du budget",
        valeur_box_conso_rapport(consomme, proportion))))
    lignes_comp <- list()
    if (!is.null(depenses))
      lignes_comp <- list(
        c("Réservé", label_euro(sum(depenses$reserve, na.rm = TRUE))),
        # Espace INSÉCABLE dans « Engagé (non payé) » (contrat — cf.
        # app.R) : la chaîne est construite par échappement.
        c(paste0("Engagé (non\u00a0payé)"),
          label_euro(sum(depenses$engage, na.rm = TRUE))),
        c("Payé", label_euro(sum(depenses$paye, na.rm = TRUE))),
        c("Bloqué", label_euro(sum(depenses$bloque, na.rm = TRUE)))
      )
    groupes <- list()
    if (length(lignes_budget) > 0)
      groupes <- c(groupes, list("Budget" = lignes_budget))
    if (length(lignes_comp) > 0)
      groupes <- c(groupes, list("Composantes de la dépense" = lignes_comp))
    if (length(groupes) > 0) {
      lignes <- unlist(groupes, recursive = FALSE, use.names = FALSE)
      synthese <- tibble::tibble(
        groupe = rep(names(groupes), vapply(groupes, length, integer(1))),
        label = vapply(lignes, function(l) l[1], character(1)),
        valeur = vapply(lignes, function(l) l[2], character(1))
      )
    }
  }

  # --- Tuile « Consommation du budget » (Synthèse) ---------------------
  conso_budget <- tableau_conso_budget(depenses, repartition)

  # --- Panneau « Informations générales » (Synthèse) -------------------
  infos <- NULL
  if (!is.null(metas)) {
    lignes_meta <- lister_metas(metas, budget_total)
    if (length(lignes_meta) > 0)
      infos <- tibble::tibble(
        label = vapply(lignes_meta, function(l) l$label, character(1)),
        valeur = vapply(lignes_meta, function(l) l$valeur, character(1))
      )
  }

  # --- Page « Vue annuelle » -------------------------------------------
  repartition_tbl <- tableau_repartition(repartition)
  conso_annuelle_tbl <- tableau_consommation_annuelle(consommation_annuelle(depenses))
  conso_exercice_tbl <- tableau_conso_exercice_cfi_eotp(tbl_inter)
  statuts_exercice <- if (!is.null(conso_exercice_tbl))
    statuts_colonne_total(conso_exercice_tbl) else NULL

  # --- Page « Ventilation budgétaire » ---------------------------------
  # Tables NULL si la ventilation n'est pas définie (aucune rubrique ni
  # affectation — cf. ventilation_definie : bug du 26/12/2026, la section
  # « Non ventilées » seule s'affichait sans que la ventilation ait été
  # touchée) → section omise du rapport.
  vent_conso_budget_tbl <- NULL
  vent_conso_annuelle_tbl <- NULL
  if (!is.null(conso_vent) &&
      ventilation_definie(config_vent, affectations)) {
    vent_conso_budget_tbl <-
      tableau_conso_budget_rubrique(conso_vent, config_vent, non_ventile)
    vent_conso_annuelle_tbl <-
      tableau_conso_annuelle_rubrique(conso_vent, config_vent, non_ventile)
  }

  # --- Page « Détail des dépenses » ------------------------------------
  # Table COMPLÈTE (aucun filtre — décision E5) avec les MÊMES arguments
  # que tbl_depenses_rv() de l'app (affectations + config normalisée) ;
  # la colonne « Ventilation » n'apparaît que si la ventilation existe.
  depenses_tbl <- tbl_depenses(depenses, affectations, config_vent)
  statuts_depenses <- if (!is.null(depenses_tbl))
    statuts_colonne_total(depenses_tbl) else NULL

  list(
    titre = champ_meta(metas, "nom"),
    sous_titre = paste0("Rapport généré le ", format_date_fr(date_rapport)),
    synthese = synthese,
    conso_budget = conso_budget,
    infos = infos,
    repartition = repartition_tbl,
    conso_annuelle = conso_annuelle_tbl,
    conso_exercice = conso_exercice_tbl,
    statuts_exercice = statuts_exercice,
    vent_conso_budget = vent_conso_budget_tbl,
    vent_conso_annuelle = vent_conso_annuelle_tbl,
    depenses = depenses_tbl,
    statuts_depenses = statuts_depenses,
    # Proportion numérique pour la tuile « Consommation du budget »
    # (couleur feu tricolore via rapport_typst_tuiles) — NULL si budget
    # inconnu.
    taux_conso = proportion,
    # Noms des fichiers de graphes (PNG déjà écrits par le downloadHandler
    # dans le même dossier que le .qmd) — NULL si aucun graphe.
    graphes = graphes
  )
}

# --- Génération du .qmd ------------------------------------------------

# Écrit le fichier Quarto (.qmd) du rapport dans `chemin_qmd`.
#
# `donnees` : liste produite par construire_donnees_rapport() (les champs
#   NULL sont OMIS — section correspondante absente du rapport) + champ
#   `graphes` optionnel : liste nommée fichier/legende, ex.
#   list(annuel = list(fichier = "graph_annuel.png",
#                      legende = "…"), ventilation = list(...)).
# `dossier` : répertoire du .qmd — contient rapport_tableaux.R, polices/
#   et les fichiers de graphes (chemins RELATIFS dans le .qmd — Quarto
#   résout par rapport au fichier d'entrée).
generer_qmd_rapport <- function(donnees, chemin_qmd, dossier) {

  # Titre = nom du projet — SANS repli vers « Tableau de bord budgétaire » :
  # sans nom (pas de métadonnées), AUCUNE métadonnée `title` n'est émise et
  # le template affiche le surtitre « Tableau de Bord Budgétaire » seul en
  # page de titre (l'en-tête de page se passe alors du « · projet »).
  titre <- donnees$titre
  if (!is.null(titre) && !nzchar(trimws(titre)))
    titre <- NULL
  sous_titre <- donnees$sous_titre

  # Chunk d'ouverture : chargement des constructeurs gt + données
  # sérialisées (code R — PAS de fichier de données binaire).
  setup <- c(
    "```{r}",
    "#| echo: false",
    "#| warning: false",
    "#| message: false",
    "library(gt)",
    sprintf("source(\"%s\")",
            file.path(normalizePath(dossier), "rapport_tableaux.R")),
    "",
    "# --- Données du rapport (sérialisées par l'application —",
    "#     construire_donnees_rapport(), v2/rapport.R) ---",
    sprintf("synthese <- %s", serialiser_objet_r(donnees$synthese)),
    sprintf("conso_budget <- %s", serialiser_objet_r(donnees$conso_budget)),
    sprintf("infos <- %s", serialiser_objet_r(donnees$infos)),
    sprintf("repartition <- %s", serialiser_objet_r(donnees$repartition)),
    sprintf("conso_annuelle <- %s", serialiser_objet_r(donnees$conso_annuelle)),
    sprintf("conso_exercice <- %s", serialiser_objet_r(donnees$conso_exercice)),
    sprintf("statuts_exercice <- %s",
            serialiser_objet_r(donnees$statuts_exercice)),
    sprintf("vent_conso_budget <- %s",
            serialiser_objet_r(donnees$vent_conso_budget)),
    sprintf("vent_conso_annuelle <- %s",
            serialiser_objet_r(donnees$vent_conso_annuelle)),
    sprintf("depenses <- %s", serialiser_objet_r(donnees$depenses)),
    sprintf("statuts_depenses <- %s",
            serialiser_objet_r(donnees$statuts_depenses)),
    sprintf("taux_conso <- %s", serialiser_objet_r(donnees$taux_conso)),
    "```",
    ""
  )

  # Ajout d'une section « tableau » (## titre optionnel + chunk R).
  ajouter_tableau <- function(lignes, titre_n2, code) {
    if (!is.null(titre_n2))
      lignes <- c(lignes, paste0("## ", titre_n2), "")
    c(lignes, "```{r}", "#| echo: false", strsplit(code, "\n")[[1]], "```", "")
  }

  # Ajout d'une figure Typst (bloc brut — largeur 100 % de la colonne,
  # légende numérotée « Figure N. » par le template). `titre_n2` = NULL :
  # pas de titre de niveau 2 — la figure introduit la section de niveau 1
  # (retours utilisateur du 26/12/2026).
  ajouter_graphe <- function(lignes, titre_n2, graphe) {
    if (!is.null(titre_n2))
      lignes <- c(lignes, paste0("## ", titre_n2), "")
    c(lignes, "```{=typst}",
      "#figure(",
      sprintf("  image(\"%s\", width: 100%%),", graphe$fichier),
      sprintf("  caption: [%s]", graphe$legende),
      ")",
      "```", "")
  }

  # PAS de table des matières (retirée à la demande de l'utilisateur du
  # 26/12/2026 — « non utile ») : toc: false (YAML) et aucun bloc #outline.
  corps <- c(
    # Inset des cellules réduit (le template Typst impose 6 pt de marge
    # interne par cellule — 12 pt perdus par colonne, fatals aux tableaux
    # denses en portrait) ; hérite par tout le document.
    "```{=typst}",
    "#set table(inset: 4pt)",
    "```",
    ""
  )

  # --- Section « Synthèse » --------------------------------------------
  # PAS de titre de niveau 2 : les tuiles introduisent la section
  # (retours utilisateur du 26/12/2026 — ex-« Synthèse budgétaire »,
  # tableau remplacé par les tuiles de l'onglet Synthèse).
  # `knitr::asis_output` OBLIGATOIRE : un `cat()` normal ferait échapper
  # les lignes `#…` (préfixe `## `) et envelopperait les clôtures
  # ```{=typst} dans une clôture de code à 4 backticks (knitr protège le
  # markdown des sorties de chunk — vérifié) : le bloc brut ne serait pas
  # reconnu par pandoc.
  sec <- character(0)
  if (!is.null(donnees$synthese))
    sec <- c(sec,
             "```{r}",
             "#| echo: false",
             "knitr::asis_output(paste(rapport_typst_tuiles(synthese, taux_conso),",
             "                        collapse = \"\\n\"))",
             "```",
             "")
  if (!is.null(donnees$conso_budget))
    sec <- ajouter_tableau(sec, "Consommation du budget",
                           "rapport_gt_conso_budget(conso_budget)")
  if (!is.null(donnees$infos))
    sec <- ajouter_tableau(sec, "Informations générales",
                           "rapport_gt_2col(infos, labels = c(\"Information\", \"Valeur\"))")
  if (length(sec) > 0)
    corps <- c(corps, "# Synthèse", "", sec)

  # --- Section « Vue annuelle » ----------------------------------------
  sec <- character(0)
  graphes <- donnees$graphes
  if (!is.null(graphes$annuel))
    sec <- ajouter_graphe(sec, NULL, graphes$annuel)
  if (!is.null(donnees$repartition))
    sec <- ajouter_tableau(sec, "Prévisionnel annuel",
                           "rapport_gt_annees(repartition)")
  if (!is.null(donnees$conso_annuelle))
    sec <- ajouter_tableau(sec, "Consommation annuelle",
                           "rapport_gt_annees(conso_annuelle)")
  if (!is.null(donnees$conso_exercice))
    sec <- ajouter_tableau(sec, "Consommation par exercice, CFI et eOTP",
                           "rapport_gt_conso_exercice(conso_exercice, statuts_exercice)")
  if (length(sec) > 0)
    corps <- c(corps, "# Vue annuelle", "", sec)
  # --- Section « Ventilation budgétaire » ------------------------------
  sec <- character(0)
  if (!is.null(graphes$ventilation))
    sec <- ajouter_graphe(sec, NULL, graphes$ventilation)
  if (!is.null(donnees$vent_conso_budget))
    sec <- ajouter_tableau(
      sec, "Consommation du budget",
      "rapport_gt_conso_budget(vent_conso_budget, vent_conso_budget$type_ligne)")
  if (!is.null(donnees$vent_conso_annuelle))
    sec <- ajouter_tableau(
      sec, "Consommation annuelle",
      "rapport_gt_annees(vent_conso_annuelle, vent_conso_annuelle$type_ligne)")
  if (length(sec) > 0)
    corps <- c(corps, "# Ventilation budgétaire", "", sec)

  # --- Section « Détail des dépenses » ---------------------------------
  # SECTION PAYSAGE : 11 colonnes illisibles en portrait A4 (constat sur
  # PDF test) — bascule explicite de la page en PAYSAGE avant le titre,
  # puis retour en portrait après le tableau (#set page : Typst démarre
  # une nouvelle page à chaque changement de géométrie — vérifié).
  # Marges réduites comme le portrait (retours utilisateur du
  # 26/12/2026) pour gagner de la largeur utile.
  if (!is.null(donnees$depenses))
    corps <- c(corps,
               "```{=typst}",
               "#set page(width: 297mm, height: 210mm,",
               "          margin: (x: 0.75in, y: 0.8in))",
               "```",
               "",
               "# Détail des dépenses",
               "",
               ajouter_tableau(character(0), NULL,
                               "rapport_gt_depenses(depenses, statuts_depenses)"),
               "```{=typst}",
               "#set page(width: 210mm, height: 297mm,",
               "          margin: (x: 0.75in, y: 0.9in))",
               "```",
               "")

  yml <- c(
    "---",
    # Titre émis SEULEMENT s'il y a un nom de projet (sinon le template
    # affiche le surtitre seul — cf. plus haut).
    if (!is.null(titre)) sprintf("title: %s", echapper_yaml(titre)),
    sprintf("subtitle: %s", echapper_yaml(sous_titre)),
    # Police du corps ET des titres — métadonnée mappée sur `font:` et
    # `heading-family:` du template Typst par typst-show.typ (vérifié).
    # À syncer avec rapport_police (rapport_tableaux.R).
    "mainfont: \"Open Sans\"",
    "lang: fr",
    "papersize: a4",
    # Marges réduites (défaut du template : 1,25 in ; 1 in / 1,1 in avant
    # les retours utilisateur du 26/12/2026 — « réduire un peu ») ;
    # métadonnée `margin` du template Typst (vérifié : appliquée dès la
    # première page, SANS saut de page — contrairement à un bloc brut
    # `#set page()` en corps de document).
    "margin:",
    "  x: 0.75in",
    "  y: 0.9in",
    # Sommaire RETIRÉ (demande utilisateur du 26/12/2026 — « non utile ») ;
    # toc: false de toute façon (le #outline de Quarto n'accepte pas de
    # taille — devenu sans objet).
    "toc: false",
    # Numérotation hiérarchique des sections (« 1 », « 1.1 » — vérifié).
    "section-numbering: \"1.1\"",
    "format:",
    "  typst:",
    # Réertoire des TTF (Open Sans) — relatif au .qmd (dossier/).
    "    font-paths: polices",
    # Template Typst personnalisé (bloc titre, en-tête/pied de page,
    # bordures des tableaux — v2/rapport/rapport-template.typ, copié dans
    # le dossier du .qmd par le downloadHandler).
    "    template: rapport-template.typ",
    "---",
    ""
  )

  writeLines(c(yml, setup, corps), chemin_qmd, useBytes = TRUE)
  invisible(chemin_qmd)
}

# --- Compilation -------------------------------------------------------

# Chemins candidats pour localiser l'exécutable Quarto, AVEC L'ORIGINE de
# chaque candidat (ordre de priorité) : option tbb_quarto, variables
# d'environnement TBB_QUARTO puis QUARTO_PATH (convention du paquet R
# quarto), PATH, puis emplacements d'installation courants — y compris les
# layouts VERSIONNÉS courants sur serveur Linux :
# /opt/quarto/<version>/bin/quarto (ex. 1.11.9),
# /opt/quarto-<version>/bin/quarto, ~/quarto-<version>/bin/quarto — et le
# quarto EMBARQUÉ par RStudio Server (/usr/lib/rstudio-server/bin/quarto/,
# éventuellement versionné).
# Retourne un data.frame (chemin, origine) — les chemins vides/NA sont
# écartés. La colonne « origine » documente la PROVENANCE de chaque
# candidat (utile au diagnostic — cf. diagnostic_quarto()).
candidats_quarto_details <- function() {
  home <- Sys.getenv("HOME")
  ajoute <- function(origine, chemins) {
    chemins <- as.character(chemins)
    chemins <- chemins[!is.na(chemins) & nzchar(chemins)]
    if (!length(chemins))
      return(NULL)
    data.frame(chemin = chemins, origine = origine,
               stringsAsFactors = FALSE)
  }
  out <- rbind(
    ajoute("option tbb_quarto", getOption("tbb_quarto", NULL)),
    ajoute("variable TBB_QUARTO", Sys.getenv("TBB_QUARTO", "")),
    ajoute("variable QUARTO_PATH", Sys.getenv("QUARTO_PATH", "")),
    ajoute("PATH (Sys.which)", Sys.which("quarto")),
    ajoute("emplacement courant", "/usr/local/bin/quarto"),
    ajoute("emplacement courant", "/usr/bin/quarto"),
    ajoute("emplacement courant", "/opt/quarto/bin/quarto"),
    ajoute("gisement /opt/quarto*/bin",
           Sys.glob("/opt/quarto*/bin/quarto")),
    ajoute("gisement versionné /opt/quarto*/*/bin",
           Sys.glob("/opt/quarto*/*/bin/quarto")),
    # Quarto EMBARQUÉ par RStudio Server (/usr/lib/rstudio-server/bin/quarto/,
    # éventuellement versionné) : binaire complet, présent sur les serveurs
    # qui hébergent à la fois RStudio Server et Shiny Server (cas de la
    # prod du 26/12/2026 — quarto introuvable partout d'autres alors que
    # RStudio le renvoyait via QUARTO_PATH, variable propre à la session
    # RStudio, invisible pour le processus Shiny lancé via `su --login`).
    ajoute("rstudio-server (quarto embarqué)",
           "/usr/lib/rstudio-server/bin/quarto/bin/quarto"),
    ajoute("gisement rstudio-server",
           Sys.glob("/usr/lib/rstudio-server/bin/quarto*/bin/quarto")),
    ajoute("emplacement courant", "/snap/bin/quarto"),
    ajoute("emplacement courant", "/home/linuxbrew/.linuxbrew/bin/quarto"),
    if (nzchar(home))
      ajoute("~/.local/bin", file.path(home, ".local/bin/quarto")),
    if (nzchar(home))
      ajoute("~/bin", file.path(home, "bin/quarto")),
    if (nzchar(home))
      ajoute("gisement ~/quarto*/bin",
             Sys.glob(file.path(home, "quarto*/bin/quarto"))),
    if (nzchar(home))
      ajoute("gisement versionné ~/quarto*/*/bin",
             Sys.glob(file.path(home, "quarto*/*/bin/quarto")))
  )
  if (is.null(out))
    return(data.frame(chemin = character(), origine = character(),
                      stringsAsFactors = FALSE))
  out
}

# Chemins candidats (vecteur caractères, ordre de priorité) — consume
# candidats_quarto_details() (source unique de la liste). Utilisé par
# chemin_quarto() et diagnostic_quarto().
chemins_quarto_candidats <- function() candidats_quarto_details()$chemin

# Chemin de l'exécutable Quarto — ROBUSTE au PATH restreint de Shiny Server
# (bug de prod du 26/12/2026 : « quarto --version » fonctionnait en terminal
# — 1.11.9 — mais pas dans l'app : Shiny Server lance l'app via
# « su --login », shell NON interactif — le PATH vient du profil de
# CONNEXION et non du ~/.bashrc interactif, dont le garde-fou « si non
# interactif, sortir » court-circuite même les ~/.profile qui le sourcent).
# Renvoie NULL si rien n'est trouvé (cf. diagnostic_quarto pour le log).
chemin_quarto <- function() {
  for (c in c(chemins_quarto_candidats(), "")) {
    if (nzchar(c) && file.exists(c))
      return(c)
  }
  # Repli FINAL : paquet `quarto` s'il est installé (QUARTO_PATH → PATH —
  # recherche un SOUS-ENSEMBLE des candidats ci-dessus : cette branche est
  # un filet de sécurité si la recherche du paquet s'étendait dans une
  # future version). PAS une dépendance forte (requireNamespace —
  # dégradation gracieuse si absent ; l'app fonctionne sans).
  if (requireNamespace("quarto", quietly = TRUE)) {
    p <- tryCatch(quarto::quarto_path(), error = function(e) NULL)
    if (!is.null(p) && nzchar(p) && file.exists(p))
      return(p)
  }
  NULL
}

# Diagnostic de localisation de Quarto — STRING MULTILIGNE pour le message
# d'erreur (et donc le log Shiny Server) : environnement technique du
# processus Shiny uniquement (utilisateur, HOME, PATH, cwd) + état de
# chaque chemin candidat. AUCUNE donnée utilisateur (RGPD respecté — ce
# sont des variables d'environnement serveur). Sert à répondre à
# « quarto marche en terminal mais pas dans l'app » : le log montre
# exactement ce que le processus Shiny voit.
diagnostic_quarto <- function() {
  cands <- chemins_quarto_candidats()
  etat <- if (length(cands))
    ifelse(nzchar(cands) & file.exists(cands), "OUI", "non") else character()
  paste0(
    "\n--- Diagnostic Quarto (environnement du processus Shiny) ---",
    "\nUSER    : ", Sys.getenv("USER", Sys.getenv("LOGNAME", "?")),
    "\nHOME    : ", Sys.getenv("HOME", "?"),
    "\nPATH    : ", Sys.getenv("PATH", "?"),
    "\ncwd     : ", getwd(),
    "\nwhich   : '", Sys.which("quarto"), "'",
    "\npackage quarto : ",
    if (requireNamespace("quarto", quietly = TRUE)) {
      qp <- tryCatch(quarto::quarto_path(), error = function(e) NULL)
      paste0("installé — quarto_path() : ",
             if (is.null(qp)) "NULL" else qp)
    } else "non installé",
    "\ncandidats :",
    paste0("\n  [", etat, "] ", ifelse(nzchar(cands), cands, "(vide)"),
           collapse = ""),
    "\n--- Fin du diagnostic ---"
  )
}

# Compile le .qmd du dossier avec Quarto (format Typst) et retourne le
# chemin du PDF produit. `quarto render --to typst` est OBLIGATOIRE :
# « --to pdf » (ou format pdf) force LaTeX (piège AGENTS.md). Le statut de
# sortie est vérifié ; stderr/stdout sont capturés (message d'erreur
# lisible en cas d'échec — pas de données utilisateur dans le message,
# uniquement la trace de compilation).
compiler_rapport <- function(dossier, timeout = 600) {
  qmd <- file.path(dossier, "rapport.qmd")
  pdf <- file.path(dossier, "rapport.pdf")

  # Quarto doit être joignable (cf. chemin_quarto — PATH restreint de
  # Shiny Server) — sinon message explicite AVEC diagnostic (la prod doit
  # avoir quarto + typst installés — décision D11 du PLAN.md).
  q <- chemin_quarto()
  if (is.null(q))
    stop("Quarto est introuvable sur le serveur (PATH et emplacements ",
         "courants ; option tbb_quarto ou variable d'environnement ",
         "TBB_QUARTO pour indiquer le chemin) — export PDF indisponible ",
         "(quarto + typst doivent être installés — D11).",
         diagnostic_quarto())

  sortie <- system2(
    q,
    args = c("render", shQuote(qmd), "--to", "typst"),
    stdout = TRUE, stderr = TRUE, timeout = timeout
  )
  statut <- attr(sortie, "status")
  # Trace de la sortie de compilation dans le log Shiny — diagnostic à
  # distance (avertissements Quarto/Typst inclus : police non résolue,
  # avertissements de rendu…). Uniquement la trace technique de Quarto,
  # AUCUNE donnée utilisateur (règle absolue AGENTS.md).
  message("[TBB] Rapport — sortie de la compilation Quarto :\n",
          paste(sortie, collapse = "\n"))
  if (!is.null(statut) && statut != 0)
    stop("Échec de la compilation Quarto/Typst (statut ", statut, ") :\n",
         paste(sortie, collapse = "\n"))
  if (!file.exists(pdf))
    stop("Aucun PDF produit par la compilation Quarto/Typst.")
  pdf
}

# --- Nom du fichier PDF ------------------------------------------------

# Nom du rapport exporté — convention v1 (nom_rapport de v1/index_dev.Rmd) :
# « tbb_<slug>_<date>.pdf », repli « tbb_<date>.pdf » sans nom de projet.
# Dépend de slug_projet() (app.R — même environnement après source()).
nom_fichier_rapport <- function(projet = NULL, date = lubridate::today()) {
  if (is.null(projet))
    return(paste0("tbb_", date, ".pdf"))
  paste0("tbb_", slug_projet(projet), "_", date, ".pdf")
}