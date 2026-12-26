# =============================================================
# TBB v2 — Tableau de Bord Budgétaire (bslib)
# =============================================================
#
# Application du chantier D (refonte bslib) — étapes E1 à E5
# implémentées (pipeline réactif, pages, ventilation, rapport PDF
# Quarto/Typst).
#
#   - thème bslib aux couleurs Ceped (chrome) ;
#   - polices Open Sans + Crimson Text auto-hébergées (v2/www/fonts/,
#     générées par scripts/get_fonts.R — RGPD : aucun appel Google/CDN
#     à l'exécution) ;
#   - navbar haute (menus déroulants + lien « TBB v1 » → v1/
#     + tiroir d'aide offcanvas) ;
#   - sidebar repliable à gauche (badge confidentialité, imports,
#     options, exports) ;
#   - pages : Synthèse, Vue annuelle, Dépenses, Ventilation (Rubriques /
#     Affectation des dépenses / Consommation par rubrique), Aide.
#
# Règle absolue (AGENTS.md) : aucune donnée utilisateur n'est conservée
# sur le serveur — mémoire de session et tempdir() uniquement.
#
# Production : ce fichier EST app.R (promotion v06 du 26/12/2026 — ex-
# app_dev.R ; Shiny Server cherche app.R dans v2/). En équivalence
# fonctionnelle avec v1.
# Lancement local : shiny::runApp("v2", port = 7801)
# =============================================================

library(shiny)
library(bslib)
# Données (E1+) : import Excel/ODS + verbues tidyverse. Même pile que la
# v1 (dépendances déjà confirmées — install_packages.R / README) ; aucun
# nouveau paquet. readxl (.xlsx) et readODS (.ods) partagent sheet + skip.
library(readxl)
library(readODS)
library(dplyr)
library(tidyr)
# E1 : graphiques (ggplot statique — décision D5) et tableaux interactifs
# (reactable — décision D4). Paquets déjà confirmés (install_packages.R /
# README) — aucun nouveau paquet.
library(ggplot2)
library(reactable)

# E5 — Rapport PDF (Quarto/Typst) : générateur du .qmd, sérialiseur des
# données (dput — PAS de saveRDS, règle absolue AGENTS.md) et compilation
# (v2/rapport.R). Chemin ROBUSTE au répertoire courant : « rapport.R »
# (cwd = v2/ — serveur Shiny), « v2/rapport.R » (racine du dépôt —
# harnais de tests), sinon à côté de CE fichier (option tbb_v2_fichier du
# harnais). `local = TRUE` évalue dans l'environnement appelant : les
# fonctions atterrissent dans le même env que celles de app.R
# (vérifié — harnais tbb_v2_charger()). `dossier_v2` : répertoire absolu
# de ce fichier — ressources du rapport (rapport_tableaux.R, polices/,
# rapport/rapport-template.typ, www/brand/logo.svg) référencées par le
# downloadHandler.
{
  chemin_rapport <- "rapport.R"
  if (!file.exists(chemin_rapport))
    chemin_rapport <- "v2/rapport.R"
  if (!file.exists(chemin_rapport)) {
    f_opt <- getOption("tbb_v2_fichier", NULL)
    if (!is.null(f_opt))
      chemin_rapport <- file.path(dirname(f_opt), "rapport.R")
  }
  if (!file.exists(chemin_rapport))
    stop("v2/rapport.R introuvable (cwd = ", getwd(),
         ") — résolution de chemin du bloc E5 de app.R à vérifier")
  source(chemin_rapport, local = TRUE)
  dossier_v2 <- dirname(normalizePath(chemin_rapport))
}

# Sonde DE DÉMARRAGE (une fois par lancement de l'app — IGNORÉE sous le
# harnais testthat, qui pose tbb_v2_fichier) : trace l'état de Quarto dans
# le log Shiny dès le démarrage, SANS clic sur « Rapport » — diagnostic à
# distance des environnements restreints (`su --login` : PATH du profil de
# connexion, ~/.bashrc non lu). Variables techniques uniquement, aucune
# donnée utilisateur (RGPD).
if (is.null(getOption("tbb_v2_fichier", NULL))) {
  q_sonde <- chemin_quarto()
  if (is.null(q_sonde))
    message("TBB v2 — Quarto INTROUVABLE au démarrage :\n",
            diagnostic_quarto())
  else
    message("TBB v2 — Quarto : ", q_sonde)
  rm(q_sonde)
}

# Helper (convention v1) ---------------------------------------
`%||%` <- function(x, y) if (is.null(x)) y else x
`%p%` <- function(x, y) paste0(x, y)   # concaténation (convention v1, import MAP)

# =============================================================
# Données — import & pipeline (E1) -----------------------------
# Fonctions PORTÉES À L'IDENTIQUE de la v1 (contrat figé — PLAN D.5 /
# AGENTS.md « Formats Excel attendus ») : mêmes offsets skip, mêmes
# validations, mêmes messages. Seule extension : l'import des
# métadonnées (et, en E4, de la ventilation) accepte aussi le format
# ODS — structure identique, seul le conteneur change (note ODS du PLAN).
# Aucune donnée n'est conservée : ces fonctions lisent un fichier de
# session (fichier$datapath) et retornent un data.frame en mémoire.
# =============================================================

# --- Dates ----------------------------------------------------
# A15 (limite documentée) : heuristique par colonne — max < 100000 ⇒ nums
# de série Excel (époque 1900) ; sinon timestamps POSIX (époque 1970).
# Extension v2 (ODS — note PLAN.md) : readODS ne renvoie pas les numéros
# de série pour les cellules datées mais des CHAÎNES FORMATÉES en français
# (« 01/09/2019 », jj/mm/aaaa), alors que readxl (.xlsx) renvoie les nums
# de série. Le repli ci-dessous ne s'active que si AUCUNE valeur de la
# colonne ne se convertit en numérique — le chemin xlsx (nums de série,
# NAs tolérés) est inchangé, conforme à la v1.
recoder_dates_excel <- function(x) {
  if (inherits(x, "Date")) return(x)
  nums <- suppressWarnings(as.numeric(x))
  if (any(!is.na(nums))) {
    if (max(c(0, nums), na.rm = TRUE) < 100000) {
      nums |>
        as.Date(origin = "1899-12-30")
    } else {
      nums |>
        lubridate::as_datetime(origin = "1969-12-31 24:00:00") |>
        as.Date()
    }
  } else {
    # chaînes de dates formatées (ODS) : jj/mm/aaaa (dmy, convention
    # française — readODS suit le format d'affichage de la cellule),
    # avec repli ISO aaaa-mm-jj (ymd) pour les cellules non reconnues.
    out <- rep(as.Date(NA), length(x))
    ok <- !is.na(x)
    if (any(ok)) {
      d <- suppressWarnings(lubridate::dmy(x[ok]))
      manqu <- is.na(d)
      if (any(manqu))
        d[manqu] <- suppressWarnings(lubridate::ymd(x[ok][manqu]))
      out[ok] <- d
    }
    out
  }
}

# A5 : noms de mois en français, indépendamment de la locale système.
mois_fr <- c("janvier", "février", "mars", "avril", "mai", "juin",
             "juillet", "août", "septembre", "octobre", "novembre", "décembre")

mois_fr_court <- c("janv.", "févr.", "mars", "avr.", "mai", "juin",
                   "juil.", "août", "sept.", "oct.", "nov.", "déc.")

# Date au format français : format_date_fr(x) ⇒ « 1 septembre 2019 » ;
# format_date_fr(x, abbrevie = TRUE) ⇒ « 1 sept 2019 ». Gère Date, POSIXct
# et NA (retourne NA pour les NA).
format_date_fr <- function(x, abbrevie = FALSE) {
  out <- rep(NA_character_, length(x))
  ok <- !is.na(x)
  if (!any(ok)) return(out)
  d <- as.Date(x[ok])
  m <- if (abbrevie) mois_fr_court else mois_fr
  jour <- as.integer(format(d, "%d"))
  jour <- ifelse(jour == 1L, "1er", as.character(jour))
  out[ok] <- paste0(jour, " ", m[as.integer(format(d, "%m"))], " ",
                    format(d, "%Y"))
  out
}

# --- Import métadonnées ----------------------------------------
# B.2 : offsets skip des feuilles (gabarit metadonnees_modele.xlsx). Point
# fragile (AGENTS.md) : modifier l'en-tête d'une feuille impose de mettre à
# jour la constante correspondante.
skip_feuille_metadonnees     <- 2
skip_feuille_repartition     <- 2
skip_feuille_personnel       <- 6
skip_feuille_autres_depenses <- 7

# Colonnes requises de chaque feuille du fichier métadonnées (contrat figé,
# AGENTS.md) — SOURCE UNIQUE DE VÉRITÉ : validation dans les lecture_* ET
# attendus documentés sur la page « Aide » de la v2. « notes » est optionnel
# (personnel, autres_depenses) ; la colonne éventuelle « total » est écartée.
cols_feuille_metadonnees     <- c("id", "description", "valeur")
cols_feuille_repartition     <- c("annee", "type", "montant")
cols_feuille_personnel       <- c("id", "annee", "description", "reserve", "paye")
cols_feuille_autres_depenses <- c("id", "nature", "annee", "description",
                                  "reserve", "engage", "paye", "bloque")

# Colonnes requises des feuilles du fichier de ventilation budgétaire
# (contrat figé, AGENTS.md « Ventilation budgétaire ») — SOURCE UNIQUE DE
# VÉRITÉ : validation dans valider_ventilation ET attendus documentés sur
# la page « Aide » de la v2. En-tête en ligne 1 (skip = 0), contrairement
# aux feuilles du fichier de métadonnées.
cols_feuille_configuration <- c("id_ventilation", "rubrique", "groupe",
                                "previsionnel", "notes")
cols_feuille_ventilation   <- c("id_ventilation", "id_depense", "notes")

# Lecture d'une feuille — Excel (.xlsx) ou ODS (.ods), structure identique.
# Détection par extension du nom de fichier ; readxl et readODS partagent
# `sheet` et `skip`. Retourne NULL en cas d'échec (tryCatch) — la sidebar
# affiche alors un message d'erreur (cf. contrat lecture_*).
lire_feuille_donnees <- function(fichier, feuille, skip) {
  if (is.null(fichier)) return(NULL)
  est_ods <- grepl("\\.ods$", fichier$name %||% "", ignore.case = TRUE)
  tryCatch(
    if (est_ods) {
      readODS::read_ods(fichier$datapath, sheet = feuille, skip = skip)
    } else {
      readxl::read_excel(fichier$datapath, sheet = feuille, skip = skip)
    },
    error = function(e) NULL
  )
}

lecture_metadonnees <- function(fichier) {
  if (is.null(fichier))
    return(NULL)
  metas_long <- lire_feuille_donnees(fichier, "metadonnees",
                                     skip_feuille_metadonnees)
  if (is.null(metas_long))
    return(NULL)

  cols_metadonnees <- cols_feuille_metadonnees
  if (!all(cols_metadonnees %in% names(metas_long)))
    return(NULL)

  metas_long
}

transformer_metas <- function(metas_long) {
  if (is.null(metas_long)) return(NULL)

  metas <- metas_long |>
    dplyr::filter(!is.na(id)) |>
    select(id, valeur) |>
    tidyr::pivot_wider(
      names_from = id,
      values_from = valeur
    ) |>
    mutate(
      # conversion des valeurs numériques (A2 : any_of évite une erreur si la
      # colonne est absente du fichier de métadonnées)
      across(
        any_of(c("budget", "frais_gestion")),
        as.numeric
      ),
      # conversion des dates (A2 : idem)
      across(
        any_of(c("debut", "fin")),
        recoder_dates_excel
      )
    )
  metas
}

# --- Import répartition budgétaire ------------------------------
# Feuille « repartition » du fichier métadonnées (même fichier, donc même
# détection Excel/ODS que les métadonnées). Colonnes : annee, type, montant.
lecture_repartition <- function(fichier) {
  if (is.null(fichier))
    return(NULL)

  repartition <- lire_feuille_donnees(fichier, "repartition",
                                      skip_feuille_repartition)

  cols_repartition <- cols_feuille_repartition
  if (!all(cols_repartition %in% names(repartition)))
    return(NULL)

  repartition |>
    dplyr::filter(!is.na(annee) & !is.na(type)) |>
    tidyr::replace_na(list(montant = 0))
}

# --- Import données RH ------------------------------------------
# Feuille « personnel » du fichier métadonnées. Colonnes requises : id,
# annee, description, reserve, paye (« notes » optionnel). La colonne
# éventuelle « total » (calculée dans le gabarit) est écartée.
lecture_personnel <- function(fichier) {
  if (is.null(fichier))
    return(NULL)

  personnel <- lire_feuille_donnees(fichier, "personnel",
                                    skip_feuille_personnel)

  cols_personnel <- cols_feuille_personnel
  if (!all(cols_personnel %in% names(personnel)))
    return(NULL)

  if (!"notes" %in% names(personnel))
    personnel$notes <- ""

  personnel <- personnel |>
    select(-any_of("total")) |>
    dplyr::filter(!is.na(id)) |>
    tidyr::replace_na(list(reserve = 0, paye = 0))

  if (nrow(personnel) == 0)
    return(tibble::tibble())

  personnel
}

# --- Import autres dépenses -------------------------------------
# Feuille « autres_depenses » du fichier métadonnées. Colonnes requises :
# id, nature, annee, description, reserve, engage, paye, bloque
# (« notes » optionnel). La colonne éventuelle « total » est écartée.
lecture_autres_depenses <- function(fichier) {
  if (is.null(fichier))
    return(NULL)

  autres_dep <- lire_feuille_donnees(fichier, "autres_depenses",
                                     skip_feuille_autres_depenses)

  if (is.null(autres_dep))
    return(NULL)

  cols_autres_dep <- cols_feuille_autres_depenses
  if (!all(cols_autres_dep %in% names(autres_dep)))
    return(NULL)

  if (!"notes" %in% names(autres_dep))
    autres_dep$notes <- ""

  autres_dep <- autres_dep |>
    select(-any_of("total")) |>
    dplyr::filter(!is.na(id))

  if (nrow(autres_dep) == 0)
    return(tibble::tibble())

  autres_dep
}

# --- Création du fichier des dépenses (E1.3) ------------------
# simplifier_depenses() : fonction PURE extraite verbatim du reactive
# depenses() de la v1 (chantier B.0, pour être testable — cf.
# tests/testthat/test-simplification.R). Les écritures compensatoires des
# engagements N-1 (paiement en N d'une commande engagée en N-1) peuvent
# induire des engagements négatifs ; la simplification reporte la part
# d'engagement négatif sur les blocages de fond PUIS sur les paiements,
# sans modifier le montant total de chaque dépense
# (reserve + engage + paye + bloque invariant).
simplifier_depenses <- function(dep) {
  dep |>
    mutate(
      correction_bloque = case_when(
        engage < 0 & abs(engage) <= bloque ~ abs(engage),
        engage < 0 & abs(engage) > bloque ~ bloque,
        TRUE ~ 0
      ),
      engage = engage + correction_bloque,
      bloque = bloque - correction_bloque
    ) |>
    mutate(
      correction_paye = case_when(
        engage < 0 & abs(engage) <= paye ~ abs(engage),
        engage < 0 & abs(engage) > paye ~ paye,
        TRUE ~ 0
      ),
      engage = engage + correction_paye,
      paye = paye - correction_paye
    ) |>
    select(-correction_paye, -correction_bloque)
}

# assembler_depenses() : fusion des quatre sources de dépenses en un
# fichier unique. Extraction PURE du corps du reactive depenses() de la v1
# (mêmes transformations, même ordre). Dans la v2 ce chemin de production
# a été remplacé par tableau_intermediaire() +
# depenses_depuis_intermediaire() (S7) ; assembler_depenses() est CONSERVÉ
# comme référence d'équivalence (tests equiv_jeu — jeux dotations et
# PRINCESSE, « ne casse rien »). Les sources manquantes sont des tibbles
# vides.
# Contrat de colonnes (cohérent sur les 4 sources) : nature, annee, id,
# description, reserve, engage, paye, bloque, notes. Les dépenses MAP
# portent en plus QUATRE colonnes auxiliaires conservées en mémoire mais
# JAMAIS affichées (exclues de tbl_depenses — cf. cols_tbl_depenses) :
# ae (AE consommés), cp (CP consommés), bf (blocages de fond) et sr
# (solde réservations) — sommes BRUTES. `paye` et `bloque` sont modifiées
# par la simplification ; `cp`, `bf` et `sr` non — `sr` redondante avec
# `reserve` (jamais modifiée à ce jour) est conservée par sécurité et
# symétrie (décision du 26/12/2026). NA pour les 3 autres sources
# (notion propre aux MAP).
assembler_depenses <- function(dep_p, dep_ad, dep_map, dep_sifac,
                               exclure_nulles = FALSE, simplifier = FALSE) {
  # Personnel (RH) : préfixe rh_, nature « Personnel », engage/bloqué nuls.
  if (is.null(dep_p) || nrow(dep_p) == 0) {
    dep_p <- tibble::tibble()
  } else {
    dep_p <- dep_p |>
      mutate(
        id = paste0("rh_", id),
        nature = "Personnel",
        engage = 0,
        bloque = 0
      ) |>
      select(nature, annee, id, description, reserve, engage, paye, bloque, notes)
  }

  # Autres dépenses (métadonnées) : préfixe dep_.
  if (is.null(dep_ad) || nrow(dep_ad) == 0) {
    dep_ad <- tibble::tibble()
  } else {
    dep_ad <- dep_ad |>
      select(nature, annee, id, description, reserve, engage, paye, bloque, notes) |>
      mutate(
        id = paste0("dep_", id)
      )
  }

  # Dépenses MAP : préfixe map_ (calcul_depenses_map fournit déjà engage
  # et les auxiliaires ae, cp, bf, sr — ces dernières transitent telles
  # quelles, cf. contrat).
  if (is.null(dep_map)) {
    dep_map <- tibble::tibble()
  } else {
    dep_map <- dep_map |>
      mutate(id = paste0("map_", id))
  }

  # Dépenses SIFAC : id déjà préfixé « sifac_ » par calcul_depenses_sifac.
  if (is.null(dep_sifac))
    dep_sifac <- tibble::tibble()

  dep <- bind_rows(dep_p, dep_ad, dep_map, dep_sifac)

  if (nrow(dep) == 0)
    return(NULL)

  dep <- dep |>
    arrange(annee, nature, id) |>
    tidyr::replace_na(
      list(reserve = 0, engage = 0, paye = 0, bloque = 0)
    ) |>
    mutate(
      montant = reserve + engage + paye + bloque
    ) |>
    relocate(montant, .before = reserve) |>
    relocate(nature, id, notes, .after = last_col())

  # masquer les dépenses nulles (option « exclure_dep_nulles », A24 : logiques).
  # Tolérance d'un demi-centime (cf. est_virtuellement_nul / tolerance_euros —
  # décision utilisateur du 26/12/2026) : un résidu flottant (ex. 0,003 € après
  # agrégations MAP) s'affiche « 0,00 » — la ligne doit être masquée, comme le
  # statut la qualifie de « Dépense nulle » (cohérence filtre ↔ statut).
  if (isTRUE(exclure_nulles)) {
    dep <- dep |>
      dplyr::filter(!est_virtuellement_nul(montant))
  }

  # simplification des dépenses (option « simplification_ae », A24)
  if (isTRUE(simplifier)) {
    dep <- simplifier_depenses(dep)
  }

  dep
}

# ids_depenses_dupliques() : détection d'identifiants de dépense en double
# (A12 — ex. même n° de flux SIFAC dans deux fichiers, ou id saisi deux fois
# dans les métadonnées). Un id en double provoque des inputId dupliqués sur
# la page Ventilation. Extraction PURE (reçoit le fichier de dépenses) ; le
# reactive v1 appelait depenses(). Les MAP ne sont pas concernées (regroupées
# par numéro à l'import).
ids_depenses_dupliques <- function(dep) {
  if (is.null(dep)) return(character(0))

  dep |>
    dplyr::count(id, name = "n") |>
    dplyr::filter(n > 1) |>
    dplyr::pull(id)
}

# --- Totaux budgétaire et des dépenses (E1.4) -----------------
# Extraction pure des reactives v1 (mêmes gardes). Les composantes
# simples (total_reserve/engage/paye/bloque = sum(dep$X, na.rm = TRUE))
# sont recalculées à la volée dans l'app ; seules la somme consommée,
# le budget hors frais de gestion et les ratios (avec gardes) sont
# formalisés ici.
#
# budget_total_hors_fg : budget « hors frais de gestion » = somme des
# montants de répartition dont le type est Personnel, Investissement ou
# Fonctionnement (le type « Frais de gestion », le cas échéant, exclu).
budget_total_hors_fg <- function(repartition) {
  if (is.null(repartition))
    return(NULL)

  repartition |>
    dplyr::filter(type %in% c("Personnel", "Investissement", "Fonctionnement")) |>
    pull(montant) |>
    sum(na.rm = TRUE)
}

# total_consomme : somme des quatre composantes des dépenses (NULL si
# aucune dépense — comme les total_* de la v1).
total_consomme <- function(dep) {
  if (is.null(dep))
    return(NULL)

  sum(dep$reserve, na.rm = TRUE) +
    sum(dep$engage,  na.rm = TRUE) +
    sum(dep$paye,    na.rm = TRUE) +
    sum(dep$bloque,  na.rm = TRUE)
}

# total_disponible : budget hors frais de gestion − consommé.
total_disponible <- function(dep, repartition) {
  budget   <- budget_total_hors_fg(repartition)
  consomme <- total_consomme(dep)

  if (is.null(budget) || is.null(consomme))
    return(NULL)

  budget - consomme
}

# proportion_consomme : consommé / budget hors frais de gestion.
proportion_consomme <- function(dep, repartition) {
  budget   <- budget_total_hors_fg(repartition)
  consomme <- total_consomme(dep)

  if (is.null(budget) || is.null(consomme))
    return(NULL)

  # A10 : garde contre la division par zéro (budget absent ou nul) — la
  # valueBox affiche alors uniquement le montant consommé (cas NULL).
  if (is.na(budget) || budget == 0)
    return(NULL)

  consomme / budget
}

# --- Couleurs des dépenses (Paul Tol « bright », E1.5) ---------
# Source unique de vérité (PLAN D.5) : palette Paul Tol bright. Chaque
# couleur porte le SENS MÉTIER de l'état de la dépense (décision
# utilisateur du 26/12/2026) : engagé (bleu, point de départ) →
# réservé (jaune, « en attente », vigilance) → payé (vert, fin du
# processus) ; bloqué (rouge, situation problématique). Prévisionnel
# (PÉTROLE de marque — même couleur que le badge « Budget total » de la
# Synthèse, dont c'est la somme du prévisionnel) ; Disponible = teal de
# la marque — solde structurel, PAS une composante de la dépense (hors
# palette Tol).
# Remplace l'ancienne rampe « froid→chaud » réservé→engagé→payé, où le
# rouge « payé » se lisait comme un danger. La v1 (gelée) conserve son
# ancienne palette — divergence assumée pour la v2. Le thème
# (theme_tbb) et les légendes dérivent d'ici ; les fonds de cellules de
# tableaux utilisent des teintes claires (teinte_cellule).
couleurs_depenses <- list(
  disponible   = "#3b9e95",  # teal marque (solde budgétaire)
  reserve      = "#CCBB44",  # jaune  (réservé — en attente, vigilance)
  engage       = "#4477AA",  # bleu   (engagé — point de départ)
  paye         = "#228833",  # vert   (payé — fin du processus)
  bloque       = "#B24C59",  # rouge foncé (bloqué — situation problématique ;
                             # #EE6677 assombri de 25 % pour le contraste AA
                             # du texte blanc — décision du 26/12/2026)
  previsionnel = "#003d4c",  # pétrole de marque (prévisionnel — cohérent
                             # avec le badge « Budget total » ; utilisé
                             # uniquement par echelle_conso, les graphes)
  inconnu      = "#BBBBBB"   # gris
)

# Feu tricolore de la tuile « Consommation du budget » (v2) : jauge de
# SEVERITE de la consommation du budget, distincte des composantes de la
# dépense (réservé / engagé / payé / bloqué — cf. couleurs_depenses).
# DÉCOUPLÉ de la palette des composantes (décision du 26/12/2026) : la
# jauge a sa propre sémantique (vert → moutarde → rouge → violet, Paul
# Tol bright) et ses hex LITTÉRAUX — les composantes ne lui fournissent
# plus leurs couleurs (sinon « vigilance » bleue et « alerte » verte
# après la recoloration métier). Couleur du texte : fg_lisible()
# (contraste WCAG).
couleurs_conso <- list(
  ok        = "#228833",  # vert     #228833 (consommation maîtrisée)
  vigilance = "#CCBB44",  # moutarde #CCBB44 (consommation élevée)
  alerte    = "#EE6677",  # rouge    #EE6677 (consommation très élevée)
  critique  = "#AA3377",  # violet   #AA3377 (consommation critique)
  inconnu   = "#BBBBBB"   # gris     #BBBBBB (budget inconnu)
)

# NOTE — libellé « Engagé (non payé) » : l'espace entre « (non » et « payé) »
# est un espace INSÉCABLE (U+00A0 — octets C2 A0 en UTF-8) et non un espace
# ordinaire (décision utilisateur du 26/12/2026) : la chaîne ne doit jamais
# se couper entre « (non » et « payé) » (tuiles, en-têtes de colonnes,
# légendes des graphes). L'espace insécable est utilisé PARTOUT (y compris
# dans les noms de colonnes et les tests) — ne pas le remplacer par un
# espace ordinaire, sinon les références/jointures sur la colonne cassent.

# Échelle des graphiques de consommation : les 5 niveaux dans l'ordre des
# factors de plot_conso_annuelle (prévisionnel, bloqué, réservé, engagé
# (non payé), payé) — mêmes NIVEAUX que la v1, dérivée de
# couleurs_depenses (couleurs DIFFÉRENTES : v2 recolorées selon le sens
# métier, décision du 26/12/2026 — la v1 gelée conserve son ancienne rampe).
# DEUX ÉCARTS PAR RAPPORT AUX COMPOSANTES (décision utilisateur du
# 26/12/2026 — lisibilité des barres empilées) :
#   - engagé (non payé) → CYAN #66CCEE (l'ancien cyan du prévisionnel) :
#     « début du process », plus clair — la limite avec le vert « payé »
#     était difficile à distinguer avec le BLEU des composantes. Le bleu
#     RESTE la couleur d'Engagé ailleurs (tuiles, tableaux, tags) ;
#   - prévisionnel → PÉTROLE de marque #003d4c (cf. couleurs_depenses et
#     le badge « Budget total » de la Synthèse — la somme du prévisionnel).
echelle_conso <- c(
  couleurs_depenses$previsionnel,  # prévisionnel (pétrole de marque)
  couleurs_depenses$bloque,        # bloqué (rouge)
  couleurs_depenses$reserve,       # réservé (jaune)
  "#66CCEE",                       # engagé (non payé) — cyan (cf. ci-dessus)
  couleurs_depenses$paye           # payé (vert)
)

# Couleur de texte lisible (noir ou blanc) selon la luminance relative
# d'un fond hex : seuil WCAG 0.179 (point où noir et blanc ont le même
# contraste) — au-dessus, texte noir ; en dessous, texte blanc. Garantit
# un contraste ≥ 4,5:1 (AA « texte large », le cas des value boxes) pour
# toute la palette Paul Tol bright (certains fonds sont clairs : cyan,
# jaune, gris — le blanc y serait illisible).
# EXCEPTION (décision utilisateur du 26/12/2026) : les couleurs saturées
# du cycle de la dépense — payé (vert) et bloqué (rouge foncé) — et le
# teal de la marque (disponible) portent du texte BLANC même si WCAG
# préférerait le noir (cohérence visuelle des tags/tuiles ; le bleu
# engagé était déjà blanc). Le feu tricolore (couleurs_conso) n'est pas
# concerné : ses couleurs PLEINES ne sont rendues qu'en teinte claire
# (teinte_cellule → texte noir).
fg_blanc_force <- c(couleurs_depenses$paye, couleurs_depenses$bloque,
                    couleurs_depenses$disponible)

fg_lisible <- function(bg) {
  if (tolower(bg) %in% tolower(fg_blanc_force))
    return("#ffffff")
  v <- grDevices::col2rgb(bg)[, 1] / 255
  lin <- ifelse(v <= 0.03928, v / 12.92, ((v + 0.055) / 1.055)^2.4)
  lum <- 0.2126 * lin[1] + 0.7152 * lin[2] + 0.0722 * lin[3]
  if (lum > 0.179) "#000000" else "#ffffff"
}

# Teinte CLAIRE de fond de cellule de tableau : couleur de composante
# mélangée à du blanc (décision : les fonds de cellules utilisent des
# couleurs douces — cf. note « Paul Tol light » plus haut). `part_couleur`
# = part de la couleur de composante (le reste étant du blanc) ; 0.2 donne
# un pastel lisible avec le texte sombre par défaut tout en identifiant la
# cellule à sa composante (réservé / engagé / payé / bloqué). Utilisée par
# reactable_std( surbrillance_non_nul ) pour mettre en évidence les montants
# non nuls du détail des dépenses.
teinte_cellule <- function(couleur, part_couleur = 0.2) {
  rgb <- grDevices::col2rgb(couleur)[, 1]
  melange <- round(rgb * part_couleur + 255 * (1 - part_couleur))
  grDevices::rgb(melange[1], melange[2], melange[3], maxColorValue = 255)
}

# --- Helpers de formatage (E1.5) --------------------------------
# Portés de la v1 : NA-safe, format français. label_euro : « — » pour les
# valeurs manquantes (A1 — scales::label_dollar plante sur NA) ;
# label_pourcent : décimale « , » (A6) ; div_protegee : division protégée
# (A10 — NA si dénominateur absent ou nul).
label_euro_base <- scales::label_dollar(
  accuracy = .01,
  prefix = "",
  suffix = " €",
  decimal.mark = ","
)

label_euro <- function(x) {
  if (length(x) == 0) return(character(0))
  out <- rep("—", length(x))
  ok <- !is.na(x)
  if (any(ok)) out[ok] <- label_euro_base(x[ok])
  out
}

label_pourcent <- function(x) {
  out <- rep("—", length(x))
  ok <- !is.na(x)
  if (any(ok)) out[ok] <- scales::percent(x[ok], accuracy = .1,
                                        decimal.mark = ",")
  out
}

div_protegee <- function(numerateur, denominateur) {
  ifelse(
    is.na(denominateur) | denominateur == 0,
    NA_real_,
    numerateur / denominateur
  )
}

label_euro_bis <- scales::label_dollar(
  accuracy = .01,
  prefix = "",
  suffix = "&nbsp;€",
  decimal.mark = ",",
  big.mark = "&nbsp;"
)

label_euro_gras <- function(x, prefixe = "") {
  paste0(
    if_else(x != 0, "<strong>", ""),
    prefixe,
    label_euro(x),
    if_else(x != 0, "</strong>", "")
  )
}

# --- Consommation annuelle (E1.5) --------------------------------
# Agrégation PURE (extraction du reactive v1) : somme par (année, nature)
# des quatre composantes + du montant total (consommé). Le reactive v2
# (E1.6) l'appelle sur depenses() ; le graph et le tableau (affichages)
# sont construits sur cette agrégation lors de la page « Consommation ».
consommation_annuelle <- function(dep) {
  if (is.null(dep))
    return(NULL)

  dep |>
    dplyr::group_by(annee, nature) |>
    dplyr::summarise(
      reserve = sum(reserve),
      engage = sum(engage),
      paye = sum(paye),
      bloque = sum(bloque),
      consomme = sum(montant),
      .groups = "drop"
    )
}

# --- Consommation annuelle : tableau et graphe (E1) ----------------
# Portés de la v1 (reactives tableau_consommation_annuelle et
# plot_conso_annuelle) en fonctions PURES prenant (conso, rep) —
# testables hors session. `conso` est l'agrégation de
# consommation_annuelle() ; `rep` la feuille `repartition` des
# métadonnées (NULL si pas de prévisionnel). L'alerte « natures sans
# prévisionnel » (alertes_natures_sans_previsionnel) a été SUPPRIMÉE le
# 26/12/2026 (décision S17) — la garde D9 reste dans les tableaux
# (prévisionnel 0 et part « — »).

# Tableau de synthèse de la consommation annuelle — orientation NON
# transposée (décision utilisateur du 26/12/2026) : une ligne par nature
# de dépense, UNE COLONNE PAR ANNÉE (montant consommé) et une colonne
# « Total » (somme des années — affichée en GRAS par le rendu,
# `colonnes_grasses` de reactable_std). Les indicateurs par nature
# (Prévisionnel, Part consommée, Disponible) ont été RETIRÉS de ce
# tableau (même décision) : le prévisionnel par année a sa propre table
# « Prévisionnel annuel » (tableau_repartition) et la consommation par
# nature sa tuile « Consommation du budget » sur la page Synthèse
# (tableau_conso_budget). Montants NUMÉRIQUES (décision du 26/12/2026 :
# tri numérique + détection des non-nuls/négatifs/zéros) — formatage
# `colFormat` côté rendu (reactable_std) et négatifs en rouge
# (style_rouge_negatif). L'ancienne version était transposée (natures en
# colonnes — helper transposer_synthese, supprimé le 26/12/2026).
# NB : les noms de colonnes ne doivent JAMAIS être vides — jsonlite (le
# sérialiseur de reactable) convertit un nom de colonne vide en « 1 »
# (repli positionnel) alors que les définitions de colonnes gardent « »,
# d'où une désynchronisation data/colonnes (tableau non rendu côté
# client) — piège hérité de la version transposée.
tableau_consommation_annuelle <- function(conso) {
  if (is.null(conso))
    return(NULL)

  # arrange(nature, annee) : lignes alphabétiques par nature ; les
  # colonnes d'années sont réordonnées CROISSANTES après le pivot (les
  # noms de colonnes produits par pivot_wider sont des chaînes).
  # group_by/summarise PRÉALABLE indispensable : pivot_wider CONSERVE
  # les autres colonnes comme identifiants (reserve/engage/paye/bloque
  # de `conso`) — sans lui, rowSums sommerait aussi ces composantes.
  tbl <- conso |>
    dplyr::group_by(nature, annee) |>
    dplyr::summarise(consomme = sum(consomme, na.rm = TRUE),
                     .groups = "drop") |>
    dplyr::arrange(nature, annee) |>
    tidyr::pivot_wider(
      names_from = annee,
      values_from = consomme,
      values_fill = 0
    ) |>
    # Total par ligne (somme des années) — rowSums explicite, indépendant
    # de l'état du regroupement (cf. lignes_groupees_ventilation).
    dplyr::mutate(Total = rowSums(across(where(is.numeric))))

  colonnes_annees <- setdiff(names(tbl), c("nature", "Total"))
  nums <- suppressWarnings(as.numeric(colonnes_annees))
  if (length(colonnes_annees) && !any(is.na(nums)))
    colonnes_annees <- colonnes_annees[order(nums)]

  tbl[, c("nature", colonnes_annees, "Total")] |>
    dplyr::rename(`Nature des dépenses` = nature)
}

# Thème ggplot des graphes de consommation (décision utilisateur du
# 26/12/2026 — « un thème plus moderne », remplace theme_classic) :
# dérivé de theme_minimal, accordé à l'identité de l'app :
#   - police Open Sans (installée système — rendu PNG serveur ; même
#     police que l'interface) ;
#   - ni ticks, ni grille mineure — zéro chartjunk ; la grille CLAIRE
#     de l'axe des valeurs est réglée graphe par graphe (y pour le
#     graphe annuel, x pour le graphe ventilation en barres
#     horizontales — l'axe catégoriel est éteint explicitement) ;
#   - bandeaux de facettes en GRAS PÉTROLE de marque, sans fond, et
#     HORIZONTAUX (angle = 0 — décision du 26/12/2026) : le défaut de
#     theme_minimal (angle 90°) rendait les libellés difficilement
#     lisibles et ROGNAIL les noms longs (graphe ventilation) ;
#   - texte des axes adouci (gris chaud, assorti au charbon de l'app) ;
#   - LÉGENDE EN BAS (décision utilisateur du 26/12/2026 — harmonisation
#     des deux graphes en barres horizontales : la légende à droite
#     compressait la surface de tracé).
theme_gg_tbb <- function(base_size = 12) {
  ggplot2::theme_minimal(base_size = base_size) +
    ggplot2::theme(
      text = ggplot2::element_text(family = "Open Sans"),
      panel.grid.minor = ggplot2::element_blank(),
      axis.ticks = ggplot2::element_blank(),
      axis.text = ggplot2::element_text(colour = "#55514c"),
      strip.text = ggplot2::element_text(face = "bold", colour = "#003d4c"),
      # Bandeaux des facettes de LIGNES (à gauche) : HORIZONTAUX.
      # Hérite de strip.text (gras pétrole) — seul l'angle change.
      strip.text.y.left = ggplot2::element_text(angle = 0),
      strip.background = ggplot2::element_blank(),
      legend.background = ggplot2::element_blank(),
      legend.position = "bottom"
    )
}

# Taille de base du texte d'un graphe (paramètre `base_size` de
# theme_gg_tbb — réduit GLOBALEMENT titre / axes / légende / bandeaux) :
# RÉDUITE à 9 quand il y a beaucoup de facettes (un bandeau par exercice
# ou par rubrique), 10 sinon — seuil >= 10 facettes (retours utilisateur
# du 26/12/2026 : au-delà, le texte complet rend le graphe illisible).
# Défaut initial ramené de 12 à 10 (retour utilisateur du 26/12/2026 —
# texte trop grand, particulièrement dans le rapport où les graphes sont
# embarqués en 6,5 in de large). PURE (testable) ; consommée par
# plot_conso_annuelle et plot_conso_ventilation (app ET rapport — mêmes
# fonctions de tracé).
taille_base_ggplot <- function(n_facettes) {
  if (n_facettes >= 10) 9 else 10
}

# Graphe : barres empilées HORIZONTALES, un bandeau par exercice —
# prévisionnel
# (feuille repartition) et composantes consommées. C6 / décision D5 :
# ggplot statique (et non plotly) ; les montants exacts restent dans le
# tableau de synthèse. Mêmes NIVEAUX que la v1 (echelle_conso) mais
# couleurs v2 recolorées selon le sens métier (décision du 26/12/2026 —
# la v1 gelée conserve son ancienne rampe).
# Ajustements (décisions utilisateur du 26/12/2026) :
#   - PAS de colonne « TOTAL » dans le graphe : la barre TOTAL (somme des
#     exercices) écrasait les colonnes annuelles ;
#   - sans dépense mais avec métadonnées (feuille repartition) : le
#     graphe affiche SEULEMENT le prévisionnel (un seul groupe) ;
#   - thème MODERNE (theme_gg_tbb) + grille claire sur l'axe des valeurs
#     (lisibilité). Une bordure blanche des segments avait été envisagée
#     (limite bleu/vert difficile à distinguer), puis écartée :
#     l'échange de couleurs de echelle_conso (S16 — cyan/pétrole) rend
#     la délimitation inutile ;
#   - BARRES HORIZONTALES (décision du 26/12/2026 — harmonisation avec
#     le graphe « Consommation par rubrique ») : un bandeau par exercice
#     (facettes en LIGNES), deux barres par exercice (« prévisionnel » /
#     « consommé » en y) — les exercices passent de colonnes étroites à
#     des lignes pleine largeur, et la rotation 45° des libellés n'est
#     plus nécessaire.
plot_conso_annuelle <- function(conso, rep) {
  if (is.null(conso) && is.null(rep))
    return(NULL)

  if (is.null(conso)) {
    # Aucune dépense, métadonnées présentes : prévisionnel seul.
    conso <- rep |>
      dplyr::filter(montant != 0) |>
      mutate(groupe = "prévisionnel", type = "prévisionnel")
    niveaux_groupe <- "prévisionnel"
  } else {
    conso <- conso |>
      select(-consomme) |>
      pivot_longer(
        cols = -c(annee, nature),
        names_to = "type",
        values_to = "montant"
      ) |>
      mutate(groupe = "consommé") |>
      dplyr::filter(montant != 0)

    if (!is.null(rep)) {
      previ <- rep |>
        mutate(
          nature = type,
          groupe = "prévisionnel",
          type = "prévisionnel"
        )
      conso <- bind_rows(conso, previ)
    }
    niveaux_groupe <- c("prévisionnel", "consommé")
  }

  # Sans colonne « TOTAL » (voir en-tête) — seuls les exercices.
  conso <- conso |>
    mutate(annee = as.character(annee))

  # Un bandeau par exercice : texte global réduit si >= 10 facettes
  # (retours utilisateur du 26/12/2026 — cf. taille_base_ggplot).
  n_facettes <- dplyr::n_distinct(conso$annee)

  conso$groupe <- factor(conso$groupe, levels = niveaux_groupe)
  conso$type <- factor(
    conso$type,
    levels = c("prévisionnel", "bloque", "reserve", "engage", "paye"),
    labels = c("prévisionnel", "bloqué", "réservé", "engagé (non payé)", "payé")
  )

  ggplot(conso) +
    aes(y = groupe, fill = type, weight = montant) +
    geom_bar(position = "stack") +
    facet_grid(rows = vars(annee), switch = "y", drop = FALSE) +
    labs(x = NULL, y = NULL, fill = NULL) +
    scale_fill_manual(
      values = echelle_conso,
      drop = FALSE
    ) +
    scale_x_continuous(label = label_euro) +
    theme_gg_tbb(base_size = taille_base_ggplot(n_facettes)) +
    theme(
      # Grille claire sur l'axe des valeurs (x — barres HORIZONTALES)
      # SEULEMENT ; l'axe catégoriel (y) est éteint explicitement (la
      # grille mineure et les ticks sont déjà éteints par theme_gg_tbb).
      panel.grid.major.y = element_blank(),
      panel.grid.major.x = element_line(colour = "grey90", linewidth = 0.4),
      strip.placement = "outside"
    )
}

# --- Tables interactives & exports (port C5/D4) -------------------
# Interface reactable en français + tableau standard + boutons d'export
# (CSV / Excel / ODS / impression navigateur). Le mécanisme est réutilisé
# par les tableaux MAP / SIFAC / ventilation (E2–E4). Porté de la v1
# (lang_fr, reactable_std, boutons_export_std, nom_export_tableau,
# ecrire_export_tableau, enregistrer_exports_tableau) ; seuls les
# paquets confirmés sont utilisés (reactable, writexl, readODS, stringr,
# stringi, lubridate).

lang_fr <- reactableLang(
  searchPlaceholder = "Rechercher",
  noData = "Aucune donnée",
  pageNext = "Suivant",
  pagePrevious = "Précédent",
  pageNumbers = "{page} / {pages}",
  pageInfo = "Lignes {rowStart}–{rowEnd} sur {rows}",
  pageSizeOptions = "Afficher {rows}",
  pageNextLabel = "Page suivante",
  pagePreviousLabel = "Page précédente",
  pageNumberLabel = "Page {page}",
  pageJumpLabel = "Aller à la page",
  pageSizeOptionsLabel = "Lignes par page",
  sortLabel = "Trier {name}",
  filterLabel = "Filtrer {name}",
  filterPlaceholder = ""
)

# Fonction de style PAR CELLULE pour la surbrillance des valeurs non nulles :
# renvoie une fonction capturant `fond` (couleur de fond claire). PIÈGES ÉVITÉS
# (bug constaté — même famille que enregistrer_exports_tableau) :
#  1. clôture R : une fonction anonyme dans la boucle `for` partagerait `fond`
#     entre itérations (toutes les cellules la DERNIÈRE couleur) ;
#  2. évaluation PARESSEUSE : passé en argument, `fond` n'est une promesse
#     évaluée à sa PREMIÈRE utilisation — or la fonction interne ne l'utilise
#     qu'au RENDU (après la boucle), où `col` a sa dernière valeur de boucle
#     (« Notes », absente du vecteur → NA → col2rgb(NA) = BLANC). `force(fond)`
#     évalue la promesse PENDANT l'itération (col encore correct) et fige la
#     valeur dans l'environnement d'exécution.
# Cellules NUMÉRIQUES (cas de l'application — les montants restent
# numériques pour le tri) : non nulle si réellement non nulle
# (est_virtuellement_nul — tolérance demi-centime, ALIGNÉE sur l'arrondi
# 2 décimales de colFormat, pour éviter qu'un résidu flottant type 1e-13
# soit surligné alors qu'affiché « 0,00 € »). Chaînes label_euro
# (rétrocompatibilité) : non nulles si non vides et différentes des
# marqueurs « — » (NA) et « 0,00 € » (zéro).
creer_style_surbrillance <- function(fond) {
  force(fond)
  marqueurs <- c(label_euro(NA_real_), label_euro(0))
  function(value, rowIndex) {
    non_nul <- if (is.numeric(value)) {
      !is.na(value) && !est_virtuellement_nul(value)
    } else if (is.character(value)) {
      !is.na(value) && nzchar(value) && !(value %in% marqueurs)
    } else {
      FALSE
    }
    if (non_nul) {
      list(background = fond, fontWeight = "bold")
    }
  }
}

# Style des montants NÉGATIFS (décision utilisateur du 26/12/2026) :
# en rouge du thème (danger — #B24C59, synchronisé sur
# couleurs_depenses$bloque, « situation problématique ») — reports
# d'engagement de la tuile « Consommation par exercice, CFI et eOTP »
# et détail des dépenses (simplification désactivée). Cellules
# NUMÉRIQUES (cas de l'application — montants numériques pour le tri) :
# rouge si réellement négatif (value < -tolerance_euros, aligné sur
# l'arrondi 2 décimales de colFormat), gris si nul quand
# `gris_si_nul = TRUE` (texte gris atténué #9a938c — tuile, décision du
# 26/12/2026) ; le rouge garde la priorité (un négatif n'est pas « nul »).
# Chaînes label_euro (rétrocompatibilité) : signe moins en préfixe.
style_rouge_negatif <- function(gris_si_nul = FALSE) {
  marque_nul <- label_euro(0) # « 0,00 € »
  function(value, rowIndex) {
    if (is.numeric(value)) {
      if (!is.na(value) && value < -tolerance_euros)
        return(list(color = unname(couleurs_depenses$bloque)))
      if (isTRUE(gris_si_nul) && est_virtuellement_nul(value))
        return(list(color = "#9a938c"))
      return(NULL)
    }
    if (is.character(value) && !is.na(value)) {
      v <- trimws(value)
      if (startsWith(v, "-"))
        return(list(color = unname(couleurs_depenses$bloque)))
      if (isTRUE(gris_si_nul) && identical(v, marque_nul))
        return(list(color = "#9a938c"))
    }
    NULL
  }
}

# Tableau de données standard — reactable avec pagination native (seule
# la page courante est rendue dans le DOM), recherche et interface en
# français. Les NA s'affichent en cellules vides (comme DT).
#   colonnes_euro    : colonnes numériques formatées en montants PAR
#                      REACTABLE (colFormat, locale « fr » : 2 décimales,
#                      séparateur de milliers, suffixe « € » — « 1 234,56 € »).
#                      Les DONNÉES restent NUMÉRIQUES (tri numérique, détection
#                      des non-nuls/négatifs/zéros) — décision du 26/12/2026
#                      (le label_euro pré-formaté en chaînes cassait le tri et
#                      la surbrillance) ;
#   colonnes_grasses : colonnes en gras ;
#   colonnes_largeur : largeurs de colonnes (vecteur nommé, en pixels).
#                      Les colonnes SANS largeur partagée l'espace restant
#                      (reactable, fullWidth) — utile pour donner toute la
#                      place disponible à une colonne de texte (ex.
#                      « Description »). Les noms absentes du tableau sont
#                      IGNORÉS (reactable erroit sinon — ex. la colonne
#                      « Ventilation » n'existe que si un fichier est chargé).
#   pagination       : TRUE (table affichée, pagination native) ou FALSE
#                      (TOUTES les lignes dans le DOM — table « impression »
#                      cachée, clonée par imprimer_tableau) ;
#   searchable       : TRUE (encadré de recherche) ou FALSE (table
#                      d'impression : pas de contrôle inutile dans le clone).
#   surbrillance_non_nul : vecteur nommé colonne -> couleur de composante
#                      (hex, cf. couleurs_depenses). Dans ces colonnes, les
#                      cellules non nulles (et non NA) sont mises en évidence :
#                      fond clair de la couleur de composante (teinte_cellule)
#                      + gras. Utilisé pour le détail des dépenses
#                      (réservé / engagé / payé / bloqué).
#   tags_statut        : liste(colonne, label, couleur) — la colonne
#                      `colonne` est rendue en TAGS de couleur (statuts de
#                      dépense, cf. statut_depense) : le montant reste
#                      affiché (format des colonnes euro) dans un tag au
#                      fond de la couleur du statut ; le libellé du statut
#                      est une info-bulle native (attribut title). label
#                      vide/NA → valeur brute (pas de tag).
#   show_page_size     : TRUE → sélecteur « Lignes par page » sous le
#                      tableau (décision utilisateur du 26/12/2026 :
#                      l'utilisateur règle lui-même le nombre de lignes
#                      affichées) ; FALSE (défaut) : pagination simple.
#   colonnes_cachees   : vecteur de noms de colonnes À MASQUER à
#                      l'affichage (colDef(show = FALSE) — jamais
#                      rendues) mais CONSERVÉES dans les données (exports
#                      CSV/Excel/ODS inchangés) ; détail des dépenses :
#                      Nature / Identifiant / Notes, exposées dans la
#                      modale de détail (clic sur la Description —
#                      décision utilisateur du 26/12/2026).
#   renderers          : liste nommée colonne -> fonction de cellule
#                      (valeur, index) — renderer personnalisé (ex. lien
#                      cliquable sur la Description, cf.
#                      creer_cellule_lien_description).
#   selection          : NULL (pas de sélection) ou « multiple » /
#                      « single » — colonne de cases à cocher (reactable).
#                      Les lignes cochées arrivent dans l'input
#                      `<outputId>__reactable__selected` (indices 1-based
#                      relatifs aux DONNÉES rendues) ; la sélection est
#                      ré-initialisée par reactable quand les données
#                      changent (>= 0.3.0) et peut être effacée de gré à
#                      gré par updateReactable(outputId, selected =
#                      integer(0)). PARAMÈTRE JAMAIS UTILISÉ À JOUR :
#                      l'affectation par lot de la ventilation (unique
#                      usager de la sélection contrôlée) a été supprimée
#                      le 26/12/2026 — remplacée par l'édition en place
#                      des cellules (cf. creer_cellule_edition_*).
reactable_std <- function(data, colonnes_euro = NULL, colonnes_grasses = NULL,
                          colonnes_largeur = NULL,
                          pagination = TRUE, searchable = TRUE,
                          surbrillance_non_nul = NULL,
                          tags_statut = NULL,
                          show_page_size = FALSE,
                          colonnes_cachees = NULL,
                          renderers = NULL,
                          styles = NULL,
                          selection = NULL) {
  colonnes <- list()
  presentes <- colnames(data)
  candidates <- union(union(colonnes_euro, colonnes_grasses),
                      names(colonnes_largeur))
  if (!is.null(surbrillance_non_nul))
    candidates <- union(candidates, names(surbrillance_non_nul))
  if (!is.null(tags_statut))
    candidates <- union(candidates, tags_statut$colonne)
  if (!is.null(colonnes_cachees))
    candidates <- union(candidates, colonnes_cachees)
  if (!is.null(renderers))
    candidates <- union(candidates, names(renderers))
  if (!is.null(styles))
    candidates <- union(candidates, names(styles))
  for (col in intersect(candidates, presentes)) {
    # Styles COMPOSÉS quand une colonne cumule (ex. « Total » gras +
    # rouge si négatif) : surbrillance des non-nuls, gras, styles
    # personnalisés (paramètre `styles`, liste nommée colonne ->
    # fonction(value, rowIndex) -> liste CSS).
    fragments <- list()
    if (!is.null(surbrillance_non_nul) &&
        col %in% names(surbrillance_non_nul))
      fragments <- c(fragments, list(
        creer_style_surbrillance(
          teinte_cellule(unname(surbrillance_non_nul[col])))))
    if (col %in% colonnes_grasses)
      fragments <- c(fragments, list(function(value, rowIndex) {
        list(fontWeight = "bold")
      }))
    if (!is.null(styles) && col %in% names(styles))
      fragments <- c(fragments, list(styles[[col]]))
    style_col <- if (!length(fragments)) {
      NULL
    } else if (length(fragments) == 1) {
      fragments[[1]]
    } else {
      # PIÈGE ÉVITÉ (closure en boucle — MÊME famille que force(fond) dans
      # creer_style_surbrillance) : `fragments` est RÉAFFECTÉ à chaque
      # itération de la boucle `for`. Deux pièges cumulés :
      #  1. une closure anonyme capturée dans l'environnement de la boucle
      #     lirait `fragments` dans son DERNIER état (post-boucle) ;
      #  2. l'IIFE seul ne suffit PAS : R évalue les arguments PARESSEUSE-
      #     MENT — la promesse `frags` n'est forcée qu'à sa PREMIÈRE
      #     lecture dans la closure interne, donc AUSSI après la boucle.
      # `force(frags)` évalue la promesse PENDANT l'itération (valeur
      # courante de `fragments`) et fige le résultat dans l'environnement
      # d'exécution de l'IIFE. Bug constaté sans cela : styles composés
      # vides ou uniformes (surbrillance + gras du Total absents —
      # diagnostic du 26/12/2026).
      (function(frags) {
        force(frags)
        function(value, rowIndex) {
          out <- list()
          for (f in frags)
            out <- c(out, f(value, rowIndex))
          out
        }
      })(fragments)
    }
    # Colonne « tag statut » : renderer de cellule (montant dans un tag au
    # fond de la couleur du statut + info-bulle ; cf. creer_cellule_statut).
    cell_col <- if (!is.null(tags_statut) &&
                    identical(col, tags_statut$colonne))
      creer_cellule_statut(tags_statut)
    else if (!is.null(renderers) && col %in% names(renderers))
      renderers[[col]]
    colonnes[[col]] <- colDef(
      format = if (col %in% colonnes_euro) {
        colFormat(digits = 2, separators = TRUE, suffix = " €",
                  locales = "fr")
      },
      cell = cell_col,
      # Colonnes masquées (jamais rendues ; `col %in% NULL` = FALSE → show)
      show = !(col %in% colonnes_cachees),
      style = style_col,
      width = if (!is.null(colonnes_largeur) && col %in% names(colonnes_largeur))
        unname(colonnes_largeur[col])
    )
  }
  reactable(
    data,
    language = lang_fr,
    pagination = pagination,
    defaultPageSize = 25,
    pageSizeOptions = c(10, 25, 50, 100),
    showPageSizeOptions = show_page_size,
    searchable = searchable,
    selection = selection,
    bordered = TRUE,
    striped = TRUE,
    highlight = TRUE,
    columns = colonnes
  )
}

# Boutons d'export standard d'un tableau (CSV / Excel / ODS) plus un
# bouton « Imprimer ». Les boutons CSV/Excel/ODS déclenchent des
# downloadHandler serveur enregistrés par enregistrer_exports_tableau().
# « Imprimer » : si `cible` (sélecteur CSS du conteneur du tableau, ex.
# « #depenses_table ») est fourni, n'imprime QUE le tableau (fonction
# imprimer_tableau, script dans le <head> : nouvelle fenêtre ne contenant
# que la table + les feuilles de style) ; sinon impression navigateur de
# toute la page (repli).
boutons_export_std <- function(id, cible = NULL) {
  onclick_imprimer <- if (is.null(cible)) {
    "window.print()"
  } else {
    # cible = sélecteur CSS maîtrisé (ex. « #depenses_table »). Quotes
    # SIMPLES en JS : évite l'échappement HTML (&quot;) dans l'attribut
    # onclick (shQuote produirait des quotes simples UNIX de toute façon).
    sprintf("imprimer_tableau('%s')", cible)
  }
  tagList(
    tags$span(style = "margin-right: 8px;", strong("Exporter le tableau :")),
    downloadButton(paste0("export_", id, "_csv"), "CSV", class = "btn-default"),
    downloadButton(paste0("export_", id, "_xlsx"), "Excel", class = "btn-default"),
    downloadButton(paste0("export_", id, "_ods"), "ODS", class = "btn-default"),
    tags$button(
      type = "button",
      class = "btn btn-default",
      onclick = onclick_imprimer,
      icon("print"), " Imprimer"
    )
  )
}

# Slug ASCII d'un nom de projet pour les noms de fichiers exportés (porté
# de la v1 B.1 : même logique que les noms de rapport / ventilation).
# ATTENTION : `fixed` est nommé espace (stringr::fixed) — la v2 n'attache
# PAS stringr (contrairement à la v1 via tidyverse) ; un appel nu ne
# fonctionnait que dans la session de test (stringr attaché par les chunks
# v1 du harnais) et cassait les exports dans l'app (erreur 500 « impossible
# de trouver la fonction fixed »).
slug_projet <- function(projet) {
  projet |>
    stringi::stri_trans_general("Latin-ASCII") |>
    make.names() |>
    stringr::str_replace_all(stringr::fixed("."), "_")
}

# Nom de fichier d'export d'un tableau — même convention que les autres
# exports (préfixe tbb_, nom du projet en slug, date). PUR : le nom du
# projet est passé en argument (NULL si absent) — la v1 lisait le
# reactive metas() directement.
nom_export_tableau <- function(prefixe, extension, projet = NULL) {
  if (is.null(projet)) {
    paste0("tbb_", prefixe, "_", lubridate::today(), ".", extension)
  } else {
    paste0(
      "tbb_", prefixe, "_", slug_projet(projet), "_",
      lubridate::today(), ".", extension
    )
  }
}

# Écriture d'un tableau aux formats d'export. CSV au format français
# (write.csv2 : séparateur « ; », décimale « , ») ; Excel via writexl ;
# ODS via readODS (enjeu LibreOffice de l'unité). Les facteurs sont
# exportés en texte (leurs étiquettes) pour les trois formats.
ecrire_export_tableau <- function(tbl, fichier, format) {
  if (is.null(tbl)) tbl <- tibble()
  tbl <- tbl |> mutate(across(where(is.factor), as.character))
  switch(
    format,
    csv = utils::write.csv2(tbl, fichier, row.names = FALSE, na = ""),
    xlsx = writexl::write_xlsx(tbl, path = fichier),
    ods = readODS::write_ods(tbl, path = fichier),
    stop("format d'export inconnu : ", format)
  )
}

# Enregistre les trois downloadHandler d'export (csv/xlsx/ods) pour un
# tableau. `data` est le réactif de la table affichée (mêmes données que
# le reactable) ; `nom_projet` est une fonction renvoyant le nom du
# projet (NULL si absent) — évaluée au clic sur le téléchargement.
# L'enregistrement via output[[nm]] fonctionne dans une fonction helper
# car le setter shinyoutput mutte l'objet output partagé.
enregistrer_exports_tableau <- function(id, data, output, nom_projet) {
  # Un downloadHandler par format. PIÈGE (bug constaté DEUX FOIS — la
  # seconde en prod le 26/12/2026 : les trois boutons produisaient un
  # fichier ODS) : dans une boucle `for`, `fmt` est une variable PARTAGÉE
  # entre les itérations. La première tentative — passer `fmt` en argument
  # de `creer_handler` — ne suffisait PAS : les arguments R sont des
  # PROMESSES évaluées paresseusement, et filename/content ne lisent `fmt`
  # qu'au CLIC (après la boucle) — la promesse se résolvait alors sur la
  # DERNIÈRE valeur (« ods »). Parer avec force(fmt) EN TÊTE de
  # creer_handler : la promesse est évaluée et FIGÉE pendant l'itération
  # (même famille que force(fond) dans creer_style_surbrillance — cf.
  # AGENTS.md « Pièges connus »). Test de régression :
  # « v2 enregistrer_exports_tableau : chaque handler écrit SON format ».
  creer_handler <- function(fmt) {
    force(fmt)
    downloadHandler(
      filename = function() nom_export_tableau(id, fmt, nom_projet()),
      content = function(fichier) ecrire_export_tableau(data(), fichier, fmt)
    )
  }
  for (fmt in c("csv", "xlsx", "ods")) {
    output[[paste0("export_", id, "_", fmt)]] <- creer_handler(fmt)
  }
}

# --- Statut d'une dépense (décision utilisateur du 26/12/2026) -------------
# Statut métier d'une dépense, CALCULÉ APRÈS SIMPLIFICATION : la fonction
# reçoit les quatre composantes TELLES QU'AFFICHÉES (donc déjà simplifiées
# si l'option « simplification_ae » est active) — le statut est toujours
# cohérent avec les montants affichés. Contrairement à la v1 (statut avant
# simplification, jamais recalculé), les statuts « engagé sur un exercice
# précédent » et « remboursement d'un engagement trop élevé » disparaissent :
# ce sont exactement les états que la simplification compense (report de
# l'engagement négatif sur les blocages PUIS sur les paiements — cf.
# simplifier_depenses()).
# Tolérance : un demi-centime (montants en euros, 2 décimales) — évite les
# faux « non payée » sur des résidus de centimes (comparaisons flottantes
# de sommes).
# Ordre des règles = priorité (premier match gagne), dans le prolongement
# de la v1 : bloqué (rouge) > réservé (jaune) > engagé (bleu), « totalement
# payée » (vert) en état terminal. Deux déclinaisons d'« engagée » (même
# couleur bleue) : non payée / partiellement payée — actions de gestion
# distinctes (lancer le paiement vs solder).
# Retour : list(label, couleur) — vecteurs parallèles (fonction vectorisée).
# label "" + couleur NA = pas de statut (défensif : total NA, ou répartition
# atypique type réserve négative). Utilisée par la colonne « Total » du
# détail des dépenses (tags colorés) et la modale de détail (modale_depense).

tolerance_euros <- 0.005  # demi-centime (voir commentaire ci-dessus)

# Vraiment nul à la tolérance près — un NA n'est PAS « nul » (FALSE).
est_virtuellement_nul <- function(x) {
  !is.na(x) & abs(x) < tolerance_euros
}

statut_depense <- function(reserve, engage, paye, bloque) {
  total <- reserve + engage + paye + bloque

  # Index de la règle satisfaite par dépense (0 et 8 = pas de statut).
  regle <- case_when(
    is.na(total)                                           ~ 0L,
    est_virtuellement_nul(total)                           ~ 1L,
    abs(total - paye) < tolerance_euros                    ~ 2L,
    bloque > tolerance_euros                               ~ 3L,
    reserve > tolerance_euros                              ~ 4L,
    engage > tolerance_euros & est_virtuellement_nul(paye) ~ 5L,
    engage > tolerance_euros                               ~ 6L,
    engage < -tolerance_euros                              ~ 7L,
    TRUE                                                   ~ 8L
  )

  libelles <- c(
    `0` = "", `1` = "Dépense nulle", `2` = "Totalement payée",
    `3` = "Fonds bloqués", `4` = "En attente (réservation non soldée)",
    `5` = "Engagée, non payée", `6` = "Engagée, partiellement payée",
    `7` = "Solde négatif", `8` = ""
  )
  couleurs <- c(
    `0` = NA_character_, `1` = couleurs_depenses$inconnu,
    `2` = couleurs_depenses$paye, `3` = couleurs_depenses$bloque,
    `4` = couleurs_depenses$reserve, `5` = couleurs_depenses$engage,
    `6` = couleurs_depenses$engage, `7` = couleurs_depenses$inconnu,
    `8` = NA_character_
  )

  list(
    label   = unname(libelles[as.character(regle)]),
    couleur = unname(couleurs[as.character(regle)])
  )
}

# Renderer de cellule « tag statut » pour reactable_std (colDef(cell=),
# évalué côté serveur cellule par cellule à la construction — reactable
# 0.4.5 ; callFunc tronque les arguments en trop : (valeur, index)).
# Le montant reste affiché dans un tag au fond de la couleur du statut
# (texte lisible : fg_lisible) ; le libellé du statut est exposé en
# info-bulle native (attribut title). Sans statut (label vide/NA) :
# valeur brute, pas de tag. `valeur` est NUMÉRIQUE (la table reste
# numérique — tri) : il est formaté en label_euro (« 1 234,56 € »), car
# colFormat est court-circuité par le renderer `cell`. Une chaîne déjà
# formatée (rétrocompatibilité) est reprise telle quelle. `statuts` est
# capturé en ARGUMENT (capture fixe — piège de closure déjà rencontré :
# cf. creer_handler / force()).
creer_cellule_statut <- function(statuts) {
  force(statuts)
  function(valeur, index) {
    lbl <- statuts$label[index]
    txt <- if (is.character(valeur)) valeur else label_euro(valeur)
    if (is.na(lbl) || !nzchar(lbl))
      return(txt)
    tags$span(
      class = "badge-statut",
      title = lbl,
      style = sprintf("background-color: %s; color: %s;",
                      statuts$couleur[index],
                      fg_lisible(statuts$couleur[index])),
      txt
    )
  }
}

# Statuts pour la colonne « Total » du détail des dépenses : calcule le
# statut de chaque ligne à partir des composantes TELLES QU'AFFICHÉES dans
# tbl (colonnes françaises de tbl_depenses — donc après simplification).
# Retourne la liste attendue par reactable_std (paramètre `tags_statut`).
statuts_colonne_total <- function(tbl) {
  st <- statut_depense(tbl$`Réservé`, tbl$`Engagé (non payé)`,
                       tbl$`Payé`, tbl$`Bloqué`)
  list(colonne = "Total", label = st$label, couleur = st$couleur)
}

# Renderer de cellule « lien » pour la colonne Description du détail des
# dépenses (décision utilisateur du 26/12/2026 — REMPLACE l'info-bulle au
# survol) : le descriptif devient un LIEN CLIQUABLE qui ouvre la modale de
# détail de la dépense (modale_depense). Le clic envoie l'IDENTIFIANT de la
# dépense (Shiny.setInputValue, priorité « event » — chaque clic déclenche
# l'observateur serveur, même pour la même dépense). L'identifiant est
# embarqué dans le onclick via jsonlite::toJSON (échappement JS sûr) :
# stable face à la pagination, le tri et la recherche CLIENT de reactable
# (l'index de ligne ne l'est pas). PAS de `href` : reactable passe par
# reactR, qui sérialise le onclick en onClick React — où `return false`
# N'ANNULE PAS la navigation par défaut (contrairement à jQuery) ; un <a>
# sans href n'a AUCUNE action par défaut (pas de saut « # », pas de
# remontée en haut de page) — le curseur « pointeur » vient du CSS
# (.description-lien). Description NA → « — » (lien conservé si l'id
# existe) ; Identifiant absent/NA → valeur brute (pas de lien). `tbl` est
# capturé en ARGUMENT (capture fixe — piège de closure : cf.
# creer_cellule_statut).
creer_cellule_lien_description <- function(tbl) {
  force(tbl)
  function(valeur, index) {
    texte <- if (is.na(valeur)) "—" else as.character(valeur)
    if (!("Identifiant" %in% names(tbl)))
      return(texte)
    id <- tbl$Identifiant[index]
    if (is.na(id))
      return(texte)
    onclick <- paste0(
      "Shiny.setInputValue('depense_clic', ",
      jsonlite::toJSON(as.character(id), auto_unbox = TRUE),
      ", {priority: 'event'})"
    )
    tags$a(class = "description-lien", onclick = onclick, texte)
  }
}

# Renderers de cellules « ÉDITABLES EN PLACE » pour la table
# d'affectation (décision utilisateur du 26/12/2026 — remplacent la
# modale individuelle « Affecter » et la sélection par lot) : la
# cellule affiche la valeur courante (« — » si vide pour la note) et,
# au clic, le script délégué du <head> ouvre un contrôle ancré sur la
# cellule (select des rubriques : coin haut gauche ; textarea de note :
# sous la cellule) ;
# le contrôle envoie la valeur à Shiny (Shiny.setInputValue,
# priorité « event ») avec l'IDENTIFIANT de la dépense (l'état des
# affectations est clé par id_depense).
# LE CLIC EST GÉRÉ PAR DÉLÉGATION (listener document sur
# .cellule-edition dans le <head>) — PAS d'onclick inline : reactR
# sérialise onclick en onClick React (piège reactR documenté plus
# haut) et la délégation est plus robuste (aucune dépendance à la
# sémantique de `this` dans le handler). La cellule ne porte que des
# attributs data-* (id + valeur courante) ; les choix du select
# (rubriques) voyagent par message personnalisé « vent_rubriques_choix »
# (cf. choix_rubriques_vent + serveur) — toujours synchronisés avec la
# configuration (l'état ne devient non vide qu'APRÈS un import, client
# déjà connecté). `tbl` capturé en ARGUMENT (capture fixe — piège de
# closure) ; `colonne_id` / `colonne_note` : noms des colonnes dans
# `tbl` (« Identifiant » / « Notes » sur la table d'affichage renommée,
# « id_depense » / « notes » sur la table brute).
creer_cellule_edition_affectation <- function(tbl,
                                              colonne_id = "id_depense") {
  force(tbl)
  function(valeur, index) {
    id <- tbl[[colonne_id]][index]
    if (is.na(id))
      return(as.character(valeur %||% ""))
    iv <- tbl$id_ventilation[index]
    iv <- if (is.na(iv)) "" else as.character(iv)
    tags$span(class = "cellule-edition cellule-edition-vent",
              `data-id` = as.character(id),
              `data-valeur` = iv,
              as.character(valeur %||% ""))
  }
}

creer_cellule_edition_note <- function(tbl,
                                       colonne_id = "id_depense",
                                       colonne_note = "notes") {
  force(tbl)
  function(valeur, index) {
    id <- tbl[[colonne_id]][index]
    note <- tbl[[colonne_note]][index]
    note <- if (is.na(note)) "" else as.character(note)
    # Note vide → tiret cadratin (décision utilisateur du 26/12/2026) ;
    # la cellule reste cliquable (saisie d'une note).
    tags$span(class = "cellule-edition cellule-edition-note",
              `data-id` = as.character(id),
              `data-note` = note,
              if (!nzchar(note)) "—" else note)
  }
}

# Choix du select « Ventilation » de l'édition en place : liste de
# list(v = id, l = libellé « [id] rubrique » — noms_ventilation) pour
# la configuration NORMALISÉE. Sérialisée en JSON par Shiny (message
# personnalisé « vent_rubriques_choix », lu par le script délégué du
# <head>). Fonction PURE (testable).
choix_rubriques_vent <- function(cfg) {
  if (is.null(cfg) || !nrow(cfg))
    return(list())
  lapply(seq_len(nrow(cfg)), function(i)
    list(v = as.character(cfg$id_ventilation[i]),
         l = as.character(noms_ventilation(cfg$id_ventilation[i],
                                           cfg$rubrique[i]))))
}

# Renderer de cellule « actions » pour la colonne Action de la table des
# RUBRIQUES (configuration — décision utilisateur du 26/12/2026 : la
# sélection de lignes par cases est REMPLACÉE par des boutons PAR LIGNE).
# Deux boutons compacts — « Modifier » (crayon) et « Supprimer »
# (corbeille) — même mécanisme que les liens ci-dessus :
# Shiny.setInputValue priorité « event » (chaque clic déclenche
# l'observateur serveur, même pour la même ligne), PAS de href (piège
# reactR/React documenté plus haut). L'indice de ligne (1-based, dans la
# table ENVOYÉE) est la clé : fiable même pour les lignes importées SANS
# identifiant ; la table des rubriques est sans tri/recherche/pagination,
# l'indice correspond donc à la ligne de l'état brut `rv_vent$config`.
# `tbl` capturé en ARGUMENT (capture fixe — piège de closure).
creer_cellule_actions_config <- function(tbl) {
  force(tbl)
  function(valeur, index) {
    onclick_modifier <- paste0(
      "Shiny.setInputValue('vent_cfg_modifier_ligne', ",
      as.integer(index), ", {priority: 'event'})")
    onclick_supprimer <- paste0(
      "Shiny.setInputValue('vent_cfg_supprimer_ligne', ",
      as.integer(index), ", {priority: 'event'})")
    tags$span(
      class = "actions-ligne",
      tags$button(
        type = "button",
        class = "btn btn-sm btn-outline-secondary action-ligne-btn",
        title = "Modifier cette rubrique",
        onclick = onclick_modifier,
        icon("pen")
      ),
      tags$button(
        type = "button",
        class = "btn btn-sm btn-outline-danger action-ligne-btn",
        title = "Supprimer cette rubrique",
        onclick = onclick_supprimer,
        icon("trash")
      )
    )
  }
}

# --- Modale de détail d'une dépense (décision utilisateur du 26/12/2026) --
# Remplace les pages placeholders « Détails MAP » (E2) et « Détails SIFAC »
# (E3) — ANNULÉES, absorbées par cette modale (PLAN.md S10) : au lieu d'un
# onglet par source, le descriptif d'une dépense du tableau « Détail des
# dépenses » est cliquable et ouvre une modale détaillée (toutes sources).
# Contenu COMPLET (décision du 26/12/2026) : infos générales, montants
# (Total en tag de statut), auxiliaires MAP bruts (ae/cp/bf/sr — leur
# première exposition UI), répartition par compte (avant simplification) et
# lignes brutes de la source.

# Rubrique de ventilation d'une dépense — jointure id_depense ->
# id_ventilation -> rubrique (même contrat que tbl_depenses). NULL si pas
# de fichier de ventilation, dépense non ventillée ou rubrique vide.
rubrique_depense <- function(id, vent, config) {
  if (is.null(vent) || is.null(config))
    return(NULL)
  r <- vent |>
    dplyr::filter(id_depense == id) |>
    dplyr::left_join(config, by = "id_ventilation") |>
    dplyr::pull(rubrique)
  r <- r[!is.na(r) & nzchar(trimws(as.character(r)))]
  if (!length(r))
    return(NULL)
  trimws(as.character(r[1]))
}

# Note de ventilation d'une dépense — colonne « notes » de la feuille
# « ventilation » (affectation id_depense), même contrat que
# tbl_depenses (notes_ventilation). NULL si pas de fichier de ventilation,
# dépense non affectée ou note vide. Affichée en ITALIQUE dans la modale
# (décision utilisateur du 26/12/2026).
note_ventilation <- function(id, vent) {
  if (is.null(vent))
    return(NULL)
  r <- vent |>
    dplyr::filter(id_depense == id) |>
    dplyr::pull(notes)
  r <- r[!is.na(r) & nzchar(trimws(as.character(r)))]
  if (!length(r))
    return(NULL)
  trimws(as.character(r[1]))
}

# Titre de sous-section de la MODALE : MÊME style que les intertitres de
# la sidebar (.sidebar-section-titre — capitales, graisse, lettrage ;
# décision utilisateur du 26/12/2026) mais en pétrole (#003d4c) pour
# rester lisible sur fond clair (cf. CSS .modale-titre-section).
titre_section_modale <- function(icone, label) {
  tags$p(
    class = "modale-titre-section",
    icon(icone),
    tags$span(" ", label)
  )
}

# Tableau HTML simple pour la modale — PAS de reactable : la modale est une
# vue STATIQUE (ni tri, ni pagination, ni recherche utiles) et un widget
# reactable injecté dans un contenu généré côté serveur (showModal) n'est
# pas garanti initialisé côté client. `df` : data.frame ; `euros` : colonnes
# formatées en label_euro (NA → « — ») ; `rouge` : colonnes numériques dont
# les négatifs (au-delà de tolerance_euros) passent en rouge.
# Mises en forme « comme ailleurs » (décision utilisateur du 26/12/2026,
# tuile « Répartition par compte ») : `colonne_tag` + `statuts_tag` rendent
# la colonne (ex. « Total ») en tag de statut (badge-statut — même rendu
# que la colonne « Total » du détail des dépenses) ; `surbrillance` (liste
# nommée colonne -> couleur de composante) met en évidence les valeurs NON
# nulles avec le fond CLAIR de la couleur (teinte_cellule) + gras.
# Le tableau est enveloppé dans un conteneur DÉFILANT (.modale-defile) :
# les tables larges (nombreuses colonnes — lignes brutes MAP/SIFAC)
# défilent horizontalement au lieu de déborder de la modale (constat
# utilisateur du 26/12/2026). `classe` : classe additionnelle (ex.
# « modale-brutes » — style compact des lignes brutes).
table_modale <- function(df, euros = character(0), rouge = character(0),
                         colonne_tag = NULL, statuts_tag = NULL,
                         surbrillance = NULL, classe = NULL) {
  if (is.null(df) || !nrow(df))
    return(NULL)
  # Colonnes riches en texte ÉLARGIES (décision utilisateur du
  # 26/12/2026) : une colonne dont le contenu le plus long dépasse un
  # seuil reçoit une largeur MINIMUM proportionnelle à son contenu
  # (plafonnée) — sinon les cellules à texte long s'effilochent et les
  # lignes deviennent trop hautes (retours à la ligne dans les cellules
  # concernées). La table déborde alors horizontalement dans
  # .modale-defile (défilement existant). Les colonnes en euros sont
  # exclues (affichages courts et uniformes).
  lmax <- vapply(names(df), function(nm) {
    if (nm %in% euros)
      return(-1)
    v <- df[[nm]]
    if (is.logical(v))
      v <- as.numeric(v)
    r <- tryCatch(as.character(v), error = function(e) NULL)
    if (is.null(r))
      return(-1)
    r[is.na(r)] <- "—"
    max(nchar(r), 0)
  }, numeric(1))
  seuil <- 16    # en deçà : colonne courte, largeur naturelle
  plafond <- 34  # au-delà : une seule colonne ne domine pas la table
  larg <- lapply(lmax, function(m)
    if (m >= seuil) sprintf("min-width: %ich;", as.integer(pmin(m, plafond)))
    else NULL)
  entetes <- tags$tr(lapply(seq_along(df), function(j)
    tags$th(style = larg[[j]], names(df)[j])))
  corps <- lapply(seq_len(nrow(df)), function(i) {
    tags$tr(lapply(names(df), function(nm) {
      v <- df[[nm]][i]
      # Colonnes vides en Excel lues comme LOGIQUES (NA) : coercion en
      # numérique — sinon label_euro échoue (round_any sur logical ; bug
      # latent des métadonnées, corrigé aussi à la source dans
      # tableau_intermediaire). as.numeric(NA) -> NA_real_ (→ « — »).
      if (is.logical(v))
        v <- as.numeric(v)
      # Colonne « tag » (Total) : tag de statut au fond de la couleur du
      # statut de la LIGNE (libellé en info-bulle native) — sans statut :
      # valeur brute formatée (comme la colonne « Total » du tableau).
      if (!is.null(colonne_tag) && nm == colonne_tag &&
          !is.null(statuts_tag)) {
        txt <- if (is.character(v)) v else label_euro(v)
        lbl <- statuts_tag$label[i]
        if (!is.na(lbl) && nzchar(lbl))
          return(tags$td(tags$span(
            class = "badge-statut",
            title = lbl,
            style = sprintf("background-color: %s; color: %s;",
                            statuts_tag$couleur[i],
                            fg_lisible(statuts_tag$couleur[i])),
            txt
          )))
        return(tags$td(txt))
      }
      txt <- if (nm %in% euros) {
        label_euro(v)
      } else if (is.na(v)) {
        "—"
      } else {
        as.character(v)
      }
      cls <- if (nm %in% rouge && is.numeric(v) && !is.na(v) &&
                 v < -tolerance_euros) "modale-rouge" else NULL
      # Surbrillance des composantes NON nulles : fond clair de la couleur
      # de la composante (teinte_cellule) + gras (même convention que
      # reactable_std — surbrillance_non_nul du détail des dépenses).
      style <- NULL
      if (!is.null(surbrillance) && nm %in% names(surbrillance) &&
          is.numeric(v) && !is.na(v) && abs(v) > tolerance_euros)
        style <- sprintf("background-color: %s; font-weight: bold;",
                         teinte_cellule(unname(surbrillance[[nm]])))
      tags$td(class = cls, style = style, txt)
    }))
  })
  cls <- if (is.null(classe)) "modale-defile"
         else paste("modale-defile", classe)
  tags$div(class = cls,
           tags$table(class = "modale-table",
                      tags$thead(entetes),
                      tags$tbody(corps)))
}

# Contenu de la modale de détail d'une dépense (fonction PURE — testable).
# `dep` : tableau des dépenses (depenses()) ; `id` : identifiant cliqué ;
# `inter` : tableau intermédiaire (tbl_inter()) ; `map_brut` / `pers` / `ad`
# / `sifac_brut` : lignes brutes des sources ; `vent` / `config` : feuilles
# du fichier de ventilation (rubrique + note de ventilation). Retourne NULL
# si l'id est introuvable (défensif).
# Disposition COMPACTE (décision utilisateur du 26/12/2026) : en-tête
# (description + badge source + identifiant en note explicative) ;
# PREMIÈRE LIGNE de synthèse (Total en tag de statut + libellé du statut
# en clair + nature + année + ventilation) ; notes de la dépense puis
# note de ventilation JUSTE APRÈS (même style que le champ Note) ;
# composantes en MINI-TUILES (deux lignes — sans / avec
# simplification — si la simplification a corrigé des valeurs négatives) ;
# auxiliaires AE/CP sur une seule ligne ; répartition par compte stylée
# (tag Total + fonds colorés des composantes, AE/CP pour MAP/SIFAC) ;
# lignes brutes en style compact avec les colonnes clés en premier,
# colonnes riches en texte élargies (min-width proportionnelle au
# contenu — évite des lignes trop hautes).
modale_depense <- function(dep, id, inter = NULL, map_brut = NULL,
                           pers = NULL, ad = NULL, sifac_brut = NULL,
                           vent = NULL, config = NULL) {
  if (is.null(dep) || !(id %in% dep$id))
    return(NULL)
  d <- dep[dep$id == id, , drop = FALSE]

  # Source déduite du préfixe de l'identifiant (tableau_intermediaire).
  source <- if (startsWith(id, "map_")) "MAP"
            else if (startsWith(id, "rh_")) "Métadonnées · Personnel"
            else if (startsWith(id, "dep_")) "Métadonnées · Autres dépenses"
            else if (startsWith(id, "sifac_")) "SIFAC"
            else "—"

  sections <- list()

  # 0. Croix de fermeture — coin HAUT DROIT (helper partagé — décision du
  #    26/12/2026 ; shiny::modalDialog ne rend pas de bouton de fermeture
  #    par défaut, celle-ci est la seule).
  fermer_haut <- croix_fermer_modale()

  # 1. En-tête : description + badge source + identifiant (style des
  #    notes explicatives des tuiles — .note-explicative).
  sections[[length(sections) + 1]] <- tags$div(
    class = "modale-entete",
    fermer_haut,
    tags$h5(if (is.na(d$description[1])) "—" else d$description[1]),
    tags$span(class = "modale-badge", source),
    tags$p(class = "note-explicative", paste0("Identifiant : ", id))
  )

  # 2. Première LIGNE de synthèse : Total (tag de statut), libellé du
  #    statut en clair, nature, année, ventilation (présentation compacte
  #    des premières informations — décision du 26/12/2026).
  st <- statut_depense(d$reserve[1], d$engage[1], d$paye[1], d$bloque[1])
  badge_total <- creer_cellule_statut(
    list(label = st$label, couleur = st$couleur))(d$montant[1], 1)
  rubrique <- rubrique_depense(id, vent, config)
  champ <- function(libelle, valeur) {
    # NULL (rubrique absente) ou NA/vide -> champ omis de la ligne.
    if (length(valeur) == 0 || is.na(valeur) ||
        !nzchar(trimws(as.character(valeur))))
      return(NULL)
    tags$span(
      tags$span(class = "modale-champ-libelle", paste0(libelle, " : ")),
      as.character(valeur)
    )
  }
  resume <- Filter(Negate(is.null), list(
    badge_total,
    if (!is.na(st$label) && nzchar(st$label))
      tags$span(class = "modale-statut", st$label),
    champ("Nature", d$nature[1]),
    champ("Année", if (is.na(d$annee[1])) NA_character_
                   else as.character(d$annee[1])),
    champ("Ventilation", rubrique)
  ))
  sections[[length(sections) + 1]] <-
    tags$div(class = "modale-resume", resume)

  # 3. Notes — note de la dépense puis, JUSTE APRÈS, la note de
  #    ventilation (feuille « ventilation », affectation de la dépense —
  #    `note_ventilation()`), au MÊME style que le champ Note
  #    (.note-explicative — décision utilisateur du 26/12/2026).
  if (!is.na(d$notes[1]) && nzchar(trimws(as.character(d$notes[1]))))
    sections[[length(sections) + 1]] <- tags$p(
      class = "note-explicative",
      icon("note-sticky"),
      paste0(" ", d$notes[1])
    )
  note_v <- note_ventilation(id, vent)
  if (!is.null(note_v))
    sections[[length(sections) + 1]] <- tags$p(
      class = "note-explicative",
      icon("note-sticky"),
      paste0(" Note de ventilation : ", note_v)
    )

  # 5. Composantes de la dépense — MINI-TUILES (rappel des tuiles de la
  #    page Synthèse « Composantes de la dépense » — décision utilisateur
  #    du 26/12/2026) : UNE ligne (valeurs affichées, APRÈS simplification) ;
  #    DEUX lignes (sans / avec simplification) si la simplification a
  #    corrigé des valeurs négatives (reports d'engagement) — comparaison
  #    avec les sommes AVANT simplification des lignes intermédiaires.
  tuile <- function(titre, valeur, couleur) {
    tags$div(
      class = "modale-tuile",
      style = sprintf("background-color: %s; color: %s;",
                      couleur, fg_lisible(couleur)),
      tags$div(class = "modale-tuile-titre", titre),
      tags$div(class = "modale-tuile-valeur", label_euro(valeur))
    )
  }
  lig_composantes <- function(reserve, engage, paye, bloque) {
    tags$div(
      class = "modale-composantes",
      tuile("Réservé", reserve, couleurs_depenses$reserve),
      tuile("Engagé (non payé)", engage, couleurs_depenses$engage),
      tuile("Payé", paye, couleurs_depenses$paye),
      tuile("Bloqué", bloque, couleurs_depenses$bloque)
    )
  }
  # Composantes AVANT simplification (sommes des lignes intermédiaires).
  avant <- NULL
  if (!is.null(inter) && nrow(inter)) {
    lg <- inter[inter$id == id, , drop = FALSE]
    if (nrow(lg))
      avant <- list(
        reserve = sum(lg$reserve, na.rm = TRUE),
        engage = sum(lg$engage, na.rm = TRUE),
        paye = sum(lg$paye, na.rm = TRUE),
        bloque = sum(lg$bloque, na.rm = TRUE)
      )
  }
  modifiee <- !is.null(avant) && (
    abs(avant$reserve - d$reserve[1]) > tolerance_euros ||
    abs(avant$engage - d$engage[1]) > tolerance_euros ||
    abs(avant$paye - d$paye[1]) > tolerance_euros ||
    abs(avant$bloque - d$bloque[1]) > tolerance_euros
  )
  sections[[length(sections) + 1]] <- tags$div(
    titre_section_modale("euro-sign", "Composantes de la dépense"),
    if (modifiee) {
      tagList(
        tags$div(class = "modale-tuile-legende", "Sans simplification"),
        lig_composantes(avant$reserve, avant$engage, avant$paye,
                        avant$bloque),
        tags$div(class = "modale-tuile-legende", "Avec simplification"),
        lig_composantes(d$reserve[1], d$engage[1], d$paye[1],
                        d$bloque[1])
      )
    } else {
      lig_composantes(d$reserve[1], d$engage[1], d$paye[1], d$bloque[1])
    }
  )

  # 6. Auxiliaires (valeurs brutes) — UNE LIGNE compacte (décision
  #    utilisateur du 26/12/2026) : AE consommés + CP consommés pour les
  #    dépenses MAP / SIFAC ; les MAP ajoutent blocage de fond et solde
  #    réservations (S1 : leur seule exposition UI hors exports fichiers).
  if (source %in% c("MAP", "SIFAC") && all(c("ae", "cp") %in% names(d))) {
    aux <- list(
      tags$span(tags$strong("AE consommés : "), label_euro(d$ae[1])),
      tags$span(tags$strong("CP consommés : "), label_euro(d$cp[1]))
    )
    if (source == "MAP")
      aux <- c(aux, list(
        tags$span(tags$strong("Blocage de fond : "), label_euro(d$bf[1])),
        tags$span(tags$strong("Solde réservations : "), label_euro(d$sr[1]))
      ))
    sections[[length(sections) + 1]] <- tags$div(
      titre_section_modale("circle-info", "Auxiliaires (valeurs brutes)"),
      tags$div(class = "modale-aux", aux)
    )
  }

  # 7. Répartition par compte (lignes intermédiaires de la dépense, AVANT
  #    simplification — les reports d'engagement négatifs restent visibles).
  #    Mises en forme « comme ailleurs » (décision du 26/12/2026) : Total
  #    en tag de statut (couleur du statut de la ligne), composantes en
  #    fond clair de leur couleur + gras si non nulles ; colonnes AE / CP
  #    consommés ajoutées pour MAP / SIFAC.
  if (!is.null(inter) && nrow(inter)) {
    lignes <- inter[inter$id == id, , drop = FALSE]
    if (nrow(lignes)) {
      euros_rep <- c("Total", "Réservé", "Engagé (non payé)", "Payé",
                     "Bloqué", "AE consommés", "CP consommés")
      rep_df <- tibble::tibble(
        Année = lignes$annee,
        `Nature de la dépense` = lignes$nature,
        CFI = lignes$cfi,
        eOTP = lignes$eotp,
        Total = lignes$reserve + lignes$engage + lignes$paye + lignes$bloque,
        `Réservé` = lignes$reserve,
        `Engagé (non payé)` = lignes$engage,
        `Payé` = lignes$paye,
        `Bloqué` = lignes$bloque
      )
      if (source %in% c("MAP", "SIFAC")) {
        rep_df$`AE consommés` <- lignes$ae
        rep_df$`CP consommés` <- lignes$cp
      }
      st_rep <- statut_depense(lignes$reserve, lignes$engage,
                               lignes$paye, lignes$bloque)
      sections[[length(sections) + 1]] <- tags$div(
        titre_section_modale(
          "layer-group",
          "Répartition par compte (avant simplification)"),
        table_modale(
          rep_df, euros = euros_rep, rouge = euros_rep,
          colonne_tag = "Total", statuts_tag = st_rep,
          surbrillance = list(
            `Réservé` = couleurs_depenses$reserve,
            `Engagé (non payé)` = couleurs_depenses$engage,
            `Payé` = couleurs_depenses$paye,
            `Bloqué` = couleurs_depenses$bloque
          )
        )
      )
    }
  }

  # 8. Lignes BRUTES de la source (équivalent du « Détails MAP » v1 /
  #    feuilles métadonnées, pour cette dépense seule) — style COMPACT
  #    (.modale-brutes) et colonnes CLÉS en premier (décision utilisateur
  #    du 26/12/2026).
  brut <- NULL
  if (source == "MAP" && !is.null(map_brut) && nrow(map_brut)) {
    b <- map_brut[map_brut$id == sub("^map_", "", id), , drop = FALSE]
    # TOUTES les colonnes du fichier importé (requises + optionnelles),
    # hors colonnes INTERNES ajoutées par nettoyer_map (clés et champs
    # extraits — décision du 26/12/2026) ; les colonnes clés EN PREMIER
    # (décision utilisateur du 26/12/2026) : exercice, CFI (CF - Code),
    # eOTP (eOTP : Code), puis les composantes brutes.
    cols <- setdiff(names(b), cols_map_internes)
    cles <- intersect(c("Exercice", "CF - Code", "eOTP : Code",
                        "AE consommés", "CP consommés",
                        "Solde réservations", "Blocage de fond"), cols)
    cols <- c(cles, setdiff(cols, cles))
    if (nrow(b) && length(cols))
      brut <- list(
        titre = "Lignes brutes MAP",
        icone = "table",
        df = b[, cols, drop = FALSE],
        euros = intersect(c("AE consommés", "CP consommés",
                            "Solde réservations", "Blocage de fond"), cols),
        rouge = intersect(c("AE consommés", "CP consommés",
                            "Solde réservations", "Blocage de fond"), cols)
      )
  } else if (source == "Métadonnées · Personnel" &&
             !is.null(pers) && nrow(pers)) {
    b <- pers[pers$id == sub("^rh_", "", id), , drop = FALSE]
    if (nrow(b))
      brut <- list(
        titre = "Lignes brutes — personnel",
        icone = "table",
        df = tibble::tibble(Identifiant = b$id, Année = b$annee,
                            Description = b$description,
                            Réservé = b$reserve, Payé = b$paye,
                            Notes = b$notes),
        euros = c("Réservé", "Payé"),
        rouge = c("Réservé", "Payé")
      )
  } else if (source == "Métadonnées · Autres dépenses" &&
             !is.null(ad) && nrow(ad)) {
    b <- ad[ad$id == sub("^dep_", "", id), , drop = FALSE]
    if (nrow(b))
      brut <- list(
        titre = "Lignes brutes — autres dépenses",
        icone = "table",
        df = tibble::tibble(Identifiant = b$id, Nature = b$nature,
                            Année = b$annee, Description = b$description,
                            Réservé = b$reserve, Engagé = b$engage,
                            Payé = b$paye, Bloqué = b$bloque,
                            Notes = b$notes),
        euros = c("Réservé", "Engagé", "Payé", "Bloqué"),
        rouge = c("Réservé", "Engagé", "Payé", "Bloqué")
      )
  } else if (source == "SIFAC" && !is.null(sifac_brut) && nrow(sifac_brut)) {
    # Lignes brutes du FLUX (toutes les colonnes du fichier importé —
    # pipeline SIFAC branché, S2–S7) ; les colonnes clés EN PREMIER
    # (décision utilisateur du 26/12/2026) : date initiale de
    # l'engagement, centre fin., élément d'OTP, puis les deux montants du
    # pipeline. Les montants sont formatés en euros ; les autres colonnes
    # sont présentées en brut.
    b <- sifac_brut[sifac_brut[["Numéro de flux"]] == sub("^sifac_", "", id),
                    , drop = FALSE]
    if (nrow(b)) {
      cles <- intersect(c("Date initiale de l'engagement", "Centre fin.",
                          "Elément d'OTP",
                          "Montant engagé HTR", "Montant payé HTR"),
                        names(b))
      b <- b[, c(cles, setdiff(names(b), cles)), drop = FALSE]
      brut <- list(
        titre = "Lignes brutes SIFAC",
        icone = "table",
        df = b,
        euros = intersect(c("Montant engagé HTR", "Montant payé HTR"),
                          names(b)),
        rouge = intersect(c("Montant engagé HTR", "Montant payé HTR"),
                          names(b))
      )
    }
  }
  if (!is.null(brut))
    sections[[length(sections) + 1]] <- tags$div(
      titre_section_modale(brut$icone, brut$titre),
      table_modale(brut$df, euros = brut$euros, rouge = brut$rouge,
                   classe = "modale-brutes")
    )

  do.call(tags$div, c(list(class = "modale-contenu"), sections))
}

# Renderer de cellule « info-bulle » pour la colonne « Engagé (non payé) »
# de la tuile « Consommation par exercice, CFI et eOTP » (décision
# utilisateur du 26/12/2026) : les valeurs brutes AE/CP (colonnes masquées
# du tableau — S1) sont exposées en info-bulle native (title), SUR UNE
# SEULE LIGNE, avec le signe moins entre AE et CP (lecture « AE moins
# CP ») : « AE consommés : X € - CP consommés : Y € » (label_euro —
# format français, « — » pour NA). Lignes où les DEUX valeurs sont NA
# (sources non-MAP) : pas d'info-bulle. `valeur` est NUMÉRIQUE (la table
# reste numérique — tri) : elle est formatée en label_euro DANS le tag
# (colFormat étant court-circuité par le renderer `cell`). `tbl` est
# capturé en ARGUMENT (capture fixe — piège de closure : cf.
# creer_cellule_statut).
creer_cellule_survol_ae_cp <- function(tbl) {
  force(tbl)
  function(valeur, index) {
    if (!("AE consommés" %in% names(tbl)))
      return(label_euro(valeur))
    ae <- tbl[["AE consommés"]][index]
    cp <- tbl[["CP consommés"]][index]
    if (is.na(ae) && is.na(cp))
      return(label_euro(valeur))
    tags$span(
      class = "description-survol",
      title = paste0("AE consommés : ", label_euro(ae),
                     " - CP consommés : ", label_euro(cp)),
      label_euro(valeur)
    )
  }
}

# --- Détail des dépenses : table affichée (E1) --------------------
# Porté de la v1 (reactive tbl_depenses) en fonction PURE prenant
# (dep, vent, config) — ventilation optionnelle : sans fichier valide
# (ou sans fichier), pas de colonnes « Identifiant » / « Ventilation »
# (comportement v1 : vent NULL). Depuis E4, la configuration et
# l'affectation des rubriques sont éditables dans l'app (état en
# mémoire — rv_vent).

# Colonnes de la table de dépenses AFFICHÉE (contrat figé — écran,
# impression, exports CSV/Excel/ODS). Les colonnes de depenses() hors de
# ce contrat — les colonnes auxiliaires ae/cp/bf/sr des dépenses MAP
# (sommes brutes des AE/CP/blocages/réservations, conservées en mémoire
# mais jamais affichées ni exportées ; décision du 26/12/2026) — sont
# écartées par select(any_of(...)) dans tbl_depenses().
cols_tbl_depenses <- c(
  "Année", "Description", "Total", "Réservé", "Engagé (non payé)", "Payé",
  "Bloqué", "Nature de la dépense", "Identifiant", "Notes"
)

tbl_depenses <- function(dep, vent = NULL, config = NULL) {
  if (is.null(dep))
    return(NULL)

  tbl <- dep |>
    rename(
      `Nature de la dépense` = nature,
      `Année` = annee,
      `Description` = description,
      `Total` = montant,
      `Réservé` = reserve,
      `Engagé (non payé)` = engage,
      `Payé` = paye,
      `Bloqué` = bloque,
      `Notes` = notes
    )

  if (is.null(vent)) {
    # select(any_of(cols_tbl_depenses)) : ordre figé + exclusion des
    # colonnes auxiliaires (ae/cp/bf/sr des MAP — cf. cols_tbl_depenses).
    return(tbl |> rename(`Identifiant` = id) |>
             select(any_of(cols_tbl_depenses)))
  }

  tbl |>
    left_join(
      vent |> rename(id = id_depense, notes_ventilation = notes),
      by = "id"
    ) |>
    left_join(
      config |> select(id_ventilation, rubrique, groupe),
      by = "id_ventilation"
    ) |>
    rename(`Identifiant` = id) |>
    mutate(
      # Concaténation de la note de ventilation à la note de la dépense.
      # Deux correctifs latent v1 (notés PLAN.md, hors contrat figé —
      # fonction d'affichage, cf. label_euro « — ») :
      #   - note de la dépense NA → la note de ventilation seule (v1
      #     produisait « NA | note ») ;
      #   - dépense non ventillée (note de ventilation NA après left_join)
      #     → Notes d'origine conservées (v1 les effaçait en NA).
      Notes = if_else(
        !is.na(notes_ventilation) & stringr::str_length(notes_ventilation) > 0,
        if_else(is.na(Notes), notes_ventilation,
                paste(Notes, " | ", notes_ventilation)),
        Notes
      ),
      Ventilation = rubrique
    ) |>
    select(-notes_ventilation, -groupe, -rubrique, -id_ventilation) |>
    # Exclusion des colonnes auxiliaires (ae/cp/bf/sr des MAP) — cf.
    # cols_tbl_depenses ; « Ventilation » en suffixe (ordre actuel).
    select(any_of(c(cols_tbl_depenses, "Ventilation")))
}

# --- Filtres globaux du « Détail des dépenses » (décision du 26/12/2026) --
# Ligne de filtres COMPACTS au-dessus du tableau : exercice, nature, CFI,
# eOTP, statut de la dépense, source (MAP / SIFAC / Métadonnées) et — si un
# fichier de ventilation valide est chargé — rubrique de ventilation.
# SENTINELLES non vides (« __tous__ », « __aucun__ », « __non_ventilees__ »
# — cf. piège selectize / valeur vide, AGENTS.md) ; selectInput natif
# (selectize = FALSE) pour la compacité.

# Source d'une dépense d'après le préfixe de l'identifiant (les deux
# préfixes des métadonnées rh_/dep_ forment « Métadonnées » — le badge de
# la modale, lui, détaille rh_ / dep_).
source_depense <- function(id) {
  if (startsWith(id, "map_")) "MAP"
  else if (startsWith(id, "sifac_")) "SIFAC"
  else if (startsWith(id, "rh_") || startsWith(id, "dep_")) "Métadonnées"
  else "\u2014"
}

# Identifiants des dépenses ayant au moins un compte (ligne intermédiaire)
# avec le CFI / eOTP donné. SENTINELLE « __tous__ » = pas de restriction ;
# NULL si aucun filtre CFI/eOTP actif (ou pas d'intermédiaire) — la table
# des dépenses n'est alors pas restreinte.
ids_cfi_eotp <- function(inter, cfi = NULL, eotp = NULL) {
  vide <- function(v) is.null(v) || identical(v, "__tous__")
  if (vide(cfi) && vide(eotp))
    return(NULL)
  if (is.null(inter) || !nrow(inter))
    return(NULL)
  keep <- rep(TRUE, nrow(inter))
  if (!vide(cfi)) keep <- keep & inter$cfi == cfi
  if (!vide(eotp)) keep <- keep & inter$eotp == eotp
  unique(inter$id[keep])
}

# Filtrage de la table des dépenses (colonnes françaises de tbl_depenses).
# `filtres` : liste nommée (annee, nature, source, statut, rubrique) —
# valeurs « __tous__ » / NULL = pas de restriction. `ids` : restriction
# optionnelle par identifiant (CFI/eOTP, via ids_cfi_eotp). Le filtre
# « statut » recalcule les statuts sur la table COMPLÈTE (indépendants
# des autres filtres). Les exports fichiers ne passent PAS par ici
# (table complète — décision du 26/12/2026).
filtrer_tbl_depenses <- function(tbl, filtres = list(), ids = NULL) {
  if (is.null(tbl) || !nrow(tbl))
    return(tbl)
  keep <- rep(TRUE, nrow(tbl))
  f <- filtres
  tous <- function(v) is.null(v) || identical(v, "__tous__")
  if (!tous(f$annee) && "Année" %in% names(tbl))
    keep <- keep & as.character(tbl$`Année`) == f$annee
  if (!tous(f$nature) && "Nature de la dépense" %in% names(tbl))
    keep <- keep & tbl$`Nature de la dépense` == f$nature
  if (!tous(f$source) && "Identifiant" %in% names(tbl))
    keep <- keep &
      vapply(tbl$Identifiant, source_depense, character(1)) == f$source
  if (!tous(f$statut)) {
    st <- statut_depense(tbl$`Réservé`, tbl$`Engagé (non payé)`,
                         tbl$`Payé`, tbl$`Bloqué`)
    lbl <- ifelse(is.na(st$label) | !nzchar(st$label), "__aucun__", st$label)
    keep <- keep & lbl == f$statut
  }
  if (!tous(f$rubrique) && "Ventilation" %in% names(tbl)) {
    rv <- tbl$Ventilation
    rv <- ifelse(is.na(rv) | !nzchar(trimws(rv)), "__non_ventilees__", rv)
    keep <- keep & rv == f$rubrique
  }
  if (!is.null(ids))
    keep <- keep & tbl$Identifiant %in% ids
  tbl[keep, , drop = FALSE]
}

# Ligne de filtres (UI) — un select natif COMPACT par critère. Les choix
# sont déduits des DONNÉES affichées (table + intermédiaire) : seuls les
# critères présents dans les données proposent des valeurs. RENDU dans un
# output DÉDIÉ (output$depenses_filtres) : un selectInput rendu dans le
# même output que la table (qui dépend des filtres) serait remonté à
# chaque changement de filtre et verrait sa valeur réinitialisée (piège
# du remontage — AGENTS.md). `inter` : tableau intermédiaire (choix CFI /
# eOTP) ; la rubrique n'est proposée que si la colonne « Ventilation »
# existe (fichier de ventilation valide chargé).
filtres_depenses_ui <- function(tbl, inter = NULL) {
  if (is.null(tbl) || !nrow(tbl))
    return(NULL)

  sel <- function(id, libelle, choix) {
    # Option « Tous » par défaut (absente des choix déduits des données —
    # présente d'office pour statut / rubrique, construits ci-dessous).
    # Tester la VALEUR, pas names() (les LIBELLÉS — « Toutes », « Rub 1 »…) :
    # sinon l'option existante n'est pas détectée et le garde AJOUTE un
    # doublon (bug corrigé le 26/12/2026 — statut / rubrique en étaient
    # touchés ; même garde-fou que filtres_affectation_ui).
    if (!("__tous__" %in% choix))
      choix <- c(setNames("__tous__", "Tous"), choix)
    tags$div(
      class = "filtre-item",
      tags$span(class = "filtre-label", libelle),
      selectInput(id, NULL, choix, selected = "__tous__",
                  selectize = FALSE)
    )
  }
  vals <- function(v) {
    v <- v[!is.na(v) & nzchar(trimws(as.character(v)))]
    setNames(sort(unique(as.character(v))), sort(unique(as.character(v))))
  }

  items <- list()
  if ("Année" %in% names(tbl))
    items[[length(items) + 1]] <-
      sel("filtre_annee", "Exercice", vals(tbl$`Année`))
  if ("Nature de la dépense" %in% names(tbl))
    items[[length(items) + 1]] <-
      sel("filtre_nature", "Nature", vals(tbl$`Nature de la dépense`))
  if (!is.null(inter) && nrow(inter)) {
    items[[length(items) + 1]] <- sel("filtre_cfi", "CFI", vals(inter$cfi))
    items[[length(items) + 1]] <-
      sel("filtre_eotp", "eOTP", vals(inter$eotp))
  }
  # Statut de la dépense (mêmes règles que la colonne « Total » —
  # statuts calculés sur la table COMPLÈTE).
  st <- statut_depense(tbl$`Réservé`, tbl$`Engagé (non payé)`,
                       tbl$`Payé`, tbl$`Bloqué`)
  lbls <- st$label
  statuts <- sort(unique(lbls[!is.na(lbls) & nzchar(lbls)]))
  choix_statut <- c(
    setNames("__tous__", "Tous"),
    setNames(statuts, statuts),
    if (any(is.na(lbls) | !nzchar(lbls)))
      setNames("__aucun__", "(sans statut)")
  )
  items[[length(items) + 1]] <-
    sel("filtre_statut", "Statut", choix_statut)
  if ("Identifiant" %in% names(tbl))
    items[[length(items) + 1]] <- sel(
      "filtre_source", "Source",
      vals(vapply(tbl$Identifiant, source_depense, character(1))))
  # Rubrique de ventilation — uniquement si le fichier est chargé.
  if ("Ventilation" %in% names(tbl)) {
    rv <- tbl$Ventilation
    choix_rub <- c(
      setNames("__tous__", "Toutes"),
      vals(rv),
      if (any(is.na(rv) | !nzchar(trimws(rv))))
        setNames("__non_ventilees__", "(non ventillée)")
    )
    items[[length(items) + 1]] <-
      sel("filtre_rubrique", "Ventilation", choix_rub)
  }

  if (!length(items))
    return(NULL)
  tags$div(class = "filtres-depenses", items)
}

# --- Métadonnées : infos générales + répartition (E1.6b) ---------
# Extraction PURE du panneau « Métadonnées » de l'Accueil v1.

# champ_meta : valeur d'un champ des métadonnées (id de la feuille
# « metadonnees », pivotée en large) — renvoie la valeur EN TIÈRE CHEVAINE
# (trim) si elle est présente et non vide, sinon NULL. Sert à savoir si un
# projet (nom) ou un porteur est renseigné, sans coder en dur.
champ_meta <- function(metas, id) {
  if (is.null(metas) || !(id %in% names(metas)))
    return(NULL)
  v <- metas[[id]]
  if (length(v) == 0 || is.na(v))
    return(NULL)
  v <- trimws(as.character(v))
  if (!nzchar(v))
    return(NULL)
  v
}

# Informations générales : liste de lignes {label, valeur} — valeur déjà
# formatée (dates en français, montants en euros, parts en %). NULL si pas
# de métadonnées. Les colonnes absentes ou NA sont ignorées (plus robuste
# que la v1, qui affichait « NA »). Le « Budget total » (hors FG + frais de
# gestion) et les « Frais de gestion » (avec leurs parts en %) ne sont
# ajoutés que si un budget hors FG est disponible (feuille repartition).
lister_metas <- function(metas, budget_total) {
  if (is.null(metas))
    return(NULL)

  fmt <- function(id, libelle, date = FALSE) {
    if (!(id %in% names(metas)))
      return(NULL)
    v <- metas[[id]]
    if (length(v) == 0 || (length(v) == 1 && is.na(v)))
      return(NULL)
    if (date)
      v <- format_date_fr(v)
    list(label = libelle, valeur = as.character(v))
  }

  lignes <- Filter(Negate(is.null), list(
    fmt("porteur", "Porteur"),
    fmt("charge_projet", "Chargé·e de projet"),
    fmt("bailleur", "Bailleur / Financeur"),
    fmt("gestionnaire", "Organisme gestionnaire"),
    fmt("eotp", "eOTP(s)"),
    fmt("cfi", "Centre financier (CFI)"),
    fmt("contrat", "Numéro de contrat"),
    fmt("debut", "Début", date = TRUE),
    fmt("fin", "Fin", date = TRUE)
  ))

  # Budget total (frais de gestion inclus) et frais de gestion — A10 :
  # parts en % par division protégée.
  if (!is.null(budget_total)) {
    fg <- metas$frais_gestion %||% 0
    lignes <- c(lignes, list(
      list(label = "Budget total",
           valeur = label_euro(budget_total + fg)),
      list(label = "Frais de gestion",
           valeur = paste0(
             label_euro(fg), " (",
             div_protegee(fg, budget_total) |> label_pourcent(),
             " du total hors FG ; ",
             div_protegee(fg, budget_total + fg) |> label_pourcent(),
             " du total)"
           ))
    ))
  }

  lignes
}

# Tableau « Prévisionnel annuel » (page « Vue annuelle ») — orientation
# NON transposée (décision utilisateur du 26/12/2026) : une ligne par
# nature (feuille `repartition`), UNE COLONNE PAR ANNÉE et une colonne
# « Total » (somme des années — affichée en GRAS par le rendu,
# `colonnes_grasses` de reactable_std). Montants NUMÉRIQUES (décision du
# 26/12/2026 : tri numérique — formatage `colFormat` côté rendu).
# Déplacée de la page Synthèse vers la page « Vue annuelle » (décision
# du 26/12/2026). NULL si pas de répartition.
# (Portage du reactive v1 `tableau_repartition`.)
tableau_repartition <- function(repartition) {
  if (is.null(repartition))
    return(NULL)

  # arrange(type, annee) : lignes alphabétiques par nature ; les colonnes
  # d'années sont réordonnées CROISSANTES après le pivot (noms de colonnes
  # de pivot_wider = chaînes).
  tbl <- repartition |>
    dplyr::group_by(type, annee) |>
    dplyr::summarise(montant = sum(montant, na.rm = TRUE), .groups = "drop") |>
    dplyr::arrange(type, annee) |>
    tidyr::pivot_wider(
      names_from = annee,
      values_from = montant,
      values_fill = 0
    ) |>
    # Total par ligne (somme des années) — rowSums explicite, indépendant
    # de l'état du regroupement (cf. lignes_groupees_ventilation).
    dplyr::mutate(Total = rowSums(across(where(is.numeric))))

  colonnes_annees <- setdiff(names(tbl), c("type", "Total"))
  nums <- suppressWarnings(as.numeric(colonnes_annees))
  if (length(colonnes_annees) && !any(is.na(nums)))
    colonnes_annees <- colonnes_annees[order(nums)]

  tbl[, c("type", colonnes_annees, "Total")] |>
    dplyr::rename(`Nature des dépenses` = type)
}

# --- Dépenses MAP IRD (E2) ------------------------------------
# Portage fidèle de l'import MAP (contrat Excel figé, AGENTS.md) :
# constantes de colonnes, lecture brute (lire_map) séparée du nettoyage
# (nettoyer_map) — chantier C4 de la v1 — et calcul des dépenses (une ligne
# par déplacement / commande / facture / dépense non identifiée).

cols_map_requises <- c(
  "Exercice",
  "Nature de dépenses",
  "AE consommés",
  "CP consommés",
  "Solde réservations",
  "Dépl. : N° déplacement",
  "Cde achat : Num pièce",
  "Résa : Texte",
  "Blocage de fond",
  "Fact : Num pièce FI"
)

cols_map_optionnelles <- c(
  "eOTP : Code",
  "CF - Code",
  "Dépl :  Matricule",
  "Dépl :  Nom",
  "Dépl :  Prénom",
  "Dépl. : Motif",
  "Dépl : Pays",
  "Blocage : Texte",
  "Fournisseur : Nom 1",
  "Cde achat : Texte correspondance",
  "Cde achat : Texte entête",
  "Cde achat : Texte note",
  "Cde achat poste : Texte",
  "Fact : Texte en-tête",
  "Cpte gén : Libellé"
)

cols_map_dates_optionnelles <- c(
  "Dépl. : Date de début",
  "Dépl. : Date de fin",
  "Cde achat : Date création",
  "Fact : Date création"
)

# Colonnes INTERNES ajoutées par nettoyer_map() (clés de regroupement et
# champs extraits de « Résa : Texte ») : elles ne proviennent PAS du
# fichier importé — exclues de la présentation « lignes brutes » de la
# modale de détail (décision du 26/12/2026 : présenter les colonnes du
# FICHIER).
cols_map_internes <- c("id", "type_depense", "dplt", "cmde", "fact",
                       "e_matricule", "e_nom", "e_deplacement")

# Liste complète (optionnelles texte + dates), triée — source de vérité pour
# la page Aide (colonnes MAP attendues).
cols_map_optionnelles_toutes <- c(
  cols_map_optionnelles,
  cols_map_dates_optionnelles
) |> sort()

# Helpers de résolution des numéros de commande (nettoyage MAP, C3 v1 :
# vectorisation — chaque helper n'est appelé qu'une fois par numéro de
# commande distinct à résoudre, puis la correspondance est appliquée
# vectoriellement).
map_trouver_mission_depuis_commande <- function(data, cmde) {
  tmp <- data |>
    dplyr::filter(`Cde achat : Num pièce` == cmde) |>
    arrange(desc(`Dépl. : N° déplacement`))
  if (nrow(tmp) > 0)
    tmp$`Dépl. : N° déplacement`[1]
  else
    "-"
}

map_verif_existance_commande <- function(data, cmde) {
  tmp <- data |>
    dplyr::filter(`Cde achat : Num pièce` == cmde)
  if (nrow(tmp) > 0)
    cmde
  else
    "-"
}

NA_to_tiret <- function(x) {
  if (is.character(x)) x[is.na(x)] <- "-"
  x
}

# C4 : lecture Excel séparée du nettoyage — la lecture brute est partagée
# entre les deux usages (dépenses nettoyées et données brutes pour
# diagnostics de la sidebar) afin de parser chaque fichier une seule fois.
# lecture_map reste le point d'entrée public (signature inchangée).
lire_map <- function(fichier) {
  if (is.null(fichier))
    return(NULL)

  # Lecture protégée — un fichier corrompu ou non Excel renvoie NULL
  # (fichier invalide) au lieu d'une erreur qui fait planter l'application.
  tryCatch(
    readxl::read_excel(fichier),
    error = function(e) NULL
  )
}

nettoyer_map <- function(map) {
  if (is.null(map))
    return(NULL)

  if (!all(cols_map_requises %in% names(map)))
    return(NULL)

  # A8 : les exports MAP contiennent une ligne de totaux juste après
  # l'en-tête (Exercice et Nature de dépenses vides). On la détecte plutôt
  # que de retirer aveuglément la première ligne (slice(-1)), ce qui
  # supprimerait une vraie ligne de données si le format d'export changeait.
  exercice_vide <- is.na(map[["Exercice"]]) |
    trimws(as.character(map[["Exercice"]])) == ""
  n_a_retirer <- 0L
  for (i in seq_len(nrow(map))) {
    if (exercice_vide[i]) {
      n_a_retirer <- n_a_retirer + 1L
    } else {
      break
    }
  }
  if (n_a_retirer > 0)
    map <- map[-seq_len(n_a_retirer), ]

  map <-
    map |>
    mutate(
      # conversion des dates optionnelles
      across(
        any_of(cols_map_dates_optionnelles),
        recoder_dates_excel
      )
    )

  # Traitement des colonnes optionnelles avec peuplement par défaut
  for (col in cols_map_optionnelles) {
    if (!col %in% names(map))
      map[[col]] <- "-"
  }
  for (col in cols_map_dates_optionnelles) {
    if (!col %in% names(map))
      map[[col]] <- lubridate::NA_Date_
  }

  map <- map |>
    # Récupérer les informations missions depuis Résa : Texte
    extract(
      `Résa : Texte`,
      c("e_matricule", "e_nom", "e_deplacement"),
      "^Mat\\.: ([0-9]+) (.*) Dép\\.: ([0-9]+)$",
      remove = FALSE
    ) |>
    tidyr::replace_na(list(
      e_matricule = "-",
      e_nom = "-",
      e_deplacement = "-"
    )) |>
    mutate(
      `Dépl :  Matricule`=
        if_else(`Dépl :  Matricule` == "-", e_matricule, `Dépl :  Matricule`),
      `Dépl :  Nom`=
        if_else(`Dépl :  Nom` == "-", e_nom, `Dépl :  Nom`),
      `Dépl. : N° déplacement`=
        if_else(`Dépl. : N° déplacement` == "-", e_deplacement, `Dépl. : N° déplacement`),
      `AE consommés` = round(`AE consommés`, digits = 2),
      `Solde réservations` = round(`Solde réservations`, digits = 2),
      `CP consommés` = round(`CP consommés`, digits = 2),
      `Blocage de fond` = round(`Blocage de fond`, digits = 2)
    )

  # si blocage de fonds, le numéro de commande peut être récupéré dans
  # Blocage : Texte (C3 : table de correspondance construite une seule
  # fois, puis appliquée vectoriellement — exactitude garantie par
  # construction, mêmes fonctions et mêmes valeurs d'entrée).
  cond_blocage <- map$`Blocage de fond` > 0 & map$`Blocage : Texte` != "-"
  cond_mission <- map$`Dépl. : N° déplacement` == "-" &
    map$`Cde achat : Num pièce` == "-" & cond_blocage
  cond_commande <- map$`Cde achat : Num pièce` == "-" & cond_blocage

  cmdes_a_resoudre <- unique(map$`Blocage : Texte`[cond_mission | cond_commande])
  cmdes_a_resoudre <- cmdes_a_resoudre[!is.na(cmdes_a_resoudre) &
                                         cmdes_a_resoudre != "-"]

  missions_par_cmde <- setNames(
    vapply(cmdes_a_resoudre, map_trouver_mission_depuis_commande,
           character(1), data = map),
    cmdes_a_resoudre
  )
  commandes_existantes <- setNames(
    vapply(cmdes_a_resoudre, map_verif_existance_commande,
           character(1), data = map),
    cmdes_a_resoudre
  )

  map <- map |>
    mutate(
      `Dépl. : N° déplacement` = ifelse(
        cond_mission,
        unname(missions_par_cmde[`Blocage : Texte`]),
        `Dépl. : N° déplacement`
      ),
      `Cde achat : Num pièce` = ifelse(
        cond_commande,
        unname(commandes_existantes[`Blocage : Texte`]),
        `Cde achat : Num pièce`
      )
    ) |>
    mutate(
      dplt = `Dépl. : N° déplacement`,
      cmde = `Cde achat : Num pièce`,
      fact = `Fact : Num pièce FI`,
      type_depense = case_when(
        dplt != "-" ~ "deplacement",
        cmde != "-" ~ "commande",
        fact != "-" ~ "facture",
        TRUE ~ "autre"
      ),
      id = case_when(
        type_depense == "deplacement" ~ paste0("dplt_", dplt),
        type_depense == "commande" ~ paste0("cmde_", cmde),
        type_depense == "facture" ~ paste0("fact_", fact),
        TRUE ~ paste0("autr_", `Nature de dépenses`, "_", Exercice)
      )
    )

  map <-
    map |>
    mutate(across(where(is.character), NA_to_tiret))

  map
}

lecture_map <- function(fichier, nettoyage = TRUE) {
  map <- lire_map(fichier)
  if (is.null(map))
    return(NULL)

  if (!nettoyage) return(map)

  nettoyer_map(map)
}

# --- Descriptions MAP ------------------------------------------
description_dplt <- function(nom, prenom, motif, pays, debut, fin) {
  desc <- c("Mission")
  if (nom != "-" && prenom == "-") desc <- desc %p% " " %p% nom
  if (nom != "-" && prenom != "-") desc <- desc %p% " " %p% nom %p% " " %p% prenom

  date <- NULL
  if (!is.na(debut) && !is.na(fin))
    date <- format_date_fr(debut, abbrevie = TRUE) %p% " à " %p% format_date_fr(fin, abbrevie = TRUE)
  lieu <- NULL
  if (pays != "-") lieu <- "@ " %p% pays
  date_lieu <- paste(date, lieu) |> stringr::str_trim()
  if (length(date_lieu) == 0) date_lieu <- NULL
  desc <- c(desc, date_lieu)

  if (motif != "-") desc <- c(desc, motif)

  paste0(desc, collapse = ", ")
}

description_cmde <- function(date, fournisseur, texte_correspondance, poste, fact_entete, compte_general) {
  if (!is.na(date)) {
    date <- format_date_fr(date, abbrevie = TRUE)
  } else {
    date <- NULL
  }
  if (fournisseur == "-") fournisseur <- NULL
  if (texte_correspondance == "-") texte_correspondance <- NULL
  if (poste == "-") poste <- NULL
  if (fact_entete == "-") fact_entete <- NULL
  if (compte_general == "-") compte_general <- NULL
  paste(
    c(date, fournisseur, texte_correspondance, poste, fact_entete, compte_general),
    collapse = " / "
  )
}

# Valeurs uniques d'un champ, concaténées (« a, b ») — utilisé pour la
# description SIFAC (portage de la v1 : resume_champ).
resume_champ <- function(champ) {
  paste(unique(champ), collapse = ", ")
}

notes_map <- function(cfi, eotp) {
  "CFI : " %p% paste(unique(cfi), collapse = ",") %p% ", eOTP : " %p% paste(unique(eotp), collapse = ",")
}

calcul_depenses_map <- function(map) {
  if (is.null(map))
    return(NULL)

  map <- map |>
    mutate(
      nature = `Nature de dépenses`,
      annee = Exercice,
      reserve = `Solde réservations`,
      ae = `AE consommés`,
      paye = `CP consommés`,
      bloque = `Blocage de fond`
    )

  missions <- map |>
    dplyr::filter(type_depense == "deplacement")

  if (nrow(missions) == 0) {
    missions <- tibble::tibble()
  } else {
    missions <- missions |>
      arrange(dplt, desc(`Dépl. : Motif`)) |>
      group_by(dplt, id) |>
      summarise(
        nature = first(nature),
        annee = min(annee),
        nom = first(`Dépl :  Nom`),
        prenom = first(`Dépl :  Prénom`),
        motif = first(`Dépl. : Motif`),
        pays = first(`Dépl : Pays`),
        debut = first(`Dépl. : Date de début`),
        fin = first(`Dépl. : Date de fin`),
        reserve = sum(reserve),
        ae = sum(ae),
        paye = sum(paye),
        bloque = sum(bloque),
        notes = notes_map(`CF - Code`, `eOTP : Code`)
      ) |>
      rowwise() |>
      mutate(
        description = description_dplt(nom, prenom, motif, pays, debut, fin)
      ) |>
      ungroup()
  }

  commandes <- map |>
    dplyr::filter(type_depense == "commande")

  if (nrow(commandes) == 0) {
    commandes <- tibble::tibble()
  } else {
    commandes <- commandes |>
      arrange(cmde) |>
      group_by(cmde, id) |>
      summarise(
        nature = first(nature),
        annee = min(annee),
        date = first(`Cde achat : Date création`),
        fournisseur = first(`Fournisseur : Nom 1`),
        texte_correspondance = first(`Cde achat : Texte correspondance`),
        poste = paste(unique(`Cde achat poste : Texte`), collapse = ", "),
        fact_entete = first(`Fact : Texte en-tête`),
        compte_general = first(`Cpte gén : Libellé`),
        reserve = sum(reserve),
        ae = sum(ae),
        paye = sum(paye),
        bloque = sum(bloque),
        notes = notes_map(`CF - Code`, `eOTP : Code`)
      ) |>
      rowwise() |>
      mutate(
        description = description_cmde(date, fournisseur, texte_correspondance, poste, fact_entete, compte_general)
      ) |>
      ungroup()
  }

  factures <- map |>
    dplyr::filter(type_depense == "facture")

  if (nrow(factures) == 0) {
    factures <- tibble::tibble()
  } else {
    factures <- factures |>
      arrange(fact) |>
      group_by(fact, id) |>
      summarise(
        nature = first(nature),
        annee = min(annee),
        date = first(`Fact : Date création`),
        fournisseur = first(`Fournisseur : Nom 1`),
        fact_entete = first(`Fact : Texte en-tête`),
        compte_general = first(`Cpte gén : Libellé`),
        reserve = sum(reserve),
        ae = sum(ae),
        paye = sum(paye),
        bloque = sum(bloque),
        notes = notes_map(`CF - Code`, `eOTP : Code`)
      ) |>
      rowwise() |>
      mutate(
        description = description_cmde(date, fournisseur, "-", "-", fact_entete, compte_general)
      ) |>
      ungroup()
  }

  non_identifiees <- map |>
    dplyr::filter(type_depense == "autre")

  if (nrow(non_identifiees) == 0) {
    non_identifiees <- tibble::tibble()
  } else {
    non_identifiees <- non_identifiees |>
      group_by(annee, nature, id) |>
      summarise(
        reserve = sum(reserve),
        ae = sum(ae),
        paye = sum(paye),
        bloque = sum(bloque),
        notes = notes_map(`CF - Code`, `eOTP : Code`)
      ) |>
      rowwise() |>
      mutate(
        # A35 (corrigé) : « Dépenses <année> non identifiées de <nature> ».
        description = paste0("Dépenses ", annee, " non identifiées de ", nature)
      )
  }

  res <- bind_rows(missions, commandes, factures, non_identifiees) |>
    mutate(
      engage = round(ae - paye - bloque, digits = 2),
      annee = as.integer(annee),
      # Sommes BRUTES des quatre composantes MAP (non corrigées) —
      # conservées en mémoire : en aval, simplifier_depenses() modifie
      # `paye` et `bloque` (report des engagements négatifs) alors que
      # `cp`, `bf` et `sr` gardent la valeur brute (décision du
      # 26/12/2026). `reserve` (solde réservations) n'est à ce jour
      # JAMAIS modifiée par la simplification, mais `sr` est conservée
      # par sécurité et symétrie — d'autres jeux de données ou évolutions
      # restent ouverts.
      cp = paye,
      bf = bloque,
      sr = reserve
    )

  if (!"notes" %in% colnames(res))
    res$notes <- ""

  # Colonnes du contrat des 4 sources (nature … notes) + QUATRE colonnes
  # auxiliaires propres aux MAP : ae (AE consommés), cp (CP consommés),
  # bf (blocages de fond) et sr (solde réservations) — sommes BRUTES.
  # NON affichées — exclues de tbl_depenses() (cf. cols_tbl_depenses) —
  # mais conservées en mémoire (depenses()) pour permettre ultérieurement
  # de retrouver les composantes MAP brutes (ex. « AE restant » =
  # ae - cp - bf avant simplification ; CP/BF/SR bruts après
  # simplification — celle-ci CONSOMME les blocages et la valeur brute
  # n'est pas recalculable depuis les composantes affichées)
  # (décision du 26/12/2026).
  res |>
    select(nature, annee, id, description, reserve, engage, paye, bloque,
           ae, cp, bf, sr, notes)
}

# --- Représentation intermédiaire et agrégats ----------------------
#
# Conception du 26/12/2026 (PLAN.md S5–S8) : un tableau INTERMÉDIAIRE en
# granularité (id, année, nature, cfi, eotp), AVANT simplification, sert de
# socle à deux agrégats :
#   - le tableau DES DÉPENSES (par id : min(année), mode(nature) — première si
#     égalité —, 1re description/note, sommes numériques, montant recalculé) ;
#   - le tableau AGRÉGÉ par compte (année, nature, cfi, eotp).
# Le tableau dépenses dérivé est ÉQUIVALENT au chemin actuel
# assembler_depenses() (vérifié sur les jeux dotations et PRINCESSE, avec et
# sans simplification — écarts numériques nuls).
#
# Multi-exercices : à l'agrégation par dépense on retient min(année) ; dans les
# tableaux détaillés/agrégés les exercices restent DISTINGUÉS (PRINCESSE : une
# commande 2019/2020 éclate en deux lignes intermédiaires). SIFAC : toute la
# source est « Fonctionnement » (S5) ; l'année vient de la date d'engagement de
# chaque ligne (S6). eOTP/cfi sans valeur (MAP « - », SIFAC vide, métadonnées)
# -> tiret cadratin « — » (S7).

# Tiret cadratin « — » pour les valeurs vides (NA, chaîne vide ou « - »).
tiret_si_vide <- function(x) {
  x <- as.character(x)
  x[is.na(x) | trimws(x) %in% c("", "-")] <- "\u2014"
  x
}

# Mode d'un vecteur : valeur la plus fréquente ; égalité -> première (ordre
# alphabétique, déterministe). N'est PAS base::mode() (classe R d'un objet).
mode_valeur <- function(x) {
  x <- x[!is.na(x)]
  if (length(x) == 0)
    return(NA_character_)
  tb <- table(x)
  names(tb)[order(-as.numeric(tb), names(tb))][1]
}

# Somme en préservant NA : NA si tout NA (auxiliaires ae/cp/bf/sr des sources
# non-MAP — ni 0 ni inventé), sinon somme des valeurs non NA.
somme_na <- function(x) {
  if (all(is.na(x))) NA_real_ else sum(x, na.rm = TRUE)
}

# Tableau intermédiaire : agrégation des lignes brutes des sources par
# (id, année, nature, cfi, eotp) ; ids PRÉFIXÉS par la source (rh_/dep_/
# map_/sifac_). Champs numériques sommés : reserve, engage, paye, bloque
# + auxiliaires ae/cp/bf/sr (MAP : sommes brutes des composantes ; SIFAC :
# ae = Σ engagé, cp = Σ payé, bf = sr = NA — S2–S3 ; métadonnées : NA). `description` et `notes` —
# unitaires par dépense — sont rattachées AU NIVEAU DE LA DÉPENSE : pour MAP,
# calcul_depenses_map() construit la description depuis la première ligne de
# chaque dépense (les champs varient dans un id — ex. « Fact : Texte en-tête »),
# d'où un rattachement par id (et non par sous-groupe) pour rester équivalent.
tableau_intermediaire <- function(dep_p, dep_ad, dep_map_brut,
                                  dep_sifac_brut = NULL) {
  vides <- c("reserve", "engage", "paye", "bloque", "ae", "cp", "bf", "sr")
  vides_na <- c("ae", "cp", "bf", "sr")

  # Personnel (RH) : nature « Personnel », cfi = eotp = « — », engage/bloqué nuls.
  p <- if (is.null(dep_p) || nrow(dep_p) == 0) {
    tibble::tibble()
  } else {
    t <- dep_p |>
      mutate(id = paste0("rh_", id), nature = "Personnel",
             annee = as.numeric(annee), cfi = "\u2014", eotp = "\u2014",
             # Colonnes vides en Excel lues comme LOGIQUES (NA) : coercion
             # en numérique AVANT replace_na — sinon 0 est coercé en FALSE
             # (bug latent : colonnes logiques FALSE dans l'intermédiaire,
             # révélé par la modale de détail — label_euro sur FALSE).
             across(any_of(c("reserve", "paye")), as.numeric),
             engage = 0, bloque = 0) |>
      tidyr::replace_na(list(reserve = 0, paye = 0))
    for (v in vides_na) t[[v]] <- NA_real_
    t |> select(id, annee, nature, cfi, eotp, description, notes, all_of(vides))
  }

  # Autres dépenses (métadonnées) : cfi = eotp = « — », nature native.
  a <- if (is.null(dep_ad) || nrow(dep_ad) == 0) {
    tibble::tibble()
  } else {
    t <- dep_ad |>
      mutate(id = paste0("dep_", id), annee = as.numeric(annee),
             cfi = "\u2014", eotp = "\u2014",
             # Coercion numérique avant replace_na — cf. branche Personnel.
             across(any_of(c("reserve", "engage", "paye", "bloque")),
                    as.numeric)) |>
      tidyr::replace_na(list(reserve = 0, engage = 0, paye = 0, bloque = 0))
    for (v in vides_na) t[[v]] <- NA_real_
    t |> select(id, annee, nature, cfi, eotp, description, notes, all_of(vides))
  }

  # MAP : agrégat fin (id, année, nature, cfi, eotp) depuis les lignes brutes ;
  # description/notes rattachées par id depuis calcul_depenses_map().
  mp <- if (is.null(dep_map_brut) || nrow(dep_map_brut) == 0) {
    tibble::tibble()
  } else {
    fin <- dep_map_brut |>
      mutate(annee = as.numeric(Exercice), nature = `Nature de dépenses`,
             cfi = tiret_si_vide(`CF - Code`), eotp = tiret_si_vide(`eOTP : Code`)) |>
      group_by(id, annee, nature, cfi, eotp) |>
      summarise(reserve = sum(`Solde réservations`, na.rm = TRUE),
                ae = sum(`AE consommés`, na.rm = TRUE),
                paye = sum(`CP consommés`, na.rm = TRUE),
                bloque = sum(`Blocage de fond`, na.rm = TRUE),
                .groups = "drop") |>
      mutate(engage = ae - paye - bloque,  # NON arrondi (arrondi au niveau dépense)
             cp = paye, bf = bloque, sr = reserve)
    dep <- calcul_depenses_map(dep_map_brut)
    dn <- if (is.null(dep)) {
      tibble::tibble(id = character(), description = character(),
                     notes = character())
    } else {
      dep |> select(id, description, notes)
    }
    fin |>
      left_join(dn, by = "id") |>
      mutate(id = paste0("map_", id)) |>
      select(id, annee, nature, cfi, eotp, description, notes, all_of(vides))
  }

  # SIFAC : agrégat fin (id, année) depuis les lignes brutes — nature
  # « Fonctionnement » (S5), année = year(Date initiale de l'engagement)
  # PAR LIGNE (S6 — le min(année) au niveau dépense est pris par
  # depenses_depuis_intermediaire), cfi = Centre fin. / eOTP = tiret si
  # vide (S7 — Elément d'OTP vide en SIFAC), engage = Σ « Montant engagé
  # HTR » − Σ « Montant payé HTR » (S2), reserve = bloque = 0 ;
  # auxiliaires ae = Σ engagé, cp = Σ payé, bf = sr = NA (S2–S3).
  # Description/notes rattachées au niveau dépense (id), comme MAP —
  # même construction que la v1 (resume_champ : valeurs uniques de
  # chaque champ, concaténées).
  sf <- if (is.null(dep_sifac_brut) || nrow(dep_sifac_brut) == 0) {
    tibble::tibble()
  } else {
    fin <- dep_sifac_brut |>
      mutate(annee = as.numeric(lubridate::year(`Date initiale de l'engagement`)),
             nature = "Fonctionnement",
             cfi = tiret_si_vide(`Centre fin.`),
             eotp = tiret_si_vide(`Elément d'OTP`),
             id = `Numéro de flux`) |>
      group_by(id, annee, nature, cfi, eotp) |>
      summarise(reserve = 0,
                ae = sum(`Montant engagé HTR`, na.rm = TRUE),
                paye = sum(`Montant payé HTR`, na.rm = TRUE),
                bloque = 0,
                .groups = "drop") |>
      mutate(engage = ae - paye,   # v1 : engage = engagé − payé
             cp = paye,
             bf = NA_real_,        # S3 : pas de blocage de fonds en SIFAC
             sr = NA_real_)        # S2 : pas de réservation en SIFAC
    dn <- dep_sifac_brut |>
      group_by(`Numéro de flux`) |>
      summarise(
        description = paste(resume_champ(`Nom du tiers`),
                            resume_champ(`Libellé du flux`),
                            resume_champ(`Libellé Compte général`),
                            sep = " / "),
        notes = notes_map(`Centre fin.`, `Elément d'OTP`),
        .groups = "drop") |>
      mutate(id = `Numéro de flux`) |>
      select(id, description, notes)
    fin |>
      left_join(dn, by = "id") |>
      mutate(id = paste0("sifac_", id)) |>
      select(id, annee, nature, cfi, eotp, description, notes, all_of(vides))
  }

  out <- bind_rows(p, a, mp, sf)
  if (nrow(out) == 0)
    return(NULL)
  out
}

# Dépenses dérivées de l'intermédiaire : agrégation par id — min(année),
# mode(nature) (première si égalité), 1re description/note, sommes numériques
# (auxiliaires ae/cp/bf/sr préservés en NA si tout NA) — puis montant
# recalculé (reserve + engage + paye + bloque) et mêmes options
# exclure_nulles/simplifier que assembler_depenses(). `engage` arrondi à 2
# décimales comme calcul_depenses_map(). ÉQUIVALENT au chemin actuel (vérifié
# sur dotations + PRINCESSE, avec et sans simplification — écarts nuls).
depenses_depuis_intermediaire <- function(inter, exclure_nulles = FALSE,
                                          simplifier = FALSE) {
  if (is.null(inter) || nrow(inter) == 0)
    return(NULL)
  dep <- inter |>
    group_by(id) |>
    summarise(
      annee = min(annee, na.rm = TRUE),
      nature = mode_valeur(nature),
      description = first(description),
      notes = first(notes),
      reserve = sum(reserve, na.rm = TRUE),
      engage = sum(engage, na.rm = TRUE),
      paye = sum(paye, na.rm = TRUE),
      bloque = sum(bloque, na.rm = TRUE),
      ae = somme_na(ae), cp = somme_na(cp),
      bf = somme_na(bf), sr = somme_na(sr),
      .groups = "drop") |>
    mutate(engage = round(engage, 2)) |>
    tidyr::replace_na(list(reserve = 0, engage = 0, paye = 0, bloque = 0)) |>
    mutate(montant = reserve + engage + paye + bloque) |>
    arrange(annee, nature, id)
  if (isTRUE(exclure_nulles))
    dep <- dep |> dplyr::filter(!est_virtuellement_nul(montant))
  if (isTRUE(simplifier))
    dep <- dep |> simplifier_depenses()
  dep |>
    select(nature, annee, id, description, reserve, engage, paye, bloque,
           ae, cp, bf, sr, notes, montant)
}

# Tableau agrégé par compte : (année, nature, cfi, eotp) ; sommes numériques,
# montant recalculé ; perd id/description/note. Vue « par CFI/eOTP/exercice/
# nature » (analogue au « Détails MAP » de la v1 — calcul_consommation_map —
# mais pour TOUTES les sources : métadonnées en cfi = eotp = « — »). Avant
# simplification (socle intermédiaire) : les reports d'engagement (années
# négatives) y restent visibles, comme dans le détail.
tableau_agrege <- function(inter) {
  if (is.null(inter) || nrow(inter) == 0)
    return(NULL)
  inter |>
    group_by(annee, nature, cfi, eotp) |>
    summarise(
      reserve = sum(reserve, na.rm = TRUE),
      engage = sum(engage, na.rm = TRUE),
      paye = sum(paye, na.rm = TRUE),
      bloque = sum(bloque, na.rm = TRUE),
      ae = somme_na(ae), cp = somme_na(cp),
      bf = somme_na(bf), sr = somme_na(sr),
      .groups = "drop") |>
    mutate(montant = reserve + engage + paye + bloque) |>
    arrange(annee, nature, cfi, eotp)
}

# Tableau AFFICHÉ de la tuile « Consommation par exercice, CFI et eOTP »
# (page « Vue annuelle », décision du 26/12/2026) : libellés français et
# ordre figés, colonnes auxiliaires ae/cp/bf/sr EXCLUES (S1 — jamais
# affichées). La nature reste colonne (elle fait partie de la clé de
# tableau_agrege — un CFI distinct par nature en général, d'où son absence
# du TITRE de la tuile). Construit depuis l'intermédiaire AVANT
# simplification : les reports d'engagement (engagements négatifs d'une
# année à l'autre) y restent visibles — même principe que le « Détails MAP »
# de la v1 (calcul_consommation_map). NULL si pas de données.
cols_conso_exercice_cfi_eotp <- c(
  "Exercice", "Nature de la dépense", "CFI", "eOTP", "Total", "Réservé",
  "Engagé (non payé)", "Payé", "Bloqué"
)

# Colonnes MASQUÉES de la tuile : les valeurs brutes AE/CP (auxiliaires —
# S1 : jamais affichées en colonnes) sont portées dans le tableau (en fin)
# pour être exposées en info-bulle sur la cellule « Engagé (non payé) »
# (décision du 26/12/2026 — creer_cellule_survol_ae_cp). Elles restent
# NUMÉRIQUES (l'info-bulle les formate elle-même via label_euro).
cols_conso_exercice_cfi_eotp_cachees <- c("AE consommés", "CP consommés")

# Colonnes de MONTANTS formatées en label_euro pour l'affichage
# (décision utilisateur du 26/12/2026 — « 1 234,56 € », comme les
# tableaux de synthèse) ; « Exercice » (année) n'est pas un montant.
cols_conso_exercice_cfi_eotp_euros <- c(
  "Total", "Réservé", "Engagé (non payé)", "Payé", "Bloqué"
)

# Table NUMÉRIQUE (montants non formatés) — même philosophie que
# tbl_depenses (décision du 26/12/2026) : les statuts de la colonne « Total »
# (statuts_colonne_total), la surbrillance des non-nuls et l'info-bulle AE/CP
# (creer_cellule_survol_ae_cp) se calculent depuis les valeurs NUMÉRIQUES ;
# le formatage d'affichage est fait par reactable (colFormat, locale fr —
# cols_conso_exercice_cfi_eotp_euros) ; label_euro seulement dans les
# renderers (tag statut Total, info-bulle AE/CP).
tableau_conso_exercice_cfi_eotp <- function(inter) {
  agr <- tableau_agrege(inter)
  if (is.null(agr))
    return(NULL)
  agr |>
    rename(
      `Exercice` = annee,
      `Nature de la dépense` = nature,
      `CFI` = cfi,
      `eOTP` = eotp,
      `Total` = montant,
      `Réservé` = reserve,
      `Engagé (non payé)` = engage,
      `Payé` = paye,
      `Bloqué` = bloque,
      `AE consommés` = ae,
      `CP consommés` = cp
    ) |>
    select(any_of(c(cols_conso_exercice_cfi_eotp,
                    cols_conso_exercice_cfi_eotp_cachees)))
}

# --- Chips d'import (E2) : gestion d'état pure ----------------------
# L'état des puces (fichiers ajoutés/retirés) est porté par de petites
# FONCTIONS PURES — les observateurs Shiny ne font que les appeler et
# stocker le résultat dans un reactiveValues (logique testable hors
# session, cf. E1). Un fichier est une liste : id (stable, f1/f2/… —
# algonumérique, aucun échappement JS dans les boutons « retirer »),
# name, datapath, size, type.

# Ajout des fichiers d'un fileInput (`nouveau` : data.frame name/size/
# type/datapath, possiblement plusieurs lignes). Les doublons — nom ET
# taille déjà présents — sont ignorés (isTRUE(all.equal(...)) tolère
# int/double : la taille peut arriver sous deux types). Retourne
# list(fichiers = ..., compteur = ...) ; les ids suivent le compteur.
chip_ajouter <- function(fichiers, compteur, nouveau) {
  for (i in seq_len(nrow(nouveau))) {
    deja <- vapply(fichiers, function(x)
      identical(x$name, nouveau$name[i]) &&
        isTRUE(all.equal(x$size, nouveau$size[i])),
      logical(1))
    if (!any(deja)) {
      compteur <- compteur + 1L
      id_f <- paste0("f", compteur)
      fichiers[[id_f]] <- list(
        id = id_f, name = nouveau$name[i], datapath = nouveau$datapath[i],
        size = nouveau$size[i], type = nouveau$type[i]
      )
    }
  }
  list(fichiers = fichiers, compteur = compteur)
}

# Retrait d'une puce par son id stable (inoffensif si l'id est inconnu).
chip_retirer <- function(fichiers, id) {
  fichiers[[id]] <- NULL
  # cas limite : `list()[["x"]] <- NULL` vaut NULL (retrait sur un état
  # déjà vide — ex. double-clic sur ×) ; on normalise en liste vide pour
  # que l'état des puces soit toujours une liste.
  if (is.null(fichiers)) list() else fichiers
}

# Fusion des fichiers MAP nettoyés (un élément par puce) : un fichier
# invalide (NULL — illisible — ou vide) ne s'exclut que LUI-MEME du
# calcul. Assouplit la règle C4 de la v1, où un fichier invalide
# invalidait TOUT l'import (décision consignée PLAN.md, chips E2).
# Retourne NULL si aucun fichier valide.
fusionner_map <- function(res) {
  res <- Filter(function(x) !is.null(x) && nrow(x) > 0, res)
  if (length(res) == 0)
    return(NULL)
  # Exercice : type INCOHÉRENT selon les exports MAP (character pour
  # PRINCESSE, numeric pour les dotations) — bind_rows() échouerait sur le
  # mélange character + double (« Can't combine ..1$Exercice <character> and
  # ..2$Exercice <double> », bug constaté en test multi-fichiers).
  # Harmonisation en character AVANT fusion (calcul_depenses_map reconvertit
  # en entier via as.integer). Conditionnée à la présence de la colonne
  # (fusionner_map est aussi testée sur des tibbles arbitraires) ;
  # as.character() est sans avertissement de coercion, contrairement à
  # as.integer sur une chaîne vide (lignes de totaux A8). Le nettoyage
  # (nettoyer_map / lecture_map) reste IDENTIQUE à la v1 (test
  # d'équivalence v1/v2) — la normalisation vit ici, au point de fusion.
  res <- lapply(res, function(x)
    if ("Exercice" %in% names(x))
      dplyr::mutate(x, Exercice = as.character(Exercice))
    else x)
  bind_rows(res)
}

# Fusion des fichiers SIFAC valides (un élément par puce) : un fichier
# invalide (NULL — illisible — ou vide) ne s'exclut que LUI-MÈME du calcul
# (même principe que fusionner_map, C4 assoupli). Retourne NULL si aucun
# fichier valide. Pas d'harmonisation de type nécessaire : les exports
# SIFAC sont homogènes (Numéro de flux en character, dates en POSIXct,
# montants en numeric — vérifié sur le jeu dotations).
fusionner_sifac <- function(res) {
  res <- Filter(function(x) !is.null(x) && nrow(x) > 0, res)
  if (length(res) == 0)
    return(NULL)
  bind_rows(res)
}

# --- Dépenses SIFAC (E3 — lecture, vérification, pipeline données) -----
# Portage fidèle de la lecture SIFAC de la v1 (contrat figé, AGENTS.md) :
# colonnes requises + lecture brute protégée. Le calcul des dépenses
# s'appuie sur le tableau INTERMÉDIAIRE (branche SIFAC de
# tableau_intermediaire — décisions S2–S7) plutôt que sur l'ancien
# calcul_depenses_sifac() de la v1 : même sémantique (engage = engagé −
# payé, reserve = bloque = 0, nature « Fonctionnement »), plus les
# auxiliaires ae/cp (S2) et bf/sr = NA (S2–S3).

cols_sifac_requises <- c(
  "Numéro de flux",
  "Libellé du flux",
  "Date initiale de l'engagement",
  "Nom du tiers",
  "Libellé Compte général",
  "Montant engagé HTR",
  "Montant payé HTR",
  "Centre fin.",
  "Elément d'OTP",
  "Rubrique de la pièce"
)

# C4 : lecture brute séparée de la vérification des colonnes — voir lire_map.
lire_sifac <- function(fichier) {
  if (is.null(fichier))
    return(NULL)
  tryCatch(
    readxl::read_excel(fichier),
    error = function(e) {NULL}
  )
}

verifier_sifac <- function(depenses_sifac) {
  if (is.null(depenses_sifac))
    return(NULL)

  if (!all(cols_sifac_requises %in% names(depenses_sifac)))
    return(NULL)

  depenses_sifac
}

# --- Validation par fichier (chips d'import, onboarding) --------------
# Chaque source fournit une fonction `valider(fichier)` PURE renvoyant
#   list(ok, raison, donnees) :
#   ok     — fichier valide (lisible + colonnes/feuilles requises) ;
#   raison — message lisible si invalide (puce ✖ + liste d'erreurs) ;
#   donnees— données nettoyées exploitables par le pipeline (NULL sinon).
# Les puces affichent le statut ; les pipelines fusionnent les `donnees`.
# Un fichier invalide ne s'exclut que lui-même (C4 assoupli, PLAN.md).

valider_map <- function(fichier) {
  brut <- tryCatch(lire_map(fichier$datapath), error = function(e) NULL)
  if (is.null(brut))
    return(list(ok = FALSE, raison = "illisible (corrompu ou non-Excel)",
                donnees = NULL))
  m <- nettoyer_map(brut)
  if (is.null(m) || nrow(m) == 0) {
    manquantes <- cols_map_requises[!(cols_map_requises %in% names(brut))]
    raison <- if (length(manquantes) > 0)
      paste0("colonnes requises manquantes : ",
             paste(manquantes, collapse = ", "))
    else
      "aucune dépense exploitable"
    return(list(ok = FALSE, raison = raison, donnees = NULL))
  }
  list(ok = TRUE, raison = NULL, donnees = m)
}

valider_sifac <- function(fichier) {
  brut <- tryCatch(lire_sifac(fichier$datapath), error = function(e) NULL)
  if (is.null(brut))
    return(list(ok = FALSE, raison = "illisible (corrompu ou non-Excel)",
                donnees = NULL))
  s <- verifier_sifac(brut)
  if (is.null(s)) {
    manquantes <- cols_sifac_requises[!(cols_sifac_requises %in% names(brut))]
    return(list(
      ok = FALSE,
      raison = paste0("colonnes requises manquantes : ",
                      paste(manquantes, collapse = ", ")),
      donnees = NULL
    ))
  }
  # `donnees` = lignes validées, versées au pipeline (fusionner_sifac →
  # depenses_sifac_brutes → tableau_intermediaire, branche SIFAC).
  list(ok = TRUE, raison = NULL, donnees = s)
}

valider_metas <- function(fichier) {
  m <- tryCatch(
    transformer_metas(lecture_metadonnees(fichier)),
    error = function(e) NULL
  )
  if (is.null(m))
    return(list(
      ok = FALSE,
      raison = paste0(
        "feuilles manquantes ou illisibles (metadonnees, repartition, ",
        "personnel, autres_depenses) — voir la page Aide"
      ),
      donnees = NULL
    ))
  list(ok = TRUE, raison = NULL, donnees = m)
}

valider_ventilation <- function(fichier) {
  # Vérification de la structure (contrat figé — AGENTS.md « Ventilation
  # budgétaire ») : feuille « configuration » (id_ventilation, rubrique,
  # groupe, previsionnel, notes) et feuille « ventilation »
  # (id_ventilation, id_depense, notes), en-tête en ligne 1. Lecture via
  # lire_feuille_donnees (.xlsx et .ods). `donnees` = list(configuration,
  # ventilation) — le pipeline d'affectation (E4) les consumera.
  config <- lire_feuille_donnees(fichier, "configuration", skip = 0)
  if (is.null(config))
    return(list(
      ok = FALSE,
      raison = paste0(
        "feuille « configuration » manquante ou illisible — voir la page Aide"
      ),
      donnees = NULL
    ))
  manquantes <- setdiff(cols_feuille_configuration, names(config))
  if (length(manquantes) > 0)
    return(list(
      ok = FALSE,
      raison = paste0(
        "feuille « configuration » : colonne(s) manquante(s) : ",
        paste(manquantes, collapse = ", "), " — voir la page Aide"
      ),
      donnees = NULL
    ))

  ventilation <- lire_feuille_donnees(fichier, "ventilation", skip = 0)
  if (is.null(ventilation))
    return(list(
      ok = FALSE,
      raison = paste0(
        "feuille « ventilation » manquante ou illisible — voir la page Aide"
      ),
      donnees = NULL
    ))
  manquantes <- setdiff(cols_feuille_ventilation, names(ventilation))
  if (length(manquantes) > 0)
    return(list(
      ok = FALSE,
      raison = paste0(
        "feuille « ventilation » : colonne(s) manquante(s) : ",
        paste(manquantes, collapse = ", "), " — voir la page Aide"
      ),
      donnees = NULL
    ))

  list(ok = TRUE, raison = NULL,
       donnees = list(configuration = config, ventilation = ventilation))
}

# =============================================================
# Ventilation budgétaire (E4) — état, détection, exports ------
# =============================================================
# Chantier E4 (PLAN.md) : la ventilation devient un pipeline à part
# entière — configuration des rubriques éditable dans l'app (modales,
# décision E4.1), affectation des dépenses (filtres + lots + modale,
# décision E4.2), consommation par rubrique, export Excel/ODS au format
# FIGÉ (contrat AGENTS.md — feuilles et colonnes inchangées).
#
# Principe (décisions E4.1–E4.5, 26/12/2026) :
#   - l'ÉTAT de la ventilation vit en mémoire (reactiveValues côté
#     serveur) : configuration des rubriques + affectations
#     id_depense -> id_ventilation (+ notes libres). Initialisé depuis
#     le fichier importé, ré-initialisé à chaque ré-import (notification
#     si une saisie en mémoire est écrasée — décision E4.4) ;
#   - AUCUN input$ par ligne de dépense (la v1 en montait des centaines
#     — toute la famille de pièges documentée dans AGENTS.md disparaît) ;
#   - les affectations « ORPHELINES » (décision E4.5) — dépense non
#     retrouvée dans le tableau des dépenses (fichiers de dépenses non
#     chargés) ou rubrique inconnue (supprimée de la configuration) —
#     ne sont JAMAIS supprimées automatiquement : détectées,
#     signalées, consultables, supprimables uniquement par
#     l'utilisateur (« Tout supprimer » + confirmation) ;
#   - quand le fichier de dépenses manquant est chargé, les affectations
#     orphelines redeviennent normales SANS action (l'état est indexé
#     par id_depense ; la jointure d'affichage les retrouve).
#
# Les fonctions ci-dessous sont PURES (testables hors session —
# stratégie E1) ; l'état mutable vit côté serveur.
# =============================================================

# --- Configuration des rubriques -------------------------------

# État vide aux colonnes du contrat (démarrage sans fichier).
config_ventilation_vide <- function() {
  tibble::tibble(
    id_ventilation = character(), rubrique = character(),
    groupe = character(), previsionnel = numeric(), notes = character()
  )
}

# État d'affectation vide (mêmes colonnes que la feuille « ventilation »).
affectations_vide <- function() {
  tibble::tibble(
    id_depense = character(), id_ventilation = character(),
    notes = character()
  )
}

# Garantit l'existence des colonnes du contrat dans un data.frame de
# configuration (une feuille importée peut en omettre — la validation
# les exige déjà, mais l'état peut aussi venir des modales). NA TYPÉS
# (character / numeric) : un `NA` nu sur un tibble 0 ligne créerait une
# colonne LOGIQUE — collision de types dans bind_rows (bug constaté).
# NB : `rep(NA_real_, n)` et NON `rep(numeric(), n)` — ce dernier donne
# numeric(0) QUEL QUE SOIT n (rep d'un vecteur vide) et ferait ÉCHOUER
# l'assignation sur une config à n > 0 ligne (bug latent découvert par
# le test « section Ventilation omise » du 26/12/2026 — en pratique
# jamais déclenché : les configs importées/modales portent toutes les
# colonnes).
config_avec_colonnes <- function(config) {
  if (is.null(config))
    return(config_ventilation_vide())
  n <- nrow(config)
  for (col in cols_feuille_configuration)
    if (!col %in% names(config))
      config[[col]] <- if (col == "previsionnel")
        rep(NA_real_, n) else rep(NA_character_, n)
  config
}

# Normalisation de la configuration POUR L'AVAIL (affectation, graphe,
# table, export) — port du reactive config_ventilation() de la v1 :
# exclusion des lignes sans identifiant, prévisionnel numérique arrondi
# à 2 décimales, déduplication par identifiant (première ligne
# conservée), tri par groupe. Les colonnes hors contrat du fichier sont
# conservées (pass-through, comme la v1).
normaliser_config_ventilation <- function(config) {
  config <- config_avec_colonnes(config)
  id <- trimws(as.character(config$id_ventilation))
  config <- config[!is.na(id) & nzchar(id), , drop = FALSE]
  config$id_ventilation <- trimws(as.character(config$id_ventilation))
  config$previsionnel <- round(
    suppressWarnings(as.numeric(config$previsionnel)), digits = 2
  )
  config <- config[!duplicated(config$id_ventilation), , drop = FALSE]
  config[order(config$groupe, na.last = TRUE), , drop = FALSE]
}

# Alertes de configuration (port v1, A14) — `config` = état BRUT
# (lignes incomplètes comprises) :
#   - non_ventile : budget prévisionnel total (hors frais de gestion)
#     moins la somme des prévisionnels des rubriques ; NULL si pas de
#     budget (métadonnées non chargées) ;
#   - sur_ventilation : TRUE si non_ventile < 0 (la somme des
#     prévisionnels dépasse le budget) ;
#   - ids_manquants : lignes sans identifiant mais avec rubrique ou
#     prévisionnel (la modale E4.1 bloque ces lignes à la saisie ; un
#     fichier importé peut en contenir) ;
#   - doublons : identifiants en double (dédupliqués par
#     normaliser_config_ventilation mais signalés — fichier importé).
alertes_config_ventilation <- function(config, budget_total) {
  config <- config_avec_colonnes(config)
  non_ventile <- NULL
  if (!is.null(budget_total)) {
    prev <- suppressWarnings(as.numeric(config$previsionnel))
    non_ventile <- budget_total - sum(prev, na.rm = TRUE)
  }
  id <- trimws(as.character(config$id_ventilation))
  id_vide <- is.na(id) | !nzchar(id)
  ids_manquants <- sum(id_vide &
    (!is.na(config$rubrique) | !is.na(config$previsionnel)))
  ids <- id[!id_vide]
  list(
    non_ventile = non_ventile,
    sur_ventilation = !is.null(non_ventile) && non_ventile < 0,
    ids_manquants = as.integer(ids_manquants),
    doublons = unique(ids[duplicated(ids)])
  )
}

# Validation d'une rubrique saisie dans la modale (décision E4.1) :
# identifiant OBLIGATOIRE et UNIQUE (bloquant — contrairement à la v1
# qui se contentait d'avertir), rubrique obligatoire. `ids_existants` :
# identifiants de toutes les lignes de l'état ; `id_modifie` :
# identifiant d'origine lors d'une ÉDITION (la ligne ne se compare qu'
# aux AUTRES).
valider_rubrique <- function(id, rubrique, ids_existants = character(),
                             id_modifie = NULL) {
  id <- trimws(as.character(id %||% ""))
  rub <- trimws(as.character(rubrique %||% ""))
  if (!nzchar(id))
    return(list(ok = FALSE, raison = "L'identifiant est obligatoire."))
  if (!nzchar(rub))
    return(list(ok = FALSE, raison = "La rubrique est obligatoire."))
  ids_existants <- as.character(ids_existants)
  autres <- ids_existants[!is.na(ids_existants) & nzchar(ids_existants)]
  autres <- setdiff(autres, as.character(id_modifie %||% ""))
  if (id %in% autres)
    return(list(ok = FALSE,
                raison = paste0("L'identifiant « ", id, " » existe déjà.")))
  list(ok = TRUE, raison = NULL)
}

# Analyse d'un MONTANT saisi au clavier (champ « Prévisionnel » de la
# modale rubrique — décision utilisateur du 26/12/2026 : le point OU la
# virgule décimale sont acceptés). Le champ est un champ TEXTE (un
# <input type="number"> REFUSE la virgule dans certains navigateurs —
# « 150,50 » y devient « 15050 », corruption silencieuse) :
#  - séparateurs de milliers (espaces, dont insécable) ignorés ;
#  - si une virgule est présente, c'est ELLE la décimale et les points
#    sont des séparateurs de milliers (« 1.234,56 » -> 1234.56) ;
#  - sinon le point est décimal (« 150.50 » -> 150.50) ;
#  - format strict attendu : [-]entière[.décimale] ou [-].décimale —
#    toute autre saisie non vide -> NA (la validation BLOQUANTE de la
#    modale en informe l'utilisateur).
# Chaîne vide / NULL -> NA (colonne optionnelle : le champ vide n'est
# PAS une erreur — le contexte tranche via nzchar avant appel).
lire_montant_saisi <- function(s) {
  if (is.null(s))
    return(NA_real_)
  s <- trimws(as.character(s))
  if (!nzchar(s))
    return(NA_real_)
  # séparateurs de milliers (espaces ASCII + insécable) ignorés
  s <- gsub("[[:space:]]", "", s, perl = TRUE)
  s <- gsub("\u00a0", "", s, fixed = TRUE)
  # plus d'une virgule : invalide
  if (lengths(regmatches(s, gregexpr(",", s, fixed = TRUE)))[[1]] > 1)
    return(NA_real_)
  if (grepl(",", s, fixed = TRUE)) {
    # virgule décimale : les points sont des séparateurs de milliers
    s <- gsub(".", "", s, fixed = TRUE)
    s <- sub(",", ".", s, fixed = TRUE)
  }
  # format strict : au plus un point décimal, pas de notation scientifique
  if (!grepl("^-?(\\d+\\.?\\d*|\\.\\d+)$", s))
    return(NA_real_)
  suppressWarnings(as.numeric(s))
}

# Ajout / remplacement d'une ligne de configuration (modale E4.1).
# `ligne` : les 5 colonnes du contrat ; `id_modifie` : identifiant
# d'origine (édition) — la ligne est REMPLACÉE (colonnes du contrat
# uniquement ; le surplus hors contrat de la ligne existante est
# conservé), sinon AJOUTÉE. `index` (1-based) : remplacement PAR INDICE
# — nécessaire pour éditer une ligne importée SANS identifiant (la
# sélection de la table porte sur des indices ; sans indice, le
# remplacement par identifiant NA ne matcherait aucune ligne).
# Changer l'identifiant d'une rubrique existante rend orphelines les
# affectations qui y pointaient (détection E4.5 — aucun nettoyage
# automatique).
maj_ligne_config <- function(config, ligne, id_modifie = NULL,
                             index = NULL) {
  config <- config_avec_colonnes(config)
  # Colonnes du contrat absentes de `ligne` (garde défensive — la
  # modale les fournit toutes) : NA typés.
  for (col in cols_feuille_configuration)
    if (!col %in% names(ligne))
      ligne[[col]] <- if (col == "previsionnel") NA_real_ else NA_character_
  # Colonnes hors contrat de l'état (feuille importée) : absentes de la
  # modale, elles reçoivent des NA DU MÊME TYPE que la colonne existante
  # (piège logique/numérique — cf. config_avec_colonnes) ; puis
  # alignement sur l'ordre de l'état.
  for (col in setdiff(names(config), names(ligne))) {
    type_col <- config[[col]]
    # NA SCALAIRE typé (recyclé sur les lignes de `ligne` — la
    # hauteur de `config` n'y fait rien).
    ligne[[col]] <- if (is.numeric(type_col)) {
      NA_real_
    } else if (is.logical(type_col)) {
      NA
    } else {
      NA_character_
    }
  }
  ligne <- ligne[names(config)]
  # Remplacement PAR INDICE (prioritaire sur id_modifie) : la ligne
  # `index` est remplacée, surplus hors contrat conservé.
  if (!is.null(index)) {
    idx <- suppressWarnings(as.integer(index))
    if (length(idx) == 1 && !is.na(idx) && idx >= 1 && idx <= nrow(config)) {
      for (col in cols_feuille_configuration)
        config[idx, col] <- ligne[[col]]
      return(config)
    }
  }
  if (!is.null(id_modifie)) {
    idx <- which(as.character(config$id_ventilation) ==
                   as.character(id_modifie))
    if (length(idx)) {
      for (col in cols_feuille_configuration)
        config[idx[1], col] <- ligne[[col]]
      return(config)
    }
  }
  bind_rows(config, ligne)
}

# Propagation d'un RENOMMAGE de rubrique (décision utilisateur du
# 26/12/2026) : quand l'identifiant d'une rubrique est modifié, les
# affectations qui pointaient sur l'ANCIEN identifiant basculent sur le
# NOUVEAU — un renommage ne crée donc PAS d'orphelines (comportement
# « cohérent » demandé ; la v1 exigeait une ré-association manuelle).
# Correspondance EXACTE sur l'identifiant brut (même chaîne que dans les
# affectations). Sans effet si ids vides/égaux ou affectations vides.
renommer_rubrique <- function(affectations, ancien_id, nouveau_id) {
  if (is.null(affectations) || !nrow(affectations))
    return(affectations)
  ancien_id <- trimws(as.character(ancien_id %||% ""))
  nouveau_id <- trimws(as.character(nouveau_id %||% ""))
  if (!nzchar(ancien_id) || !nzchar(nouveau_id) ||
      identical(ancien_id, nouveau_id))
    return(affectations)
  idx <- which(!is.na(affectations$id_ventilation) &
                 trimws(as.character(affectations$id_ventilation)) ==
                 ancien_id)
  if (length(idx))
    affectations$id_ventilation[idx] <- nouveau_id
  affectations
}

# Suppression d'une rubrique (décision utilisateur du 26/12/2026) : les
# affectations qui pointaient sur un identifiant SUPPRIMÉ deviennent
# « non ventilées » (id_ventilation vidé) — les NOTES LIBRES sont
# CONSERVÉES (la ligne d'affectation est conservée, seul l'identifiant
# est vidé). Contrairement aux orphelines importées (E4.5 — jamais
# supprimées), la suppression faite DANS l'app détache volontairement.
# Sans effet si ids vides ou affectations vides.
desaffecter_rubriques <- function(affectations, ids_supprimes) {
  if (is.null(affectations) || !nrow(affectations))
    return(affectations)
  ids_supprimes <- as.character(ids_supprimes)
  ids_supprimes <- ids_supprimes[!is.na(ids_supprimes) &
                                 nzchar(trimws(ids_supprimes))]
  if (!length(ids_supprimes))
    return(affectations)
  idx <- which(!is.na(affectations$id_ventilation) &
                 trimws(as.character(affectations$id_ventilation)) %in%
                 trimws(ids_supprimes))
  if (length(idx))
    affectations$id_ventilation[idx] <- NA_character_
  affectations
}

# Suppression de lignes de configuration par INDICE (1-based) — le bouton
# « Supprimer » PAR LIGNE de la table des rubriques envoie l'indice de la
# ligne (les lignes sans identifiant, importées incomplètes, sont
# supprimables aussi).
retirer_lignes_config <- function(config, index_lignes) {
  if (is.null(config) || !nrow(config))
    return(config_ventilation_vide())
  index_lignes <- as.integer(index_lignes)
  index_lignes <- index_lignes[!is.na(index_lignes)]
  if (!length(index_lignes))
    return(config)
  config[-index_lignes, , drop = FALSE]
}

# --- Affectations (état en mémoire) -----------------------------

# État initial depuis la feuille « ventilation » du fichier importé :
# colonnes du contrat, lignes sans id_depense écartées (lignes vides du
# modèle), tout en character (les identifiants numériques du fichier
# sont coercés), déduplication par id_depense (DERNIÈRE ligne conservée —
# sémantique « la dernière saisie l'emporte » ; la v1 dupliquait la
# dépense en cas d'id en double). LES ORPHELINES SONT CONSERVÉES
# (décision E4.5 — aucune suppression automatique).
affectations_depuis_fichier <- function(vent) {
  if (is.null(vent))
    return(affectations_vide())
  # NA typés (character) — cf. config_avec_colonnes (piège logique).
  n <- nrow(vent)
  for (col in cols_feuille_ventilation)
    if (!col %in% names(vent))
      vent[[col]] <- rep(NA_character_, n)
  vent <- vent[!is.na(vent$id_depense) &
                 nzchar(trimws(as.character(vent$id_depense))), ,
               drop = FALSE]
  vent$id_depense <- trimws(as.character(vent$id_depense))
  iv <- trimws(as.character(vent$id_ventilation))
  vent$id_ventilation <- if_else(is.na(iv) | !nzchar(iv), NA_character_, iv)
  nt <- as.character(vent$notes)
  vent$notes <- if_else(is.na(nt), NA_character_, trimws(nt))
  vent <- vent[, cols_feuille_ventilation, drop = FALSE]
  vent[!duplicated(vent$id_depense, fromLast = TRUE), , drop = FALSE]
}

# Détection des affectations ORPHELINES (décision E4.5) :
#   - cas A « dépense non retrouvée » : id_depense absent du tableau
#     des dépenses (typiquement : fichier de dépenses non chargé) ;
#   - cas B « rubrique inconnue » : id_ventilation non vide mais absent
#     de la configuration (rubrique supprimée ou identifiant modifié).
# Les lignes « note seule » (id_ventilation vide) ne sont signalées que
# si la dépense est manquante (cas A). Retour : sous-table des
# affectations + colonne `raison`, ou NULL si aucune orpheline. NB :
# `ids_depenses` NULL/vides => toutes les lignes sont en cas A (le
# serveur n'affiche l'alerte que si des dépenses sont chargées).
detecter_affectations_orphelines <- function(affectations, ids_depenses,
                                             ids_config) {
  if (is.null(affectations) || !nrow(affectations))
    return(NULL)
  id_chr <- as.character(affectations$id_depense)
  id_v <- trimws(as.character(affectations$id_ventilation))
  id_v <- if_else(is.na(id_v) | !nzchar(id_v), NA_character_, id_v)
  dep_manquante <- !(id_chr %in% as.character(ids_depenses %||%
                                               character()))
  rub_inconnue <- !is.na(id_v) &
    !(id_v %in% as.character(ids_config %||% character()))
  raison <- if_else(
    dep_manquante & rub_inconnue,
    "dépense non retrouvée ; rubrique inconnue",
    if_else(dep_manquante, "dépense non retrouvée",
            if_else(rub_inconnue, "rubrique inconnue (supprimée ?)", ""))
  )
  keep <- dep_manquante | rub_inconnue
  if (!any(keep))
    return(NULL)
  out <- affectations[keep, , drop = FALSE]
  out$raison <- raison[keep]
  out
}

# Retrait des orphelines de l'état — action EXPLICITE de l'utilisateur
# (décision E4.5 : bouton « Tout supprimer » de la modale, avec
# confirmation). Jointure par id_depense (l'état est unique par id).
retirer_orphelines <- function(affectations, orphelines) {
  if (is.null(affectations) || !nrow(affectations) ||
      is.null(orphelines) || !nrow(orphelines))
    return(affectations)
  anti_join(affectations, orphelines, by = "id_depense")
}

# Nombre d'affectations ÉCRASÉES par une ré-initialisation depuis un
# fichier importé (décision E4.4 — notification explicite, pas de
# dialogue bloquant) : lignes de l'état en mémoire absentes du fichier,
# ou dont l'affectation (rubrique / note) diffère de celle du fichier.
# `ancienne` = état courant (affectations_maj…) ; `nouvelle` = état
# dérivé du fichier (affectations_depuis_fichier). Retour entier >= 0.
compter_affectations_eccrasees <- function(ancienne, nouvelle) {
  if (is.null(ancienne) || !nrow(ancienne))
    return(0L)
  nouvelle <- nouvelle %||% affectations_vide()
  # Clef de comparaison (id, rubrique, note) — NA normalisés en chaîne
  # vide des DEUX côtés (comparaison cohérente ; paste(NA) donnerait
  # « NA » et masquerait les distinctions vides/NA).
  clef <- function(id, iv, nt) {
    paste(id,
          ifelse(is.na(iv), "", iv),
          ifelse(is.na(nt), "", nt),
          sep = "\r")
  }
  cles_anc <- clef(ancienne$id_depense, ancienne$id_ventilation,
                   ancienne$notes)
  idx <- match(ancienne$id_depense, nouvelle$id_depense)
  cles_nouv <- rep("", length(idx))   # absentes du fichier : différentes
  present <- !is.na(idx)
  cles_nouv[present] <- clef(nouvelle$id_depense[idx[present]],
                             nouvelle$id_ventilation[idx[present]],
                             nouvelle$notes[idx[present]])
  as.integer(sum(cles_anc != cles_nouv))
}

# Mise à jour de l'état (édition en place des cellules « Ventilation » /
# « Note » de la page d'affectation — décision du 26/12/2026 ; l'affectation
# par lot — unique usager multi-ids — a été supprimée le même jour) :
#   - `ids` : identifiants des dépenses concernées (un seul dans
#     l'édition en place ; la fonction conserve la signature multi-ids) ;
#   - `id_ventilation` : nouvelle valeur (NA = non ventilée) ; NULL pour
#     NE PAS toucher la colonne — une affectation de rubrique ne modifie
#     jamais les notes libres (comme la v1) ;
#   - `notes` : nouvelle valeur ; NULL pour ne pas toucher.
# Les ids absents de l'état sont AJOUTÉS (lignes neuves) ; les ids
# vides/NA sont ignorés.
affectations_maj <- function(affectations, ids, id_ventilation = NULL,
                             notes = NULL) {
  if (is.null(id_ventilation) && is.null(notes))
    return(affectations)
  ids <- unique(as.character(ids))
  ids <- ids[!is.na(ids) & nzchar(ids)]
  if (!length(ids))
    return(affectations)
  if (is.null(affectations))
    affectations <- affectations_vide()
  idx <- match(ids, affectations$id_depense)
  present <- !is.na(idx)
  if (!is.null(id_ventilation))
    affectations$id_ventilation[idx[present]] <- id_ventilation
  if (!is.null(notes))
    affectations$notes[idx[present]] <- notes
  nouveaux <- ids[!present]
  if (length(nouveaux)) {
    affectations <- bind_rows(
      affectations,
      tibble::tibble(
        id_depense = nouveaux,
        id_ventilation = id_ventilation %||% NA_character_,
        notes = notes %||% NA_character_
      )
    )
  }
  affectations
}

# Libellés des rubriques pour les selects (« [id] rubrique », convention
# v1 noms_ventilation — le groupe n'entrait pas dans le libellé). NA si
# identifiant vide.
noms_ventilation <- function(id_ventilation, rubrique) {
  id <- trimws(as.character(id_ventilation))
  res <- paste0("[", id_ventilation, "] ", rubrique)
  res[is.na(id) | !nzchar(id)] <- NA_character_
  res
}

# Filtrage des lignes de la page d'affectation — adapté de
# filtrer_lignes_ventilation (C1/D7 v1) à l'état v2. Révision du
# 26/12/2026 : le filtre RUBRIQUE est supprimé (l'affectation se fait
# en place, cellule par cellule — plus besoin de filtrer par rubrique)
# et trois filtres sont AJOUTÉS : source (MAP / SIFAC / Métadonnées —
# source_depense déduit du préfixe d'id), CFI et eOTP (restriction par
# `ids` — identifiants des dépenses ayant au moins un compte avec le
# CFI / eOTP donné, via ids_cfi_eotp sur le tableau intermédiaire).
# Sentinelles non vides (piège selectize, AGENTS.md) : « __tous__ » ;
# NULL / "" = pas de filtre. La recherche est littérale et insensible
# à la casse (id + description).
filtrer_lignes_affectation <- function(dep, annee, nature, source, ids,
                                       recherche) {
  if (is.null(dep) || !nrow(dep))
    return(dep)
  res <- dep
  if (!is.null(annee) && nzchar(annee) && annee != "__tous__")
    res <- res[as.character(res$annee) == annee, , drop = FALSE]
  if (!is.null(nature) && nzchar(nature) && nature != "__tous__")
    res <- res[!is.na(res$nature) & res$nature == nature, , drop = FALSE]
  if (!is.null(source) && nzchar(source) && source != "__tous__" &&
      nrow(res))
    res <- res[vapply(res$id_depense, source_depense, character(1)) == source,
               , drop = FALSE]
  if (!is.null(ids))
    res <- res[res$id_depense %in% ids, , drop = FALSE]
  if (!is.null(recherche) && nzchar(recherche)) {
    texte <- tolower(paste(res$id_depense, res$description, sep = " "))
    res <- res[grepl(tolower(recherche), texte, fixed = TRUE), ,
               drop = FALSE]
  }
  res
}

# Table de la page d'affectation : dépenses + état courant (affectation
# + note libre) + libellé de rubrique. `dep` = depenses(). Colonnes :
# id_depense, annee, nature, description, montant, id_ventilation
# (MASQUÉE — édition en place), Ventilation (affichage : « — » si non
# ventilée, « ⚠ [id] (inconnue) » si la rubrique n'existe plus), notes
# (la colonne « Ventilation » PRÉCÈDE la colonne « notes » — décision
# utilisateur du 26/12/2026).
table_affectation <- function(dep, affectations, config) {
  if (is.null(dep))
    return(NULL)
  aff <- affectations %||% affectations_vide()
  cfg <- config_avec_colonnes(config)
  dep |>
    transmute(
      id_depense = as.character(id),
      annee = annee,
      nature = nature,
      description = description,
      montant = montant
    ) |>
    left_join(
      aff[, c("id_depense", "id_ventilation", "notes"), drop = FALSE],
      by = "id_depense"
    ) |>
    left_join(
      cfg[, c("id_ventilation", "rubrique"), drop = FALSE],
      by = "id_ventilation"
    ) |>
    mutate(
      id_ventilation = {
        iv <- trimws(as.character(id_ventilation))
        if_else(is.na(iv) | !nzchar(iv), NA_character_, iv)
      },
      notes = if_else(is.na(notes), NA_character_, notes),
      Ventilation = case_when(
        is.na(id_ventilation) ~ "—",
        !is.na(rubrique) & nzchar(trimws(as.character(rubrique))) ~
          trimws(as.character(rubrique)),
        TRUE ~ paste0("⚠ ", id_ventilation, " (inconnue)")
      )
    ) |>
    select(id_depense, annee, nature, description, montant,
           id_ventilation, Ventilation, notes)
}

# --- Consommation par rubrique (ports v1, fonctions pures) -----

# Dépenses jointes à l'état de ventilation (socle de la consommation
# par rubrique) : id_ventilation de l'état, normalisé — une affectation
# vers une rubrique absente de la configuration devient NA (comme la
# v1, qui factorait sur les niveaux de la config) : ces dépenses
# tombent dans « Non ventilées ».
depenses_ventilees <- function(dep, affectations, config) {
  if (is.null(dep) || !nrow(dep))
    return(NULL)
  aff <- affectations %||% affectations_vide()
  cfg_ids <- unique(config_avec_colonnes(config) |>
                      pull(id_ventilation))
  dep |>
    left_join(
      aff[, c("id_depense", "id_ventilation"), drop = FALSE],
      by = c("id" = "id_depense")
    ) |>
    mutate(
      id_ventilation = {
        iv <- trimws(as.character(id_ventilation))
        if_else(is.na(iv) | !nzchar(iv) | !(iv %in% cfg_ids),
                NA_character_, iv)
      }
    )
}

# Agrégat de consommation par (année, id_ventilation) — port de
# consommation_ventilation (v1). NULL si aucune dépense ventilée.
consommation_ventilation <- function(dep_ventilees) {
  if (is.null(dep_ventilees) || !nrow(dep_ventilees))
    return(NULL)
  dep_ventilees |>
    group_by(annee, id_ventilation) |>
    summarise(
      reserve = sum(reserve, na.rm = TRUE),
      engage = sum(engage, na.rm = TRUE),
      paye = sum(paye, na.rm = TRUE),
      bloque = sum(bloque, na.rm = TRUE),
      consomme = sum(montant, na.rm = TRUE),
      .groups = "drop"
    )
}

# --- Page « Consommation par rubrique » : les DEUX tableaux (S21) -----
# Décision utilisateur du 26/12/2026 : l'ancienne table de synthèse HTML
# (port v1, une seule table dans la tuile du graphe) est remplacée par
# DEUX tableaux, chacun dans sa tuile — « Consommation du budget » (même
# format que la tuile homonyme de la Synthèse : tableau_conso_budget) et
# « Consommation annuelle » (même format que le tableau homonyme de la
# Vue annuelle : tableau_consommation_annuelle). SEUL le regroupement
# des lignes change : les rubriques sont groupées par GROUPE (ligne
# d'en-tête par groupe — intitulé en tan — puis rubriques), avec les
# lignes spéciales « NON GROUPÉES » et « Non ventilées » (même squelette
# que l'ancienne table / la v1). Les montants sont NUMÉRIQUES (formatage
# + styles côté rendu — reactable_std), comme les tableaux de référence.

# Ligne « Non ventilées » : budget non ventilé (id NA) — la jointure
# NA == NA (dplyr) y rattache la consommation des dépenses sans
# affectation (comportement v1). NULL ou <= 0 : pas d'injection (la
# ligne n'apparaît que s'il y a des dépenses sans affectation).
config_avec_non_ventilees <- function(config, non_ventile) {
  if (is.null(non_ventile) || non_ventile <= 0)
    return(config)
  bind_rows(
    config,
    tibble::tibble(
      id_ventilation = NA_character_,
      rubrique = NA_character_,
      groupe = NA_character_,
      previsionnel = non_ventile
    )
  )
}

# Squelette de regroupement partagé par les DEUX tableaux : une ligne
# d'en-tête par GROUPE (intitulé = nom du groupe en CAPITALES, sommes
# des colonnes numériques du groupe) suivie de ses rubriques, puis
# « NON GROUPÉES » (rubriques sans groupe — qui agrègent aussi la ligne
# « Non ventilées », comportement v1) et la ligne « Non ventilées ».
# `donnees` : une ligne par id_ventilation (NA = « Non ventilées »),
# colonnes id_ventilation, rubrique, groupe + colonnes NUMÉRIQUES
# (celles du tableau appelant — l'ordre des colonnes numériques est
# conservé). Retourne : tibble `label` (première colonne), `type_ligne`
# ("groupe" | "rubrique" — stylage tan/gras et totaux, JAMAIS affichée :
# colonne masquée au rendu) + les colonnes numériques.
lignes_groupees_ventilation <- function(donnees) {
  nums <- setdiff(names(donnees),
                  c("id_ventilation", "rubrique", "groupe"))
  lignes_groupe <- donnees |>
    group_by(groupe) |>
    summarise(across(all_of(nums), ~ sum(.x, na.rm = TRUE)),
              .groups = "drop")

  bind_rows(
    mutate(donnees, type_ligne = "rubrique"),
    mutate(lignes_groupe, type_ligne = "groupe")
  ) |>
    # La ligne d'en-tête précède ses rubriques ("groupe" < "rubrique"
    # alphabétiquement) ; groupe NA en dernier (« NON GROUPÉES » après
    # les groupes nommés) ; rubriques alphabétiques dans le groupe.
    arrange(groupe, type_ligne, rubrique) |>
    mutate(
      label = ifelse(
        type_ligne == "groupe",
        ifelse(is.na(groupe), "NON GROUPÉES",
               stringr::str_to_upper(groupe)),
        ifelse(is.na(rubrique), "Non ventilées", rubrique)
      )
    ) |>
    select(label, type_ligne, all_of(nums))
}

# « Consommation du budget » de la page — MÊME format que la tuile
# homonyme de la Synthèse (tableau_conso_budget : Prévisionnel /
# Consommé / Part consommée / Disponible + ligne « Total » en gras ;
# négatifs en rouge et part > 100 % + barre au RENDU) — mais lignes
# groupées par GROUPE (et non par nature). `conso` =
# consommation_ventilation() ; `config` = état normalisé ; `non_ventile`
# = budget non ventilé (NULL si pas de budget).
tableau_conso_budget_rubrique <- function(conso, config, non_ventile) {
  if (is.null(conso))
    return(NULL)
  config <- config_avec_non_ventilees(config_avec_colonnes(config),
                                      non_ventile)

  # Consommé par rubrique (somme sur les années — années NA exclues,
  # comme l'ancienne table) ; les rubriques sans consommation (ou sans
  # dépenses du tout) restent via la jointure avec la configuration
  # (montant 0 — D9 : prévisionnel sans consommation = budget non entamé).
  consomme_par_id <- conso |>
    filter(!is.na(annee)) |>
    group_by(id_ventilation) |>
    summarise(Consommé = sum(consomme, na.rm = TRUE), .groups = "drop")

  donnees <- consomme_par_id |>
    full_join(
      config[, c("id_ventilation", "rubrique", "groupe", "previsionnel"),
             drop = FALSE],
      by = "id_ventilation"
    ) |>
    mutate(across(where(is.numeric), ~ replace_na(.x, 0))) |>
    rename(Prévisionnel = previsionnel) |>
    select(id_ventilation, rubrique, groupe, Prévisionnel, Consommé)

  tbl <- lignes_groupees_ventilation(donnees)

  # Ligne « Total » : somme des lignes RUBRIQUE (les lignes d'en-tête de
  # groupe sont exclues — sinon double comptage) ; sa Part est le ratio
  # des TOTAUX (pas la somme des ratios — comme la Synthèse).
  total <- tbl |>
    filter(type_ligne == "rubrique") |>
    summarise(across(where(is.numeric), ~ sum(.x, na.rm = TRUE)),
              .groups = "drop") |>
    mutate(type_ligne = "total", label = "Total")

  tbl |>
    bind_rows(total) |>
    mutate(
      # A10 : NA (rendu « — ») quand la rubrique n'a pas de prévisionnel.
      `Part consommée` = div_protegee(Consommé, Prévisionnel),
      Disponible = Prévisionnel - Consommé
    ) |>
    rename(`GROUPE / rubrique de ventilation` = label) |>
    select(`GROUPE / rubrique de ventilation`, type_ligne,
           Prévisionnel, Consommé, `Part consommée`, Disponible)
}

# « Consommation annuelle » de la page — MÊME format que le tableau
# homonyme de la Vue annuelle (tableau_consommation_annuelle : UNE
# colonne par année + « Total » en gras ; négatifs en rouge au RENDU) —
# mais lignes groupées par GROUPE. PAS de ligne « Total » (comme le
# tableau de référence : seule la colonne « Total » existe).
tableau_conso_annuelle_rubrique <- function(conso, config, non_ventile) {
  if (is.null(conso))
    return(NULL)
  config <- config_avec_non_ventilees(config_avec_colonnes(config),
                                      non_ventile)

  # Consommation par (rubrique, année) — pivot large (même mécanique que
  # tableau_consommation_annuelle ; années NA exclues). Le prévisionnel
  # n'intervient PAS dans ce tableau (colonnes = années + Total).
  conso_id_annee <- conso |>
    filter(!is.na(annee)) |>
    group_by(id_ventilation, annee) |>
    summarise(consomme = sum(consomme, na.rm = TRUE), .groups = "drop") |>
    pivot_wider(names_from = annee, values_from = consomme,
                values_fill = 0) |>
    mutate(Total = rowSums(across(where(is.numeric))))

  # Colonnes d'années réordonnées CROISSANTES (noms produits par
  # pivot_wider = chaînes — comme tableau_consommation_annuelle).
  colonnes_annees <- setdiff(names(conso_id_annee),
                             c("id_ventilation", "Total"))
  nums <- suppressWarnings(as.numeric(colonnes_annees))
  if (length(colonnes_annees) && !any(is.na(nums)))
    colonnes_annees <- colonnes_annees[order(nums)]

  donnees <- conso_id_annee |>
    full_join(
      config[, c("id_ventilation", "rubrique", "groupe"), drop = FALSE],
      by = "id_ventilation"
    ) |>
    mutate(across(where(is.numeric), ~ replace_na(.x, 0))) |>
    select(id_ventilation, all_of(colonnes_annees), Total,
           rubrique, groupe)

  lignes_groupees_ventilation(donnees) |>
    rename(`GROUPE / rubrique de ventilation` = label) |>
    select(`GROUPE / rubrique de ventilation`, type_ligne,
           all_of(colonnes_annees), Total)
}

# Graphe de la consommation par rubrique — port de
# plot_conso_ventilation (v1) : barres empilées, une facette par
# rubrique (ordonnées comme la configuration), deux groupes
# « prévisionnel » / « consommé » ; MÊMES NIVEAUX que la v1, couleurs
# v2 (echelle_conso — décision du 26/12/2026). ggplot STATIQUE
# (décision D5). `non_ventile` (si non NULL et non nul) ajoute la
# barre « Non ventilées » du prévisionnel.
plot_conso_ventilation <- function(conso, config, non_ventile) {
  if (is.null(conso))
    return(NULL)
  config <- config_avec_colonnes(config)

  conso_long <- conso |>
    select(-consomme) |>
    pivot_longer(
      cols = -c(annee, id_ventilation),
      names_to = "type", values_to = "montant"
    ) |>
    mutate(groupe = "consommé") |>
    filter(montant != 0)

  previ <- config |>
    mutate(montant = previsionnel, groupe = "prévisionnel",
           type = "prévisionnel") |>
    select(id_ventilation, montant, groupe, type)

  if (!is.null(non_ventile) && non_ventile != 0) {
    previ <- bind_rows(
      previ,
      tibble::tibble(
        id_ventilation = NA_character_, montant = non_ventile,
        groupe = "prévisionnel", type = "prévisionnel"
      )
    )
  }

  cfg <- config
  cfg$groupe <- as.character(cfg$groupe)
  conso_long <- bind_rows(conso_long, previ) |>
    left_join(
      cfg[, c("id_ventilation", "groupe", "rubrique"), drop = FALSE] |>
        rename(groupe_ventilation = groupe),
      by = "id_ventilation"
    ) |>
    arrange(groupe_ventilation, rubrique) |>
    replace_na(list(groupe_ventilation = "Non groupées",
                    rubrique = "Non ventilées"))

  # Ordre des facettes = ordre d'apparition (factor sur les niveaux
  # uniques — équivalent de forcats::fct_inorder sans la dépendance).
  conso_long$rubrique <- factor(conso_long$rubrique,
                                levels = unique(conso_long$rubrique))
  conso_long$groupe <- factor(conso_long$groupe,
                              levels = c("prévisionnel", "consommé"))
  conso_long$type <- factor(
    conso_long$type,
    levels = c("prévisionnel", "bloque", "reserve", "engage", "paye"),
    labels = c("prévisionnel", "bloqué", "réservé", "engagé (non payé)",
               "payé")
  )

  # Un bandeau par rubrique : texte global réduit si >= 10 facettes
  # (retours utilisateur du 26/12/2026 — cf. taille_base_ggplot).
  n_facettes <- nlevels(conso_long$rubrique)

  ggplot(conso_long) +
    aes(y = groupe, fill = type, weight = montant) +
    geom_bar(position = "stack") +
    facet_grid(rows = vars(rubrique), switch = "y", drop = FALSE,
               labeller = label_wrap_gen(22)) +
    labs(x = NULL, y = NULL, fill = NULL) +
    scale_fill_manual(values = echelle_conso, drop = FALSE) +
    scale_x_continuous(label = label_euro) +
    theme_gg_tbb(base_size = taille_base_ggplot(n_facettes)) +
    theme(
      # Grille claire sur l'axe des valeurs (x — barres HORIZONTALES)
      # SEULEMENT ; l'axe catégoriel (y) est éteint explicitement
      # (la grille mineure et les ticks sont déjà éteints par
      # theme_gg_tbb).
      # BANDEAUX DE FACETTES À GAUCHE : HORIZONTAUX (angle = 0 — hérité
      # de theme_gg_tbb) + WRAP des noms de rubriques à 22 caractères
      # (labeller label_wrap_gen — décision du 26/12/2026). Le défaut de
      # theme_minimal (angle 90°) ROGNAIL les noms longs ; le wrap les
      # rend lisibles sur 1–3 lignes sans élargir la colonne des
      # bandeaux (d'où la hauteur par facette portée à 75 px).
      panel.grid.major.y = element_blank(),
      panel.grid.major.x = element_line(colour = "grey90", linewidth = 0.4),
      strip.placement = "outside"
    )
}

# --- Export du fichier de ventilation (format figé) -------------

# Contenu du fichier exporté (PUR) : list(configuration, ventilation),
# colonnes du contrat dans l'ordre figé. Seules les affectations avec
# rubrique ou note sont exportées (divergence ASSUMÉE de la v1, qui
# écrivait une ligne par dépense y compris vides — round-trip
# équivalent : une dépense sans ligne = non ventilée, sans note). Les
# ORPHELINES sont conservées (décision E4.5 — le fichier reste complet
# pour les sessions suivantes).
construire_export_ventilation <- function(config, affectations) {
  cfg <- config_avec_colonnes(config) |>
    select(any_of(cols_feuille_configuration))
  cfg$previsionnel <- suppressWarnings(as.numeric(cfg$previsionnel))
  aff <- affectations %||% affectations_vide()
  keep <- (!is.na(aff$id_ventilation) &
             nzchar(trimws(as.character(aff$id_ventilation)))) |
    (!is.na(aff$notes) & nzchar(trimws(as.character(aff$notes))))
  aff <- aff[keep, , drop = FALSE] |>
    select(any_of(cols_feuille_ventilation))
  list(configuration = cfg, ventilation = aff)
}

# Écriture du fichier de ventilation (2 feuilles — contrat figé) aux
# formats d'export : Excel (writexl) ou ODS (readODS — une liste nommée
# = une feuille par élément, noms vérifiés). PAS de CSV : un fichier
# CSV ne porte qu'une feuille, le contrat en exige deux.
ecrire_ventilation <- function(liste, fichier, format) {
  conv <- function(x) {
    x <- as.data.frame(x)
    x[] <- lapply(x, function(col)
      if (is.factor(col)) as.character(col) else col)
    x
  }
  liste <- lapply(liste, conv)
  switch(
    format,
    xlsx = writexl::write_xlsx(liste, path = fichier),
    ods = readODS::write_ods(liste, path = fichier),
    stop("format d'export inconnu : ", format)
  )
}

# Nom du fichier exporté — nomenclature v1 (fichier « projet » et non
# export de tableau : pas de préfixe tbb_ ni de date, pour pouvoir
# remplacer son fichier d'origine à la ré-importation).
nom_export_ventilation <- function(projet, extension) {
  if (is.null(projet) || !nzchar(trimws(as.character(projet))))
    paste0("ventilation_budgetaire.", extension)
  else
    paste0("ventilation_budgetaire_", slug_projet(projet), ".", extension)
}

# --- Ventilation (E4) : auxiliaires UI ---------------------------
# Fonctions PURES (testables hors session) : ligne de filtres, table
# HTML de consommation, modales (formulaire rubrique, orphelines,
# confirmation) et bannière d'alerte des orphelines. Les constructeurs
# de pages (page_vent_*) vivent dans la zone UI ; les observateurs
# côté serveur. L'affectation DES dépenses se fait en place (cellules
# éditables — décision du 26/12/2026) : plus de modale d'affectation
# individuelle.

# Filtres de la page « Affectation des dépenses » — révision du
# 26/12/2026 : le filtre RUBRIQUE est supprimé (l'affectation se fait
# en place, cellule par cellule) et trois filtres sont ajoutés — CFI
# et eOTP (choix déduits du tableau intermédiaire `inter`, même
# mécanisme que filtres_depenses_ui) et SOURCE (MAP / SIFAC /
# Métadonnées — source_depense déduit du préfixe d'id). `dep` : table
# d'affectation COMPLÈTE (colonnes id_depense / annee / nature /
# description) ; `inter` : tableau intermédiaire (tbl_inter() — choix
# CFI / eOTP ; NULL = pas de ces filtres).
filtres_affectation_ui <- function(dep, inter = NULL) {
  if (is.null(dep) || !nrow(dep))
    return(NULL)
  sel <- function(id, libelle, choix) {
    # « __tous__ » DOIT faire partie des choix : sinon un select créé
    # avec selected = "__tous__" retombe sur la PREMIÈRE valeur (l'exercice
    # ou la nature les plus anciens) et filtre SILENCIEUSEMENT la table —
    # bug constaté en validation navigateur du 26/12/2026. Même garde-fou
    # que filtres_depenses_ui (page Dépenses).
    # Tester la VALEUR, pas names() (les LIBELLÉS — « Toutes », « Rub 1 »…) :
    # sinon l'option existante n'est pas détectée et le garde AJOUTE un
    # doublon (bug corrigé le 26/12/2026 — même correction que
    # filtres_depenses_ui, où statut / rubrique en étaient touchés).
    if (!("__tous__" %in% choix))
      choix <- c(setNames("__tous__", "Tous"), choix)
    tags$div(
      class = "filtre-item",
      tags$span(class = "filtre-label", libelle),
      selectInput(id, NULL, choix, selected = "__tous__",
                  selectize = FALSE)
    )
  }
  vals <- function(v) {
    v <- v[!is.na(v) & nzchar(trimws(as.character(v)))]
    v <- sort(unique(as.character(v)))
    setNames(v, v)
  }
  items <- list(
    sel("filtre_aff_annee", "Exercice", vals(dep$annee)),
    sel("filtre_aff_nature", "Nature", vals(dep$nature))
  )
  if (!is.null(inter) && nrow(inter)) {
    items[[length(items) + 1]] <-
      sel("filtre_aff_cfi", "CFI", vals(inter$cfi))
    items[[length(items) + 1]] <-
      sel("filtre_aff_eotp", "eOTP", vals(inter$eotp))
  }
  items[[length(items) + 1]] <- sel(
    "filtre_aff_source", "Source",
    vals(vapply(dep$id_depense, source_depense, character(1))))
  items[[length(items) + 1]] <- tags$div(
    class = "filtre-item",
    tags$span(class = "filtre-label", "Recherche"),
    textInput("filtre_aff_recherche", NULL, value = "",
              placeholder = "id ou description…", width = "220px")
  )
  tags$div(class = "filtres-depenses", items)
}

# Encadré de RAPPEL DE SAUVEGARDE de la ventilation (décision
# utilisateur du 26/12/2026) : présent sur les pages « Rubriques
# (configuration) » ET « Affectation des dépenses » une fois la
# ventilation constituée (fichier importé ou rubriques créées dans
# l'app). La ventilation vit en MÉMOIRE (règle absolue — aucune
# persistance serveur) : l'encadré rappelle d'exporter le fichier
# (deux boutons — XLSX / ODS ; PAS de CSV, le contrat impose deux
# feuilles). `suffixe` : suffixe des ids de sortie (une instance par
# page — « cfg » / « aff » ; les ids doivent être UNIQUES dans le DOM,
# les deux pages coexistent dans le DOM bslib). `locale` : saisie en
# mémoire en cours → style warning + texte adapté.
encadre_sauvegarde_ventilation_ui <- function(suffixe, locale = FALSE) {
  locale <- isTRUE(locale)
  texte <- if (locale)
    paste0("des modifications sont en MÉMOIRE — elles ne survivront pas ",
           "à la session. Exportez le fichier pour les conserver.")
  else
    paste0("la ventilation (rubriques et affectations) vit en MÉMOIRE ",
           "pour cette session uniquement. Exportez le fichier pour la ",
           "conserver et la ré-importer ultérieurement.")
  tags$div(
    class = paste0("encadre-sauvegarde-vent ",
                   if (locale) "alert alert-warning" else "alert alert-info"),
    tags$p(
      class = "mb-2",
      icon(if (locale) "triangle-exclamation" else "floppy-disk"),
      tags$strong("Sauvegarde de la ventilation : "),
      texte
    ),
    tags$div(
      class = "depenses-actions",
      # Icône « téléchargement » sur les deux boutons (décision
      # utilisateur du 26/12/2026). NB : l'icône « file-spreadsheet »
      # n'existe PAS dans FontAwesome (avertissement au démarrage) —
      # « download » existe et exprime l'action.
      downloadButton(paste0("vent_dl_xlsx_", suffixe), "XLSX",
                     icon = icon("download"), class = "btn-sm btn-primary"),
      downloadButton(paste0("vent_dl_ods_", suffixe), "ODS",
                     icon = icon("download"),
                     class = "btn-sm btn-primary")
    )
  )
}

# Bouton « Annuler » / « Fermer » COMPACT pour le pied des modales E4 :
# Bootstrap 5 exige data-bs-dismiss ; modalButton() n'accepte PAS d'argument
# class (il rend btn btn-default) — même pattern que le bouton de pied de
# la modale de détail d'une dépense (S10, modale-fermer-bas).
bouton_fermer_modale <- function(label = "Annuler") {
  tags$button(
    type = "button",
    class = "btn btn-sm btn-outline-secondary",
    "data-bs-dismiss" = "modal",
    label
  )
}

# Croix de fermeture du coin HAUT DROIT d'une modale (décision utilisateur
# du 26/12/2026 — TOUTES les modales de la v2 en portent une). Bootstrap
# natif (data-bs-dismiss) stylé par .modale-fermer-haut — ancrée sur
# .modal-content par la règle CSS :has() correspondante (sans elle,
# .modal-body — position: relative en Bootstrap 5 — la placerait SOUS le
# titre). NB : shiny::modalDialog (v1.16) ne rend AUCUN bouton de
# fermeture par défaut (il n'existe pas de paramètre closebutton) — cette
# croix est la seule. `onclick` : action JS facultative à la place de
# data-bs-dismiss (modale de confirmation d'écrasement : la croix vaut
# « Annuler » — nettoyage serveur de l'état en attente, cf.
# input$vent_ecraser_annuler).
croix_fermer_modale <- function(onclick = NULL) {
  if (is.null(onclick))
    tags$button(
      type = "button",
      class = "modale-fermer-haut",
      "data-bs-dismiss" = "modal",
      "aria-label" = "Fermer",
      icon("xmark")
    )
  else
    tags$button(
      type = "button",
      class = "modale-fermer-haut",
      "aria-label" = "Fermer",
      onclick = onclick,
      icon("xmark")
    )
}

# Champ « Prévisionnel » du formulaire rubrique (décision utilisateur du
# 26/12/2026) : champ TEXTE — le point OU la virgule décimale sont
# acceptés. Un <input type="number"> (numericInput) REFUSE la virgule
# dans certains navigateurs — « 150,50 » y devient « 15050 », corruption
# silencieuse ; l'analyse tolérante est côté serveur (lire_montant_saisi)
# et le formatage à DEUX décimales à la sortie du champ est fait par le
# script délégué du <head> (évènement focusout). L'unité « € » est
# affichée en suffixe Bootstrap (.input-group + .input-group-text).
# `prev` : valeur pré-remplie (numérique ou NULL) — formatée SANS
# arrondi (format scientifique désactivé, deux décimales minimales) : si
# l'utilisateur ne touche pas au champ, la valeur est conservée à
# l'identique. `libelle` : label construit par l'appelant (libelle_aide —
# bulle d'aide contextuelle incluse).
champ_previsionnel <- function(prev = NULL, libelle) {
  texte <- if (is.null(prev) || is.na(prev)) "" else
    format(prev, trim = TRUE, scientific = FALSE, nsmall = 2)
  champ <- textInput("vent_cfg_previsionnel", libelle, value = texte)
  # shiny::textInput v1.16 refuse les arguments supplémentaires (...
  # vérifiés vides) : inputmode « decimal » (claviers mobiles — pavé
  # numérique) est ajouté PAR POST-TRAITEMENT du tag, avec l'enveloppe
  # .input-group du suffixe « € » (le second enfant de textInput est
  # l'<input> lui-même).
  input_el <- champ$children[[2]]
  input_el$attribs$inputmode <- "decimal"
  champ$children[[2]] <- tags$div(
    class = "input-group",
    input_el,
    tags$span(class = "input-group-text", "€")
  )
  champ
}

# Modale « formulaire rubrique » (E4.1 — AJOUT ou ÉDITION ; refonte de
# présentation du 26/12/2026) : identifiant (OBLIGATOIRE, UNIQUE),
# rubrique (obligatoire), groupe, prévisionnel, notes. La validation
# BLOQUANTE est côté serveur (valider_rubrique — en cas d'échec :
# notification d'erreur, la modale reste ouverte). `ligne` : ligne
# courante (édition) ou NULL (ajout). `groupes` : groupes déjà existants
# (suggestions du champ Groupe — datalist HTML5, la saisie libre d'un
# NOUVEAU groupe reste possible). Vrais inputs Shiny (labels intégrés ;
# « (obligatoire) » dans le libellé).
# Présentation (décisions utilisateur du 26/12/2026) : icône folder ;
# croix de fermeture dans le coin haut droit (helper croix_fermer_modale) ;
# contenu enveloppé dans
# .modale-form-rubrique (largeur par défaut 500 px — comme les
# confirmations, les 680 px intermédiaires ont été supprimés ; labels
# semi-gras, texte
# à la taille des boutons btn-sm, présentation compacte) ; bulles d'aide
# contextuelles (aide_tip) sur l'identifiant, le groupe et le
# prévisionnel — textes inspirés de l'onglet « Instructions » de la v1 ;
# l'identifiant est transformé À LA VOLÉE en snake_case (minuscules, sans
# accents — script délégué dans le <head>, voir input#vent_cfg_id) ; les
# suggestions de groupe sont associées au champ par le script
# shown.bs.modal (datalist #vent_cfg_groupes_list). Le prévisionnel est
# un champ TEXTE (point OU virgule décimale, unité « € », deux décimales
# à la sortie — décision du 26/12/2026 ; voir champ_previsionnel et
# lire_montant_saisi).
modale_rubrique_ui <- function(ligne = NULL, groupes = character()) {
  val <- function(col, defaut = "") {
    if (is.null(ligne))
      return(defaut)
    v <- ligne[[col]]
    if (is.na(v)) "" else as.character(v)
  }
  prev <- if (is.null(ligne) || is.na(ligne$previsionnel)) NULL else
    as.numeric(ligne$previsionnel)
  # Croix de fermeture — coin HAUT DROIT (helper partagé — décision du
  # 26/12/2026 ; ancrée sur .modal-content par la règle CSS :has()).
  fermer_haut <- croix_fermer_modale()
  # Suggestions du champ Groupe : groupes existants, sans doublon ni
  # valeur vide (datalist — la saisie libre reste possible).
  grp <- unique(trimws(as.character(groupes %||% character())))
  grp <- grp[!is.na(grp) & nzchar(grp)]
  suggestions <- if (length(grp))
    tags$datalist(id = "vent_cfg_groupes_list",
                  lapply(grp, function(g) tags$option(value = g)))
  libelle_aide <- function(texte, tip)
    tags$span(texte, tags$span(class = "aide-libelle", " "), aide_tip(tip))
  modalDialog(
    title = tags$span(
      icon("folder"),
      if (is.null(ligne)) " Ajouter une rubrique" else " Modifier une rubrique"
    ),
    tags$div(
      class = "modale-form-rubrique",
      fermer_haut,
      textInput("vent_cfg_id",
                libelle_aide("Identifiant (obligatoire)",
                             paste0(
                               "Nom de code de la rubrique de ventilation — ",
                               "obligatoire et UNIQUE (c'est la clé utilisée ",
                               "dans le fichier exporté et pour les ",
                               "jointures). Privilégiez un nom court : la ",
                               "saisie est convertie automatiquement en ",
                               "minuscules, sans accents (snake_case). Un ",
                               "renommage réaffecte automatiquement les ",
                               "dépenses déjà associées à cette rubrique.")),
                value = val("id_ventilation")),
      textInput("vent_cfg_rubrique", "Rubrique (obligatoire)",
                value = val("rubrique")),
      textInput("vent_cfg_groupe",
                libelle_aide("Groupe",
                             paste0(
                               "Optionnel — permet de regrouper plusieurs ",
                               "rubriques ensemble dans le tableau « ",
                               "Consommation par rubrique » (sous-totaux par ",
                               "groupe). Suggestions issues des groupes déjà ",
                               "existants ; la saisie d'un nouveau groupe ",
                               "reste possible.")),
                value = val("groupe")),
      champ_previsionnel(
        prev,
        libelle_aide("Prévisionnel",
                     paste0(
                       "Montant prévisionnel dédié à cette rubrique. Le ",
                       "décimal s'accepte avec un POINT ou une VIRGULE ",
                       "(1 500, 1500,50 ou 1500.50) ; le champ est ",
                       "formaté à deux décimales à la sortie. La somme ",
                       "des prévisionnels est comparée au budget ",
                       "(alerte « budget non ventilé » de cette page)."))),
      textInput("vent_cfg_notes", "Notes", value = val("notes")),
      suggestions
    ),
    footer = tags$div(
      bouton_fermer_modale("Annuler"),
      actionButton("vent_cfg_sauver", "Enregistrer",
                   icon = icon("check"), class = "btn btn-sm btn-primary")
    ),
    easyClose = TRUE
  )
}

# Modale de CONFIRMATION de la suppression d'une rubrique (décision
# utilisateur du 26/12/2026 — le bouton « Supprimer » PAR LIGNE demande
# confirmation). `ligne` : ligne courante (identifiant + rubrique) ;
# `n_aff` : nombre d'affectations pointant sur cet identifiant (le message
# explique la conséquence : les dépenses deviennent « non ventilées »,
# notes conservées).
modale_confirmation_suppression_rubrique_ui <- function(ligne, n_aff = 0L) {
  id <- trimws(as.character(ligne$id_ventilation %||% NA_character_))
  rub <- trimws(as.character(ligne$rubrique %||% NA_character_))
  libelle <- if (!is.na(id) && nzchar(id) &&
                 !is.na(rub) && nzchar(rub))
    paste0("[", id, "] ", rub)
  else if (!is.na(rub) && nzchar(rub)) rub
  else if (!is.na(id) && nzchar(id)) id
  else "cette ligne"
  modalDialog(
    title = tags$span(icon("triangle-exclamation"),
                      " Supprimer la rubrique"),
    # Croix de fermeture — coin HAUT DROIT (décision du 26/12/2026 :
    # toutes les modales en portent une ; fermer = Annuler).
    croix_fermer_modale(),
    tags$p(
      paste0("Supprimer la rubrique « ", libelle, " » ?")
    ),
    if (n_aff > 0)
      tags$p(
        class = "note-explicative",
        icon("circle-info"),
        paste0(
          n_aff, " affectation(s) pointent sur cette rubrique : les dépenses ",
          "concernées redeviendront « non ventilées » (leurs notes libres ",
          "sont CONSERVÉES).")
      ),
    footer = tags$div(
      bouton_fermer_modale("Annuler"),
      actionButton("vent_cfg_supp_confirmer", "Supprimer",
                   icon = icon("trash"), class = "btn btn-sm btn-danger")
    ),
    easyClose = TRUE
  )
}

# Modale de CONFIRMATION avant d'écraser une saisie en mémoire de la
# ventilation par le rechargement d'un fichier (hook
# avant_ajout_ventilation — décision utilisateur du 26/12/2026 : le
# comportement « le fichier remplace l'état » est conservé, mais le
# chargement est confirmé d'abord). `easyClose = FALSE` (défaut) : ni
# clic hors modale ni Échap — la décision est explicite (Annuler /
# Écraser et charger), sinon l'état « en attente » (fileInput encore
# renseigné, nothing chargé) serait ambigu.
modale_confirmation_ecrasement_vent_ui <- function(nom_fichier,
                                                   n_aff = 0L,
                                                   cfg_eccrasee = FALSE,
                                                   valide = TRUE) {
  modalDialog(
    title = tags$span(icon("triangle-exclamation"),
                      " Écraser la ventilation en mémoire ?"),
    # Croix de fermeture — coin HAUT DROIT. PAS de data-bs-dismiss : la
    # croix vaut « Annuler » — elle déclenche l'observateur serveur
    # (input$vent_ecraser_annuler) qui nettoie l'état en attente
    # (pending_ecrasement + remise à neuf du fileInput) avant de fermer
    # (removeModal) ; un simple data-bs-dismiss laisserait le fichier en
    # attente sans nettoyage.
    croix_fermer_modale(
      onclick = "Shiny.setInputValue('vent_ecraser_annuler', Math.random(), {priority: 'event'})"
    ),
    tags$p(
      "Des modifications de la ventilation ont été effectuées en ",
      "mémoire dans l'application (elles ne sont dans AUCUN fichier)."
    ),
    tags$p(
      paste0("Charger « ", nom_fichier, " » ré-initialisera la ",
             "ventilation depuis ce fichier :")
    ),
    tags$ul(
      class = "mb-2",
      if (n_aff > 0)
        tags$li(paste0(n_aff, " affectation(s) en mémoire seront ",
                       "écrasée(s).")),
      if (isTRUE(cfg_eccrasee))
        tags$li("la configuration (rubriques, prévisionnels) sera ",
                "écrasée."),
      if (!isTRUE(valide))
        tags$li(class = "text-danger",
                "ce fichier semble invalide : la ventilation en mémoire ",
                "sera VIDÉE (le fichier sera signalé à l'import).")
    ),
    footer = tags$div(
      actionButton("vent_ecraser_annuler", "Annuler",
                   icon = icon("xmark"),
                   class = "btn btn-sm btn-outline-secondary"),
      actionButton("vent_ecraser_confirmer", "Écraser et charger",
                   icon = icon("upload"), class = "btn btn-sm btn-danger")
    ),
    easyClose = FALSE
  )
}

# Modale d'affectation INDIVIDUELLE d'une dépense (E4.2) : SUPPRIMÉE le
# 26/12/2026 (révision — décision utilisateur) — remplacée par l'ÉDITION
# EN PLACE des cellules « Ventilation » / « Note » de la table
# (creer_cellule_edition_affectation / creer_cellule_edition_note +
# script délégué du <head> : un select / un textarea s'ouvre ancré sur
# la cellule cliquée). L'affectation par lot (sélection par cases +
# « Appliquer à la sélection ») est supprimée dans la même révision.

# Modale de CONSULTATION des affectations orphelines (E4.5) : id,
# rubrique, notes, raison. Lecture seule — la suppression passe par
# « Tout supprimer » (bannière, avec confirmation).
modale_orphelines_ui <- function(orph, config) {
  cfg <- normaliser_config_ventilation(config)
  rub <- cfg$rubrique[match(orph$id_ventilation, cfg$id_ventilation)]
  tbl <- tibble::tibble(
    id_depense = as.character(orph$id_depense),
    rubrique = ifelse(is.na(rub) | !nzchar(trimws(as.character(rub))),
                      "—", as.character(rub)),
    notes = ifelse(is.na(orph$notes), "", orph$notes),
    raison = orph$raison
  )
  modalDialog(
    title = tags$span(icon("triangle-exclamation"),
                      " Affectations orphelines"),
    # Croix de fermeture — coin HAUT DROIT (décision du 26/12/2026 ;
    # consultation : fermer = Fermer, pied de modale).
    croix_fermer_modale(),
    # Wrapper .modale-orphelines : la modale garde la largeur 90 vw (table)
    # — voir la règle CSS :has() correspondante.
    tags$div(
      class = "modale-orphelines",
      tags$p(
        class = "note-explicative",
        "Ces affectations référencent une dépense non retrouvée (fichier de ",
        "dépenses non chargé ?) ou une rubrique supprimée. ELLES NE SONT PAS ",
        "PERDUES : quand le fichier manquant est chargé, les affectations sont ",
        "rejouées automatiquement."
      ),
      table_modale(tbl)
    ),
    footer = bouton_fermer_modale("Fermer"),
    easyClose = TRUE
  )
}

# Modale de CONFIRMATION de la suppression des orphelines (E4.5 —
# suppression UNIQUEMENT par action explicite de l'utilisateur).
modale_confirmation_orphelines_ui <- function(n) {
  modalDialog(
    title = tags$span(icon("triangle-exclamation"),
                      " Supprimer les affectations orphelines"),
    # Croix de fermeture — coin HAUT DROIT (décision du 26/12/2026 ;
    # fermer = Annuler — la suppression exige le bouton de confirmation).
    croix_fermer_modale(),
    tags$p(
      paste0("Supprimer définitivement ", n,
             " affectation(s) orpheline(s) de l'état ?"),
      paste0(" Action immédiate et irréversible (le fichier source ",
             "n'est pas touché — le ré-importer les restaurerait).")
    ),
    footer = tags$div(
      bouton_fermer_modale("Annuler"),
      actionButton("vent_orph_confirmer", "Confirmer la suppression",
                   icon = icon("trash"), class = "btn btn-sm btn-danger")
    ),
    easyClose = TRUE
  )
}

# Bannière d'alerte des orphelines (page d'affectation — E4.5) : compte
# + boutons « Voir les lignes » et « Tout supprimer ». PAS
# d'actionButton (la bannière est recréée par renderUI — un actionButton
# se redéclencherait à chaque recréation ; cf. pièges AGENTS.md) :
# tags$button + Shiny.setInputValue (priorité « event », nonce
# Math.random() — même mécanisme que le bouton « Fermer » de
# « Premiers pas »).
alerte_orphelines_ui <- function(orph) {
  if (is.null(orph) || !nrow(orph))
    return(NULL)
  n <- nrow(orph)
  tags$div(
    class = "alert alert-warning",
    role = "alert",
    tags$p(
      icon("triangle-exclamation"),
      tags$strong(
        if (n > 1) paste0(n, " affectations orphelines")
        else "1 affectation orpheline"),
      " — dépense non retrouvée (fichier de dépenses non chargé ?) ou ",
      "rubrique supprimée. Elles sont CONSERVÉES dans l'état et seront ",
      "rejouées automatiquement quand le fichier manquant sera chargé."
    ),
    tags$div(
      tags$button(
        class = "btn btn-sm btn-outline-secondary mr-1",
        type = "button",
        onclick = paste0("Shiny.setInputValue('vent_orph_voir', ",
                         "Math.random(), {priority: 'event'});"),
        icon("eye"), tags$span(" Voir les lignes")
      ),
      tags$button(
        class = "btn btn-sm btn-outline-danger",
        type = "button",
        onclick = paste0("Shiny.setInputValue('vent_orph_tout_supprimer', ",
                         "Math.random(), {priority: 'event'});"),
        icon("trash"), tags$span(" Tout supprimer")
      )
    )
  )
}

# --- Thème Ceped (chrome uniquement) --------------------------
# Palette de marque (décisions D.5) : turquoise, pétrole, gris-teal,
# cramoisi, orange, tan, crème, charbon. Les couleurs des dépenses
# (palette Paul Tol « bright ») seront définies en E1 — source unique
# de vérité en R → variables CSS → légende partagée.
theme_tbb <- bs_theme(
  version      = 5,
  primary      = "#3b9e95", # turquoise Ceped
  secondary    = "#7f9ea5", # gris-teal
  success      = "#228833", # vert Paul Tol (payé — fin du processus)
  info         = "#4477AA", # bleu Paul Tol (engagé — point de départ)
  warning      = "#CCBB44", # jaune Paul Tol (réservé — en attente)
  danger       = "#B24C59", # rouge foncé (bloqué — problématique ; synchronisé
                            # sur couleurs_depenses$bloque)
  bg           = "#f9f7f3", # crème éclaircie (teinte à mi-chemin vers le
                            # blanc) — fond du CONTENU ; le crème d'origine
                            # (#f2eee7) est réservé au tiroir d'aide (CSS)
  fg           = "#3d3935", # charbon
  base_font    = "Open Sans",
  heading_font = "Open Sans"
)

# --- CSS personnalisé ------------------------------------------
# Complète le thème : polices (repli si variables bslib insuffisantes),
# badge confidentialité, accents Crimson Text, bouton du tiroir d'aide.
css_tbb <- "
/* Polices auto-hébergées (v2/www/fonts/fonts.css) — repli de la pile */
:root {
  --bs-font-sans-serif: 'Open Sans', system-ui, -apple-system, 'Segoe UI',
    Roboto, 'Helvetica Neue', Arial, sans-serif;
}
body, .navbar, .btn, .form-control, .form-select {
  font-family: var(--bs-font-sans-serif);
}
/* Accents éditoriaux : Crimson Text gras-italique (décisions D.5).
   Crimson (serif) a un x-height plus faible qu'Open Sans : à taille égale
   il paraît plus petit (sous-titre à 16 px = corps de texte, titres de
   cartes à 14.4 px). On fixe une taille explicite pour une hiérarchie
   lisible — vaut pour le sous-titre, les titres de cartes et le titre du
   tiroir d'aide. */
.accent-crimson {
  font-family: 'Crimson Text', Georgia, 'Times New Roman', serif;
  font-style: italic;
  font-weight: 700;
  font-size: 1.25rem;
}
/* Tuiles / boîtes de contenu : fond BLANC sur la page crème. Bootstrap
   aligne --bs-card-bg sur le fond du body (crème) → les cartes étaient
   invisibles à l'œil sur la page. Motif du site Ceped : tuiles blanches,
   crème réservé au fond de page (contraste). */
.card {
  --bs-card-bg: #ffffff;
}
/* En-têtes des tuiles des onglets : même palette que la carte
   « Premiers pas » de la page d'accueil (fond tan clair #ebe7e0, texte
   pétrole #003d4c, gras) — cohérence visuelle toutes pages (décision
   utilisateur du 26/12/2026). Portée au contenu des onglets
   (.tab-content) : la sidebar et le tiroir d'aide ne sont pas affectés.
   Les cartes qui ont déjà cette palette (« Premiers pas », cartes de la
   page Aide `.aide-carte`) sont inchangées (mêmes valeurs). */
.tab-content .card-header {
  background: #ebe7e0;
  font-weight: 600;
  color: #003d4c;
}
/* Marque (navbar) */
.marque-tbb { display: flex; align-items: center; gap: 0.55rem; }
.marque-logo { width: 2.1rem; height: 2.1rem; display: block; }
.marque-nom { font-weight: 600; font-size: 1.02rem; color: inherit;
  /* Nom de projet potentiellement long : troncature + infobulle (title) */
  max-width: 26rem; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
@media (max-width: 576px) { .marque-nom { display: none; } }
/* Centrage vertical de la marque : bslib enveloppe .navbar-brand dans un
   .navbar-header en « block », alors que les menus vivent dans un
   .navbar-collapse flex centré. La marque (inline) collait donc en haut du
   header, ~15 px au-dessus des menus. On centre le header comme un flex
   (miroir de .navbar-collapse) pour aligner marque et menus. */
.navbar-header { display: flex; align-items: center; }
/* Badge confidentialité (sidebar) — règle absolue, visible (D.5).
   Bloc CLAIR (menthe pâle) + texte vert-teal foncé #2f5f5a : même identité
   que le bandeau .confid-app de la Synthèse (cadenas et <strong> héritent de
   la couleur du texte). Fond OPAQUE — la teinte semi-transparente d'origine
   resterait sombre sur le pétrole de la sidebar ; le bloc clair tranche au
   contraire fort avec le fond pétrole (contraste élevé, message lisible). */
.badge-confid {
  display: flex; align-items: flex-start; gap: 0.5rem;
  padding: 0.55rem 0.7rem; margin-bottom: 0.75rem;
  background: #e6eeea;
  border: 1px solid #a7d5cd;
  border-radius: 8px;
  font-size: 0.8rem; line-height: 1.35; color: #2f5f5a;
}
.badge-confid .bi, .badge-confid svg { flex: 0 0 auto; margin-top: 0.1rem; }
/* Encart confidentialité — rappel (règle absolue D.5). Utilisé (1) INTÉGRÉ
   à la tuile « Premiers pas » de la Synthèse (marges ajustées par la règle
   scoped .premiers-pas-carte .confid-app ci-dessous) et (2) en bandeau
   pleine largeur sur la page Aide. Pas de max-width : le bandeau Aide doit
   s'aligner sur les cartes en dessous (même conteneur). La limite de
   largeur de lisibilité ne concerne que la page d'accueil racine (classe
   distincte .confid dans index.html). */
.confid-app {
  display: flex; align-items: center; gap: 0.65rem;
  margin-bottom: 1.25rem; padding: 0.8rem 1.15rem;
  background: rgba(59, 158, 149, 0.10);
  border: 1px solid rgba(59, 158, 149, 0.38); border-radius: 10px;
  color: #2f5f5a; font-size: 0.92rem; line-height: 1.45;
}
/* Bouton « ? » du tiroir d'aide (navbar) */
.btn-tiroir {
  display: inline-flex; align-items: center; justify-content: center;
  width: 1.9rem; height: 1.9rem; border-radius: 50%;
  border: 1.5px solid currentColor; padding: 0;
  font-weight: 700; line-height: 1; text-decoration: none;
}
.btn-tiroir:hover { text-decoration: none; }
/* Lien « TBB v1 » (navbar sombre). PAS de classe Bootstrap
   « nav-link » : le plugin Tab de Bootstrap résout le href de chaque
   enfant .nav-link comme sélecteur de panneau au chargement — un href
   externe (« ../v1/ ») lève une erreur JS. Classe dédiée, aspect équivalent. */
.tbb-lien-nav {
  color: rgba(255, 255, 255, 0.78);
  text-decoration: none;
  padding: 0.5rem 0.75rem;
  font-size: 0.95rem;
  white-space: nowrap;
}
.tbb-lien-nav:hover, .tbb-lien-nav:focus { color: #fff; }
/* Lien « Rapport » (navbar — E5) : espacement icône file-pdf / texte. */
.rapport-nav-link i { margin-right: 0.35rem; }
/* Menu actif (nav_menu / nav_panel sélectionné) : BLANC pour le détacher
   de la marque (crème #f2eee7) et des menus inactifs (crème terni à 55 %).
   Hiérarchie en 3 niveaux dans la navbar pétrole : actif blanc > marque
   crème > inactifs crème ternis. Le filet de soulignement actif (border-
   bottom) vaut currentColor ⇒ il suit le texte et passe lui aussi au blanc. */
.navbar-nav .nav-link.active { color: #ffffff; }
/* Menus déroulants de la navbar (nav_menu) : THÈME CLAIR. Le contexte
   « navbar-inverse » (navbar pétrole sombre) redéfinit --bs-body-bg en
   gris foncé (#504C48) ; le dropdown, rendu DANS la navbar, en héritait
   (fond gris foncé + texte gris clair — illisible, constat utilisateur).
   On redéfinit les variables Bootstrap du dropdown en clair : fond blanc
   (tuiles), texte charbon, survol menthe pâle, élément actif teal de la
   marque (turquoise Ceped #3b9e95 — `primary` du thème) + blanc. Portée
   .navbar pour ne pas toucher d'autres dropdowns éventuels. */
.navbar .dropdown-menu {
  --bs-dropdown-bg: #ffffff;
  --bs-dropdown-color: #3d3935;
  --bs-dropdown-border-color: rgba(0, 61, 76, 0.14);
  --bs-dropdown-divider-bg: rgba(0, 61, 76, 0.12);
  --bs-dropdown-header-color: #6b6560;
  --bs-dropdown-link-color: #3d3935;
  --bs-dropdown-link-hover-bg: #e6f2f1;
  --bs-dropdown-link-hover-color: #003d4c;
  /* Sélection : teal de la marque plutôt que pétrole — plus clair
     (décision utilisateur du 26/12/2026). Texte blanc, comme les
     boutons pleine couleur de l'app (btn-secondary sur gris-teal). */
  --bs-dropdown-link-active-bg: #3b9e95;
  --bs-dropdown-link-active-color: #ffffff;
  border-radius: 8px;
  box-shadow: 0 6px 24px rgba(0, 30, 40, 0.16);
  /* Au-dessus du bouton de repli de la sidebar : le toggle bslib
     (.collapse-toggle) porte z-index 1000 — identique au z-index par
     défaut des .dropdown-menu Bootstrap ; à z-index égal l'ordre du DOM
     décide et la sidebar (après la navbar) passait AU-DESSUS du menu
     ouvert (constat utilisateur, 26/12/2026). 1002 suffit à passer
     devant le toggle tout en restant sous le tiroir d'aide (offcanvas,
     ~1045) et les info-bulles (~1080). */
  z-index: 1002;
}
/* Items SANS coins arrondis — hover et sélection (décision utilisateur
   du 26/12/2026) */
.navbar .dropdown-item { border-radius: 0; }
/* Badges de statut d'import (sidebar) — statiques au socle, dynamiques en E1 */
.statut-import { font-size: 0.78rem; color: #6b6560; margin: -0.4rem 0 0.7rem; }
/* Défilement du contenu (fillable = TRUE). page_navbar replie le
   conteneur des pages (.tab-content, min-height: 0) à la hauteur
   disponible : le contenu doit défiler dans SON propre conteneur,
   sinon il déborde de .main (constaté : les tuiles « Composantes de
   la dépense » débordaient). .main, qui ne scrolle plus rien, est
   masqué (sinon une scrollbar secondaire parasite).
   NB : le pied de page a été SUPPRIMÉ (décision onboarding O3 — la
   mention logiciel/GitHub est reportée dans l'onglet « Aide ») ; ces
   règles de défilement ne dépendent plus de lui.
   padding-right : détache le contenu de l'ascenseur vertical (celui-ci
   colle au contenu — constat utilisateur) ; la barre reste à droite du
   conteneur, le contenu gagne une marge à droite. */
.bslib-page-main > .tab-content {
  overflow-y: auto;
  padding-right: 1.5rem;
}
.bslib-page-fill .main { overflow: hidden; }
/* ── Sidebar gauche : fond pétrole, texte crème ──────────────────
   Objectif : trancher avec le contenu crème. Le crème sur pétrole donne
   10,2:1 (AAA). Libellés, statuts, séparateurs et champs sont réadaptés
   en crème ; les champs de fichier deviennent sombres. */
.bslib-sidebar-layout aside.sidebar {
  background-color: #003d4c;
  color: #f2eee7; /* crème : couleur de texte par défaut */
}
/* Titres de section de la sidebar (onboarding) : INTERTITRES en capitales
   avec icône (0.95 rem), TAN CLAIR sur
   pétrole (~6:1 — même convention que .sidebar .aide-tip). Distinguent les
   GROUPES (Fichiers de données, Options) des titres de section numérotés
   (crème). */
.sidebar-section-titre {
  display: flex;
  align-items: center;
  gap: 0.4rem;
  margin: 0.1rem 0 0.3rem;
  font-size: 0.95rem;
  font-weight: 700;
  text-transform: uppercase;
  letter-spacing: 0.06em;
  color: #c9b3a1;
}
/* Jonction navbar ↔ sidebar : la navbar (hauteur non entière, ~59,6px)
   laisse un fin liseré crème du body transparaître au-dessus de la
   sidebar. On remonte le conteneur grid de 1px pour que le pétrole de
   la sidebar recouvre ce gap et se fonde visuellement avec la topnav. */
.bslib-sidebar-layout {
  margin-top: -1px;
}
.sidebar .control-label,
.sidebar .form-check-label {
  color: #f2eee7;
}
.sidebar .statut-import {
  color: rgba(242, 238, 231, 0.72);
  /* Compaction (décision du 26/12/2026) : marge basse réduite. */
  margin: -0.25rem 0 0.35rem;
}
.sidebar hr {
  border-top-color: rgba(242, 238, 231, 0.18);
  opacity: 1;
}
/* Champ de fichier : « Browse... » en fantôme clair + affichage du nom
   de fichier sombre (texte crème) — cohérent avec le fond pétrole. */
.sidebar .btn-file {
  background: rgba(242, 238, 231, 0.14);
  border: 1px solid rgba(242, 238, 231, 0.40);
  color: #f2eee7;
}
.sidebar .btn-file:hover,
.sidebar .btn-file:focus {
  background: rgba(242, 238, 231, 0.24);
  color: #ffffff;
}
.sidebar .input-group .form-control {
  background: rgba(242, 238, 231, 0.06);
  border: 1px solid rgba(242, 238, 231, 0.25);
  color: #f2eee7;
}
.sidebar .input-group .form-control::placeholder {
  color: rgba(242, 238, 231, 0.50);
}
/* Champs de fichier COMPACTS (sidebar) : padding + taille de police
   réduits (équivalent Bootstrap « sm » : police 0.875rem, padding
   0.25rem 0.5rem) pour densifier la colonne d'import. Le bouton
   « Charger / + Ajouter » (span.btn-file, au padding par défaut très
   large) et le champ de nom de fichier (input.form-control) partagent
   la même hauteur compacte (l'input-group les aligne). Spécificité
   relevée (.sidebar .input-group ...) pour primer le padding par défaut
   du bouton. */
.sidebar .input-group .btn-file,
.sidebar .input-group .form-control {
  padding: 0.25rem 0.5rem;
  font-size: 0.875rem;
  line-height: 1.5;
}
/* Boutons d'export (désactivés au socle) : fantômes clairs */
.sidebar .btn-secondary {
  background: rgba(242, 238, 231, 0.10);
  border-color: rgba(242, 238, 231, 0.30);
  color: #f2eee7;
}
.sidebar .btn-secondary:disabled {
  background: rgba(242, 238, 231, 0.05);
  border-color: rgba(242, 238, 231, 0.15);
  color: rgba(242, 238, 231, 0.55);
}
/* (Le badge .badge-confid — bloc menthe clair + texte #2f5f5a — est défini
   dans la règle de base plus haut ; il est réservé à la sidebar, aucun
   override n'est nécessaire.) */
/* Flèche replier/déplier la sidebar (bslib) : crème sur pétrole.
   Spécificité relevée (bslib coloure sinon le toggle en gris foncé,
   quasi invisible sur pétrole) ; le SVG porte fill:currentColor ⇒ il
   suit la couleur du bouton. */
.bslib-sidebar-layout button.collapse-toggle {
  color: #f2eee7;
}
/* ── Sidebar compacte (décision utilisateur du 26/12/2026) ──────
   La colonne d'import déborde beaucoup (défilement important). On
   resserre l'ESPACEMENT vertical sans toucher aux tailles de police ni
   aux champs (déjà compacts) :
   - padding du contenu : bslib définit --_padding (latéral/bas,
     1,5 rem via --bslib-sidebar-padding) et --_padding-icon (haut,
     3 rem — espace réservé au bouton replier). On réduit le padding
     latéral/bas via la variable documentée, et on survcharge
     padding-top + gap avec une spécificité SUPÉRIEURE (aside.sidebar,
     0-3-1) pour primer la règle bslib « .bslib-sidebar-layout>.sidebar
     >.sidebar-content » (0-3-0) indépendamment de l'ordre de
     chargement. Le gap de flex (1 rem par enfant) est le plus gros
     poste : ~15 enfants → ~224 px. Le bouton repli (haut DROITE,
     ~32 px) n'entre pas en collision avec les titres (gauche).
   - marges des <hr>, sections, micro-textes et statuts : voir les
     règles ciblées plus bas / éditées en place. */
.bslib-sidebar-layout {
  --bslib-sidebar-padding: 1rem;
}
.bslib-sidebar-layout > aside.sidebar > .sidebar-content {
  gap: 0.5rem;
  padding-top: 1rem;
}
.sidebar hr {
  margin-top: 0.6rem;
  margin-bottom: 0.6rem;
}
/* ── Tiroir d'aide : accents tan (#a98d76) ───────────────────────
   Identité « aide » réutilisable : bandeau d'en-tête tan, bouton « ? »
   tan, séparateurs tan. Le corps reste CLAIR (texte sombre lisible) —
   le tan plein + blanc ne ferait que ~3:1, insuffisant pour du petit
   texte ; le tan est donc un accent (bandeau, icônes, déclencheur). */
/* Fond du panneau : le crème d'origine (#f2eee7), conservé tel quel —
   le fond du CONTENU a été éclairci (#f9f7f3) mais le tiroir garde sa
   teinte plus marquée (il en héritait via --bs-body-bg, d'où le figeage). */
#tiroir_aide {
  background-color: #f2eee7;
}
#tiroir_aide .offcanvas-header {
  background: #a98d76;
  color: #ffffff;
  /* Bandeau aligné sur la navbar (~60px) : padding-y à 15px — le titre
     mesure 30px, donc 15+30+15 = 60px. Les 16px (1rem) de Bootstrap
     donnent 62px, le bandeau tan dépassait alors la navbar (~59,6px)
     de ~2px en bas. */
  padding-top: 15px;
  padding-bottom: 15px;
}
#tiroir_aide .offcanvas-title { color: #ffffff; }
#tiroir_aide .btn-close {
  filter: invert(1) grayscale(1) brightness(2);
}
#tiroir_aide hr {
  border-top-color: rgba(169, 141, 118, 0.45);
  opacity: 1;
}
/* Bouton « ? » (navbar pétrole) : pastille TAN pleine + « ? » blanc —
   bien visible sur le pétrole (le tan contour ne faisait que ~3,8:1) et
   cohérent avec le bandeau tan du tiroir d'aide. Blanc sur tan = 3,1:1,
   suffisant pour un glyphe (seuil 3:1 pour les éléments graphiques). */
.btn-tiroir {
  background: #a98d76;
  color: #ffffff;
  border-color: #a98d76;
}
.btn-tiroir:hover,
.btn-tiroir:focus {
  background: #8a7261; /* tan foncé au survol */
  color: #ffffff;
  border-color: #8a7261;
}
/* Tiroir d'aide (onboarding O4, restructuré au chantier H) : aide
   contextuelle CONCISE par page (renvois vers les ancres de l'onglet
   « Aide ») + glossaire MINIMAL (l'essentiel pour lire un tableau).
   Corps clair (crème #f2eee7) → texte sombre lisible ; tan en accent.
   Le titre du glossaire mini reprend .glossaire-groupe (capitales
   pétrole espacées — étiquette). */
#tiroir_aide .aide-contextuelle h6 {
  color: #003d4c;
  font-weight: 600;
  margin-top: 0.2rem;
}
#tiroir_aide .aide-contextuelle p,
#tiroir_aide .aide-contextuelle ul {
  font-size: 0.88rem;
  color: #44403b;
}
#tiroir_aide .aide-contextuelle ul { padding-left: 1.1rem; }
#tiroir_aide .aide-contextuelle li { margin-bottom: 0.3rem; }
#tiroir_aide .glossaire-groupe {
  margin: 0.9rem 0 0.3rem;
  font-size: 0.72rem;
  font-weight: 700;
  text-transform: uppercase;
  letter-spacing: 0.05em;
  color: #003d4c;
}
#tiroir_aide dl { margin-bottom: 0.5rem; }
#tiroir_aide dt {
  font-weight: 600;
  color: #003d4c;
  margin-top: 0.45rem;
  font-size: 0.9rem;
}
#tiroir_aide dd {
  margin-bottom: 0.15rem;
  margin-left: 0; /* pas d'indentation : gain de largeur dans 420 px */
  font-size: 0.85rem;
  color: #44403b;
}
/* ── Aide contextuelle de CHAMP : icône « ? » + tooltip ──────────
   Même accent TAN (#a98d76) que le bouton « ? » de la navbar et le
   bandeau du tiroir — une seule couleur « aide » dans toute l'app.
   Petite icône (circle-question) survolable/focalisable (tabindex)
   déclenchant une infobulle bslib::tooltip(). Sur pétrole comme sur
   fond clair, le tan reste lisible ; survol en tan foncé. */
.aide-tip {
  color: #a98d76;
  cursor: help;
  font-size: 0.85rem;
  margin-left: 0.3rem;
  display: inline-block;
  vertical-align: middle;
  line-height: 1;
}
.aide-tip:hover,
.aide-tip:focus {
  color: #8a7261;
}
.aide-tip svg {
  fill: currentColor;
  vertical-align: baseline;
}
/* La sidebar est fond SOMBRE (pétrole) : le tan #a98d76 n'y fait que
   ~3,8:1. On l'éclaircit en TAN CLAIR #c9b3a1 (~6:1) — l'identité
   « aide = tan » est préservée et le glyphe se distingue du texte crème
   de la sidebar. (Le blanc pur ≈ 10:1, mais il fondrait avec le texte.)
   Le tan d'origine (#a98d76) reste valable dans le contenu CLAIR. */
.sidebar .aide-tip {
  color: #c9b3a1;
}
.sidebar .aide-tip:hover,
.sidebar .aide-tip:focus {
  color: #e6d9cb; /* éclaircit au survol (fond sombre) */
}
/* Value boxes de la page Synthèse (E1.6) : grilles responsive — les tuiles
   se répartissent sur plusieurs colonnes selon la largeur disponible
   (auto-fit + minmax). Deux grilles : la ligne « Budget » (3 tuiles :
   budget total, disponible, consommation) puis les 4 composantes de la
   dépense (réservé, engagé, payé, bloqué — le disponible étant un solde,
   il vit dans la ligne Budget ; décision du 26/12/2026). */
.vb-grille-2 {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(240px, 1fr));
  gap: 0.75rem;
  margin: 0.5rem 0 1rem;
}
.vb-grille {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(160px, 1fr));
  gap: 0.75rem;
  margin: 0.5rem 0 1rem;
}
.vb-grille-2 .bslib-value-box,
.vb-grille .bslib-value-box {
  margin: 0; /* pas de marge propre : la grille gère l'espacement */
}
/* Icônes et valeurs des tuiles : bslib étire l'icône à 4rem (règle
   .bslib-value-box .value-box-showcase .fas — spécificité 0,3,0) et
   affiche les valeurs à ~2rem (elles se retournent dans les tuiles
   étroites). On borne les deux avec une spécificité supérieure
   (0,3,1) : icônes ~2rem (esprit valueBox de la v1), valeurs 1,5rem. */
.vb-grille-2 .bslib-value-box .value-box-showcase i,
.vb-grille .bslib-value-box .value-box-showcase i {
  font-size: 2rem;
}
.vb-grille-2 .bslib-value-box .value-box-value,
.vb-grille .bslib-value-box .value-box-value {
  font-size: 1.5rem;
}
/* Tuiles « value box » de la Synthèse (Budget + Composantes) : icône
   ALIGNÉE À GAUCHE (et non centrée en haut) et espacement vertical
   RÉDUIT entre l'icône et le texte (décision utilisateur du
   26/12/2026). Par défaut bslib centre l'icône (.value-box-showcase :
   flex column + align-items center, rangée de 64 px) et pousse
   titre/valeur en bas de leur zone (.value-box-area : justify-content
   end + padding haut 24 px) — d'où un grand espace vertical. On aligne
   à gauche, on resserre les marges et la pile (icône, titre, valeur)
   se compresse autour de son contenu. */
.vb-grille .bslib-value-box .value-box-grid,
.vb-grille-2 .bslib-value-box .value-box-grid {
  height: auto;
}
.vb-grille .bslib-value-box .value-box-showcase,
.vb-grille-2 .bslib-value-box .value-box-showcase {
  align-items: flex-start; /* icône à gauche (cross-axis d'une flex column) */
  height: auto;            /* rangée icône à sa hauteur (+ marge), plus 64 px */
  padding: 16px 16px 6px;  /* marge resserrée sous l'icône */
}
.vb-grille .bslib-value-box .value-box-area,
.vb-grille-2 .bslib-value-box .value-box-area {
  justify-content: flex-start; /* titre/valeur en HAUT de la zone (et non bas) */
  padding: 6px 16px 16px;      /* marge resserrée au-dessus du titre */
}
.titre-section-vb {
  margin: 1.25rem 0 0.25rem;
  font-size: 1.05rem;
  color: #3d3935;
}
/* Statuts d'import (sidebar) : neutre (attente), vert (OK). Le KO est
   illisible en cramoisi sur le pétrole de la sidebar — fond ROUGE CLAIR
   + texte rouge foncé (constaté : onboarding). */
.statut-import.statut-ok { color: #7ed99f; }
.statut-import.statut-ko {
  color: #7a0c1e;
  background: #f3d3d8;
  border-radius: 0.35rem;
  padding: 0.2rem 0.5rem;
  margin-top: 0.15rem;
}
/* Note « mode partiel » de la Synthèse (métadonnées absentes) : encart tan
   clair, accord avec l'identité « aide = tan » du tiroir. */
.note-import {
  display: flex;
  gap: 0.5rem;
  align-items: baseline;
  background: #ebe7e0;
  border-left: 3px solid #a98d76;
  padding: 0.6rem 0.9rem;
  border-radius: 0.25rem;
  font-size: 0.9rem;
  color: #3d3935;
  margin: 1rem 0;
}
.note-import .bi, .note-import svg { color: #a98d76; }
/* Panneau « Métadonnées » de la Synthèse (E1.6b) : carte infos générales
   (dl en paires label/valeur). La carte « Répartition budgétaire
   prévisionnelle » a été déplacée vers la page « Vue annuelle »
   (décision utilisateur du 26/12/2026). */
.meta-panel {
  display: grid;
  gap: 1rem;
  margin-top: 1rem;
}
.meta-dl {
  margin: 0;
}
.meta-ligne {
  display: flex;
  gap: 0.5rem;
  padding: 0.2rem 0;
  border-bottom: 1px solid #f0ede8;
}
.meta-ligne:last-child { border-bottom: none; }
.meta-ligne dt {
  font-weight: 600;
  min-width: 13rem;
  color: #3d3935;
  margin: 0;
}
.meta-ligne dd {
  margin: 0;
  flex: 1;
}
.meta-table { font-size: 0.9rem; margin-bottom: 0; }
.meta-table th, .meta-table td { text-align: right; }
.meta-table th:first-child, .meta-table td:first-child { text-align: left; }
/* ── Import par « chips » (E2) ───────────────────────────────────
   Puces de fichiers ajoutables/retraitables sur le pétrole de la
   sidebar : fond crème translucide, texte crème, statut ✔ vert clair /
   ✖ cramoisi clair (contraste sur fond sombre). Un fichier invalide
   n'exclut que lui-même du calcul (PLAN.md, assouplit C4). */
.chip-titre {
  color: #f2eee7;
  font-size: 0.95rem;
  margin: 0.15rem 0 0.25rem;
  display: flex;
  align-items: baseline;
  gap: 0.35rem;
}
.chips {
  display: flex;
  flex-wrap: wrap;
  gap: 0.4rem;
  margin: 0.3rem 0 0.4rem;
}
.chip {
  display: inline-flex;
  align-items: center;
  gap: 0.4rem;
  background: rgba(242, 238, 231, 0.12);
  border: 1px solid rgba(242, 238, 231, 0.35);
  border-radius: 1rem;
  padding: 0.15rem 0.3rem 0.15rem 0.6rem;
  font-size: 0.8rem;
  color: #f2eee7;
  max-width: 100%;
}
.chip-nom {
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
  max-width: 12rem;
}
.chip-statut { font-size: 0.85rem; flex: 0 0 auto; }
.chip-ok { color: #7ed99f; }    /* vert clair lisible sur pétrole */
.chip-ko { color: #ff9db0; }    /* cramoisi clair */
.chip-retirer {
  flex: 0 0 auto;
  background: transparent;
  border: none;
  color: rgba(242, 238, 231, 0.7);
  font-size: 1.05rem;
  line-height: 1;
  padding: 0 0.3rem;
  border-radius: 50%;
  cursor: pointer;
}
.chip-retirer:hover, .chip-retirer:focus {
  color: #ff9db0;
  background: rgba(242, 238, 231, 0.15);
}
.chip-vide {
  font-size: 0.78rem;
  color: rgba(242, 238, 231, 0.55);
  margin: 0.15rem 0 0.4rem;
}
/* Sections d'import numérotées (onboarding) : pastille de rang dans le
   titre + micro-texte discret sous le titre. Marge basse resserrée
   (compaction — décision du 26/12/2026). */
.section-import { margin-bottom: 0.45rem; }
.chip-num {
  flex: 0 0 auto;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 1.25rem;
  height: 1.25rem;
  border-radius: 50%;
  background: rgba(242, 238, 231, 0.18);
  border: 1px solid rgba(242, 238, 231, 0.45);
  font-size: 0.72rem;
  font-weight: 600;
}
.chip-texte {
  font-size: 0.75rem;
  color: rgba(242, 238, 231, 0.65);
  margin: -0.15rem 0 0.25rem;
}
/* Liste des erreurs par fichier invalide (sous les puces) : fond rouge
   clair, texte rouge foncé — lisible sur le pétrole de la sidebar. */
.chips-erreurs {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
  margin: 0.3rem 0 0.5rem;
}
.chip-erreur {
  display: flex;
  gap: 0.4rem;
  align-items: baseline;
  background: #f3d3d8;
  color: #7a0c1e;
  border-radius: 0.35rem;
  padding: 0.25rem 0.5rem;
  font-size: 0.75rem;
  line-height: 1.3;
}
.chip-erreur-symbole { flex: 0 0 auto; }
.chip-erreur-nom { font-weight: 600; overflow-wrap: anywhere; }
.chip-erreur-msg { flex: 1 1 auto; }
/* Carte « Premiers pas » (onboarding) : checklist ordonnée, accent tan
   (identité « aide ») ; pastille numérotée tant que l'étape est en
   attente, verte ✔ une fois le fichier chargé. */
.premiers-pas-carte { border-left: 3px solid #a98d76; }
.premiers-pas-carte .card-header {
  background: #ebe7e0;
  font-weight: 600;
  color: #003d4c;
}
/* En-tête de la carte « Premiers pas » : titre à gauche, bouton « Fermer »
   à droite (flex). Bouton fantôme discret (onboarding — fermeture manuelle). */
.premiers-pas-entete {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 0.5rem;
  width: 100%;
}
.premiers-pas-fermer {
  color: #6b6560;
  border: 1px solid transparent;
  background: transparent;
  font-size: 0.78rem;
  padding: 0.1rem 0.5rem;
  line-height: 1.4;
}
.premiers-pas-fermer:hover,
.premiers-pas-fermer:focus {
  color: #003d4c;
  background: rgba(0, 61, 76, 0.08);
  border-color: rgba(0, 61, 76, 0.15);
}
.premiers-pas-intro {
  font-size: 0.9rem;
  color: #5a544d;
  margin-bottom: 0.5rem;
}
.premiers-pas-liste {
  list-style: none;
  padding-left: 0;
  margin-bottom: 0.5rem;
}
.premiers-pas-liste li {
  display: flex;
  gap: 0.55rem;
  align-items: baseline;
  padding: 0.35rem 0;
  border-bottom: 1px dashed rgba(0, 61, 76, 0.12);
}
.premiers-pas-liste li:last-child { border-bottom: none; }
.etape-statut {
  flex: 0 0 auto;
  align-self: center;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 1.4rem;
  height: 1.4rem;
  border-radius: 50%;
  border: 1px solid rgba(0, 61, 76, 0.35);
  font-size: 0.75rem;
  font-weight: 600;
  color: #003d4c;
}
.etape-faite .etape-statut {
  background: #228833;
  border-color: #228833;
  color: #ffffff;
}
.etape-texte { color: #5a544d; }
.premiers-pas-aide {
  font-size: 0.8rem;
  color: #9a938c;
  margin-top: 0.5rem;
  margin-bottom: 0;
}
/* Note explicative au-dessus d'un tableau (« Consommation par exercice,
   CFI et eOTP » — décision du 26/12/2026) : MÊME style que le « Besoin
   d'aide ? » de la tuile « Premiers pas » (petit texte gris + icône
   info héritée) — classe dédiée pour ne pas dépendre du nommage
   « premiers pas ». */
.note-explicative {
  font-size: 0.8rem;
  color: #9a938c;
  margin: 0.5rem 0;
}
/* Lien vers l'onglet « Aide » (référence dans la tuile Premiers pas) :
   pétrole souligné, hover menthe — contraste AA sur fond carte clair. */
.premiers-pas-aide a.lien-onglet-aide {
  color: #003d4c;
  font-weight: 600;
  text-decoration: underline;
}
.premiers-pas-aide a.lien-onglet-aide:hover { color: #2b9e95; }
/* Encart confidentialité INTEGRÉ à la tuile Premiers pas (ex-bannière
   pleine largeur de la Synthèse) : marges/taille/padding ajustés au
   contexte carte (la règle .confid-app générique reste pour la page Aide). */
.premiers-pas-carte .confid-app {
  margin: 0.6rem 0;
  padding: 0.65rem 0.9rem;
  font-size: 0.85rem;
}
/* Page « Aide » (référence globale — onboarding O3) : cartes empilées,
   listes de colonnes compactes, tableau des feuilles métadonnées. */
.page-aide { max-width: 56rem; }
.aide-carte { margin-bottom: 1rem; border-left: 3px solid #a98d76; }
.aide-carte .card-header {
  background: #ebe7e0;
  font-weight: 600;
  color: #003d4c;
}
.aide-carte h6 {
  margin-top: 0.9rem;
  margin-bottom: 0.35rem;
  color: #003d4c;
  font-weight: 600;
}
.aide-telechargement { margin: 0.6rem 0; }
.aide-note {
  font-size: 0.85rem;
  color: #5a544d;
  background: #f2eee7;
  border-left: 3px solid #c9b3a1;
  padding: 0.4rem 0.7rem;
  border-radius: 0.3rem;
  margin: 0.6rem 0;
}
.aide-schema {
  margin: 1rem 0 0.3rem;
  overflow-x: auto;
}
.aide-schema svg {
  width: 100%;
  max-width: 860px;
  height: auto;
  display: block;
  margin: 0 auto;
}
.aide-tableau { font-size: 0.85rem; margin-top: 0.5rem; }
.aide-tableau code { color: #003d4c; }
.aide-optionnel { font-weight: 400; color: #9a938c; font-size: 0.85em; }
.liste-colonnes {
  font-size: 0.85rem;
  color: #5a544d;
  columns: 2;
  column-gap: 1.5rem;
  margin-bottom: 0.5rem;
  padding-left: 1.1rem;
}
.liste-colonnes li { margin-bottom: 0.15rem; break-inside: avoid; }
.aide-logiciel {
  margin-top: 1.5rem;
  padding-top: 0.8rem;
  border-top: 1px solid rgba(0, 61, 76, 0.12);
  font-size: 0.8rem;
  color: #9a938c;
}
.aide-logiciel a {
  color: #6b6560;
  text-decoration: none;
  border-bottom: 1px solid rgba(59, 158, 149, 0.45);
}
.aide-logiciel a:hover {
  color: #003d4c;
  border-bottom-color: #3b9e95;
}
/* ── Aide (chantier H — restructuration) : sections ANCRÉES de la page
   Aide (ids « aide-… »), sommaire, guide page par page, glossaire
   groupé, liens « pour en savoir plus » du tiroir.
   Le défilement se fait dans .tab-content (fillable = TRUE — cf. plus
   haut) : scroll-margin-top = petite marge pour détacher le titre du
   haut du conteneur. NB : guillemets SIMPLES dans le sélecteur
   d'attribut — le CSS vit dans une chaîne R délimitée par des guillemets
   doubles. */
[id^='aide-'] { scroll-margin-top: 0.75rem; }
.aide-intro { color: #5a544d; margin-top: 0.8rem; }
/* Sommaire (liste des sections ancrées) */
.aide-sommaire {
  background: #f2eee7;
  border-left: 3px solid #a98d76;
  border-radius: 0.3rem;
  padding: 0.7rem 1rem;
  margin: 1rem 0 1.4rem;
  font-size: 0.9rem;
}
.aide-sommaire .sommaire-titre {
  font-weight: 600;
  color: #003d4c;
  margin-bottom: 0.35rem;
}
.aide-sommaire ul {
  margin-bottom: 0;
  padding-left: 1.1rem;
  columns: 2;
  column-gap: 1.5rem;
}
.aide-sommaire li { margin-bottom: 0.15rem; break-inside: avoid; }
/* Sommaire : soulignement PAR border-bottom (pas text-decoration).
   Piège : les liens du sommaire portent AUSSI la classe
   .lien-aide-ancre (ajoutée par le helper lien_aide()) qui impose
   text-decoration: underline + gras — à spécificité égale (0,1,1),
   la règle a.lien-aide-ancre (plus loin dans la feuille) gagnait
   text-decoration : DOUBLE soulignement (underline + border-bottom).
   Parer avec le sélecteur compound .aide-sommaire
   a.lien-aide-ancre (0,2,1) qui l'emporte ; le gras est retiré
   (le titre « Sommaire » est déjà en 600 — hiérarchie titre/liens). */
.aide-sommaire a,
.aide-sommaire a.lien-aide-ancre {
  color: #003d4c;
  font-weight: 400;
  text-decoration: none;
  border-bottom: 1px solid rgba(59, 158, 149, 0.45);
}
.aide-sommaire a:hover,
.aide-sommaire a.lien-aide-ancre:hover {
  color: #2b9e95;
  border-bottom-color: #3b9e95;
}
/* Titre de section de niveau 1 de la page Aide (#aide-fichiers,
   #aide-pages, #aide-glossaire…) — les cartes gardent leur en-tête. */
.aide-titre-section {
  color: #003d4c;
  font-weight: 700;
  font-size: 1.25rem;
  margin: 1.6rem 0 0.7rem;
}
.aide-titre-section .fa { color: #a98d76; margin-right: 0.35rem; }
/* Guide page par page (#aide-pages) : les 6 pages DANS UNE tuile
   (carte), séparateurs <hr> entre elles — titre h3 pétrole + texte
   compact par page (absorbe le détail du tiroir — chantier H).
   L'espacement vertical est porté par les séparateurs (margin: 0 sur
   les blocs pour une symétrie au-dessus/en-dessous du hr). */
.aide-guide-page { margin: 0; }
.aide-guide-page h3 {
  color: #003d4c;
  font-weight: 600;
  font-size: 1.02rem;
  margin-bottom: 0.3rem;
}
.aide-guide-page h3 .fa { color: #a98d76; margin-right: 0.3rem; }
.aide-guide-page p, .aide-guide-page ul { font-size: 0.92rem; }
/* Séparateur entre deux pages de la tuile du guide (tan clair —
   palette de la page Aide). */
.aide-sep-guide {
  margin: 1.1rem 0;
  border-top: 1px solid #a98d76;
  opacity: 0.35;
}
/* Groupes du glossaire de l'onglet Aide (mêmes conventions que les
   intertitres du tiroir : capitales pétrole, lettrage). */
.aide-glossaire-groupe {
  color: #003d4c;
  font-weight: 600;
  font-size: 0.95rem;
  margin: 0.9rem 0 0.3rem;
  text-transform: uppercase;
  letter-spacing: 0.04em;
}
/* Glossaire en tuile — DEUX COLONNES (demande utilisateur du
   26/12/2026) : les 3 groupes coulent en colonnes de texte ; chaque
   groupe (titre + dl, dans un div wrapper) est ATOMIQUE — jamais
   scindé entre les colonnes. Le titre du 1er groupe : marge haute
   nulle (le padding de la tuile suffit). */
.aide-glossaire-colonnes { columns: 2; column-gap: 1.75rem; }
.aide-glossaire-colonnes > div { break-inside: avoid; }
.aide-glossaire-colonnes > div:first-child .aide-glossaire-groupe {
  margin-top: 0;
}
/* Liens d'ancre vers l'onglet Aide (tiroir « ? » et sommaire —
   chantier H) : même style que .lien-onglet-aide (Premiers pas). */
a.lien-aide-ancre {
  color: #003d4c;
  font-weight: 600;
  text-decoration: underline;
}
a.lien-aide-ancre:hover { color: #2b9e95; }
#tiroir_aide .aide-pied-liens { margin-top: 0.7rem; font-size: 0.85rem; }
/* Tableaux reactable : texte dense (décision utilisateur du 26/12/2026) —
   16 px par défaut (hérité du body) → 12 px pour les cellules, en-têtes
   et contrôles (recherche, pagination). Le CSS de reactable (chargé après
   ce bloc) impose « font-size: inherit » aux contrôles de formulaire
   (même spécificité, il gagne) : d'où le !important sur ceux-ci. */
.rt-table, .rt-td, .rt-th,
.rt-table thead th, .rt-table tbody td,
.rt-pagination-info, .rt-page-info, .rt-page-numbers, .rt-page-size,
.rt-no-data {
  font-size: 12px;
}
.rt-search, .rt-filter, .rt-page-button, .rt-page-jump,
.rt-page-size-select {
  font-size: 12px !important;
}
/* Page « Vue annuelle » : depuis la transposition
   des tableaux (natures en colonnes, décision utilisateur du 26/12/2026),
   il y a plus de place horizontalement → texte des tableaux remonté à
   14 px SUR CET ONGLET uniquement (les autres pages restent à 12 px).
   Spécificité supérieure aux règles 12 px ci-dessus (deux classes) ; le
   !important des contrôles de formulaire est conservé (reactable.css,
   chargé après ce bloc, impose « font-size: inherit »). */
.page-conso-annuelle .rt-table,
.page-conso-annuelle .rt-td,
.page-conso-annuelle .rt-th,
.page-conso-annuelle .rt-table thead th,
.page-conso-annuelle .rt-table tbody td,
.page-conso-annuelle .rt-pagination-info,
.page-conso-annuelle .rt-page-info,
.page-conso-annuelle .rt-page-numbers,
.page-conso-annuelle .rt-page-size,
.page-conso-annuelle .rt-no-data {
  font-size: 14px;
}
.page-conso-annuelle .rt-search,
.page-conso-annuelle .rt-filter,
.page-conso-annuelle .rt-page-button,
.page-conso-annuelle .rt-page-jump,
.page-conso-annuelle .rt-page-size-select {
  font-size: 14px !important;
}
/* Tag « statut » de la colonne Total du détail des dépenses (statut
   dépense, décision du 26/12/2026) : pill au fond de la couleur du
   statut (fond + couleur du texte en inline, cf. creer_cellule_statut),
   libellé du statut en info-bulle native (attribut title). Le gras
   vient de la colonne (colonnes_grasses) ; le fond s'imprime
   (print-color-adjust: exact, cf. imprimer_tableau). */
.badge-statut {
  display: inline-block;
  padding: 0.1rem 0.4rem;
  border-radius: 0.35rem;
  white-space: nowrap;
  cursor: default;
}
/* Descriptif de dépense avec info-bulle (colonnes masquées Nature /
   Identifiant / Notes exposées au survol — décision du 26/12/2026) :
   curseur « aide » pour signaler l'info-bulle. Utilisée par l'info-bulle
   AE/CP de la tuile « Consommation par exercice » (creer_cellule_survol_ae_cp). */
.description-survol {
  cursor: help;
}
/* Descriptif CLIQUABLE du détail des dépenses (décision du 26/12/2026 —
   remplace l'info-bulle au survol) : curseur « pointeur », teal de la
   marque au survol — PAS de souligné (décision utilisateur du
   26/12/2026 : le texte reste naturel, le clic est signalé par le
   curseur et la modale). Ouvre la modale de détail (modale_depense). */
.description-lien {
  color: inherit;
  text-decoration: none;
  cursor: pointer;
}
.description-lien:hover {
  color: #3b9e95;
}
/* Cellules ÉDITABLES EN PLACE de la table d'affectation (décision
   utilisateur du 26/12/2026 — remplacent la modale « Affecter ») : le
   span remplit la cellule (block), curseur pointeur, teal de la marque
   au survol — même langage visuel que .description-lien. Le contrôle
   d'édition (.edition-cellule — select / textarea) est ajouté à
   <body> et positionné en coordonnées de viewport par le JS
   (afficher, position: FIXED) : le contrôle s'ouvre À L'EMPLACEMENT
   de la cellule cliquée et ne se déplace PAS au défilement ; la table
   défile horizontalement dans .rt-table (overflow-x: auto), qui
   rognerait tout contrôle ancré dans la cellule près du bord droit.
   Ancrages (décisions utilisateur du 26/12/2026) : select de
   rubrique — coin HAUT GAUCHE du contrôle sur le coin haut gauche de
   la cellule ; note — sous le texte cliquable (bord droit aligné près
   du bord droit de la fenêtre). */
.cellule-edition {
  display: block;
  color: inherit;
  text-decoration: none;
  cursor: pointer;
}
.cellule-edition:hover {
  color: #3b9e95;
}
/* Cellule ouverte : marqueur de la cellule en cours d'édition (ajouté
   et retiré par afficher / fermer — le contrôle, lui, vit dans <body>).
   DEUX sélecteurs : reactable rend ses cellules en DIV .rt-td (PAS en
   <td> — constat de validation navigateur du 26/12/2026) ; le <td>
   couvre une table HTML classique. */
.rt-td.cellule-edition-ouverte,
td.cellule-edition-ouverte {
  position: relative;
  overflow: visible;
  z-index: 10;
}
/* Le contrôle est ajouté à <body> et positionné en coordonnées de
   VIEWPORT par le JS (afficher) — position: FIXED : le contrôle ne se
   déplace pas au défilement (ni table ni page) ; il se ferme au clic
   en dehors / Échap. Pas d'ancrage CSS (top / left calculés côté JS). */
.edition-cellule {
  position: fixed;
  z-index: 1060;
  min-width: 240px;
  max-width: 340px;
  padding: 4px;
  background: #fff;
  border-radius: 6px;
  box-shadow: 0 4px 14px rgba(0, 0, 0, 0.18);
}
.edition-cellule .form-select,
.edition-cellule .form-control {
  width: 100%;
}
/* En-tête du contrôle d'édition (décision utilisateur du
   26/12/2026) : rappel de l'identifiant de la dépense (le contrôle est
   FIXED — il ne suit pas la cellule au défilement — l'identifiant
   confirme la cible) + boutons croix (fermer sans enregistrer) /
   coche (enregistrer la note à la souris). */
.edition-entete {
  display: flex;
  align-items: center;
  gap: 8px;
  padding: 0 2px 4px;
  margin-bottom: 4px;
  border-bottom: 1px solid #e9ecef;
}
.edition-entete .edition-id {
  flex: 1 1 auto;
  min-width: 0;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
  font-size: 0.72rem;
  color: #6c757d;
}
/* Cible de clic ~28×24 px : l'icône seule (17×15 px) était trop petite
   — risque de viser la coche et de toucher la croix (fermer sans
   enregistrer), d'où un « enregistrement qui ne prend pas » constaté
   par l'utilisateur le 26/12/2026. */
.edition-entete .edition-btn {
  flex: 0 0 auto;
  border: 0;
  background: transparent;
  padding: 4px 7px;
  border-radius: 4px;
  line-height: 1;
  font-size: 1rem;
  cursor: pointer;
  color: #6c757d;
}
.edition-entete .edition-btn:hover {
  color: #343a40;
  background: #f1f3f5;
}
.edition-entete .edition-btn-valider:hover {
  color: #3b9e95; /* teal de la marque (coche — enregistrer) */
}
/* Tuile « Consommation du budget » (onglet Synthèse) : font-size 14 px
   (demande utilisateur du 26/12/2026 — plus lisible que le défaut). */
#tuile_conso_budget .rt-td,
#tuile_conso_budget .rt-th {
  font-size: 14px;
}
/* Modale de détail d'une dépense (modale_depense) */
.modale-entete {
  margin-bottom: 12px;
}
.modale-entete h5 {
  display: inline;
  margin-right: 8px;
}
.modale-badge {
  display: inline-block;
  padding: 0.15rem 0.55rem;
  border-radius: 0.35rem;
  background-color: #003d4c; /* pétrole */
  color: #ffffff;
  font-size: 0.75rem;
  vertical-align: middle;
}
/* Titre de sous-section de la modale : MÊME style que les intertitres de
   la sidebar (.sidebar-section-titre — capitales, graisse, lettrage) mais
   en pétrole pour rester lisible sur fond clair (décision utilisateur du
   26/12/2026). */
.modale-titre-section {
  display: flex;
  align-items: center;
  gap: 0.4rem;
  margin: 14px 0 6px;
  font-size: 0.85rem;
  font-weight: 700;
  text-transform: uppercase;
  letter-spacing: 0.06em;
  color: #003d4c; /* pétrole */
}
/* Croix de fermeture — coin haut droit de la modale (helper
   croix_fermer_modale ; shiny's modalDialog ne rend AUCUN bouton de
   fermeture par défaut — v1.16, il n'existe pas de paramètre
   closebutton). Doit s'ancrer sur .modal-content (coin haut droit de la
   MODALE) — or .modal-body est également « position: relative » en
   Bootstrap 5 et, étant PLUS PROCHE, la capterait : la règle suivante
   neutralise le positioning du body quand il contient la croix, pour
   que celle-ci s'ancrât bien sur .modal-content. Sans elle, la croix
   serait rendue SOUS le titre (constat utilisateur du 26/12/2026). */
.modal-body:has(.modale-fermer-haut) {
  position: static;
}
.modale-fermer-haut {
  position: absolute;
  top: 10px;
  right: 12px;
  z-index: 1;
  padding: 4px 6px;
  border: 0;
  border-radius: 0.3rem;
  background: transparent;
  color: #6c757d;
  font-size: 1.05rem;
  line-height: 1;
  cursor: pointer;
}
.modale-fermer-haut:hover {
  color: #003d4c; /* pétrole */
  background-color: #f5f3ef;
}
/* Boutons PRIMAIRES (teal — la couleur « primary » du thème) : texte
   BLANC (décision utilisateur du 26/12/2026 — prolonge fg_blanc_force,
   qui réserve le blanc aux fonds teal saturés). Le thème génère
   --bs-btn-color depuis fg (charbon #3d3935) — illisible sur le teal.
   Le CSS de l'app est injecté APRÈS celui de bslib : à spécificité
   égale, c'est lui qui gagne (cf. piège :has() d'AGENTS.md). */
.btn-primary {
  --bs-btn-color: #ffffff;
  --bs-btn-hover-color: #ffffff;
  --bs-btn-active-color: #ffffff;
}
/* Première ligne de synthèse de la modale : Total (tag de statut),
   libellé du statut en clair, nature, année, ventilation — une seule
   ligne qui passe à la ligne si l'espace manque (flex-wrap). */
.modale-resume {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 6px 18px;
  margin: 8px 0 4px;
  font-size: 0.9rem;
}
.modale-champ-libelle {
  color: #6c665f;
  font-weight: 600;
}
.modale-statut {
  color: #6c665f;
}
/* Composantes de la dépense — mini-tuiles (rappel des tuiles « Composantes
   de la dépense » de la page Synthèse ; décision du 26/12/2026) : fond au
   fond PLEIN de la couleur de la composante, texte lisible (fg_lisible,
   couleur en inline dans modale_depense). Deux lignes (sans / avec
   simplification) avec légende quand la simplification a modifié des
   valeurs. */
.modale-composantes {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
  margin: 4px 0 10px;
}
.modale-tuile {
  flex: 1 1 130px;
  min-width: 115px;
  padding: 6px 10px;
  border-radius: 0.4rem;
}
.modale-tuile-titre {
  font-size: 0.68rem;
  font-weight: 700;
  text-transform: uppercase;
  letter-spacing: 0.04em;
  opacity: 0.9;
}
.modale-tuile-valeur {
  font-size: 0.95rem;
  font-weight: 700;
  white-space: nowrap;
}
.modale-tuile-legende {
  font-size: 0.75rem;
  font-weight: 600;
  color: #6c665f;
  margin: 6px 0 2px;
}
/* Auxiliaires bruts (AE/CP, + blocage/solde pour MAP) — UNE ligne compacte. */
.modale-aux {
  display: flex;
  flex-wrap: wrap;
  gap: 4px 18px;
  font-size: 0.9rem;
  margin-bottom: 8px;
}
/* Lignes brutes de la source — style COMPACT (police réduite, padding
   resserré ; décision utilisateur du 26/12/2026). */
.modale-brutes .modale-table {
  font-size: 0.78rem;
}
.modale-brutes .modale-table th,
.modale-brutes .modale-table td {
  padding: 2px 6px;
}
/* Surbrillance de la ligne survolée dans les tables de lignes brutes
   (décision utilisateur du 26/12/2026) : teal pâle de la marque. */
.modale-brutes .modale-table tbody tr:hover {
  background-color: #e8f3f2;
}
/* Filtres globaux du « Détail des dépenses » — ligne compacte (décision
   du 26/12/2026) : libellé minuscule au-dessus d'un select natif étroit. */
.filtres-depenses {
  display: flex;
  flex-wrap: wrap;
  align-items: flex-end;
  gap: 6px 12px;
  margin-bottom: 10px;
}
.filtres-depenses .filtre-item {
  display: flex;
  flex-direction: column;
  gap: 1px;
  margin-bottom: 0; /* annule la marge du .form-group shiny-input-container */
}
/* Conteneurs rendus par selectInput (bslib/shiny) : largeur contenue. */
.filtres-depenses .shiny-input-container {
  width: auto;
  margin-bottom: 0;
}
.filtres-depenses .filtre-label {
  font-size: 0.7rem;
  font-weight: 600;
  text-transform: uppercase;
  letter-spacing: 0.04em;
  color: #9a938c;
}
.filtres-depenses .form-select {
  font-size: 0.8rem;
  padding: 0.15rem 1.7rem 0.15rem 0.5rem;
  width: auto;
  max-width: 200px;
}
/* Boutons d'export / impression du « Détail des dépenses » — compacts
   (décision utilisateur du 26/12/2026). */
.depenses-actions {
  display: flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 6px;
  margin-bottom: 10px;
}
.depenses-actions .btn,
.depenses-actions .shiny-download-link {
  padding: 0.15rem 0.55rem;
  font-size: 0.8rem;
}
.depenses-actions strong {
  font-size: 0.8rem;
}
/* Sélecteur rendu dans une barre d'actions (.depenses-actions — ex. la
   rubrique du lot, page d'affectation E4) : largeur contenue, pas de
   marge de .form-group. */
.depenses-actions .shiny-input-container {
  width: auto;
  margin-bottom: 0;
}
.modale-table {
  width: 100%;
  border-collapse: collapse;
  margin-bottom: 12px;
  font-size: 0.9rem;
}
.modale-table th,
.modale-table td {
  padding: 4px 8px;
  border-bottom: 1px solid #e3e0da;
  text-align: left;
}
.modale-table th {
  background-color: #f5f3ef;
}
.modale-rouge {
  color: #B24C59; /* rouge danger — négatifs */
}
/* Largeurs des modales (décision utilisateur du 26/12/2026 — la règle
   « 90 vw » ne doit plus viser TOUTES les modales) :
   - modale de DÉTAIL (tables larges : lignes brutes MAP/SIFAC) et modale
     des ORPHELINES (table) : 90 % du viewport — comme avant ;
   - TOUTES les autres (formulaire RUBRIQUE, confirmations,
     affectation) : largeur Bootstrap par défaut (500 px). Révision du
     26/12/2026 : le formulaire rubrique adopte le MÊME max-width que la
     modale de confirmation de suppression (la largeur intermédiaire de
     680 px a été supprimée).
   :has() cible la .modal-dialog selon le contenu (navigateurs récents —
   le repli Bootstrap s'applique sinon). */
.modal-dialog:has(.modale-detail),
.modal-dialog:has(.modale-orphelines) {
  max-width: 90vw;
}
/* Formulaire rubrique (modale) — présentation COMPACTE (décision
   utilisateur du 26/12/2026) : texte à la taille des boutons (btn-sm —
   0.875 rem), labels en SEMI-GRAS, espacements resserrés entre champs. */
.modale-form-rubrique {
  font-size: 0.875rem;
}
.modale-form-rubrique .form-label,
.modale-form-rubrique .control-label {
  font-weight: 600;
  margin-bottom: 0.15rem;
}
.modale-form-rubrique .form-control {
  font-size: 0.875rem;
  padding: 0.3rem 0.55rem;
}
.modale-form-rubrique .shiny-input-container {
  margin-bottom: 0.55rem;
}
/* Inputs du formulaire RUBRIQUE en LARGEUR COMPLÈTE (décision
   utilisateur du 26/12/2026) : le CSS de shiny contraint les conteneurs
   d'input à 300 px par défaut
   (.shiny-input-container:not(.shiny-input-container-inline) — largeur
   mesurée en validation navigateur) ; on le surclasse (spécificité
   supérieure, quel que soit l'ordre des feuilles) pour que les champs
   remplissent la modale. */
.modale-form-rubrique .shiny-input-container:not(.shiny-input-container-inline) {
  width: 100%;
  max-width: 100%;
}
.modale-form-rubrique .form-group {
  margin-bottom: 0.55rem;
}
/* Boutons d'action PAR LIGNE (colonne Action de la table des rubriques —
   décision du 26/12/2026) : compacts, alignés, espacement régulier. */
.actions-ligne {
  display: inline-flex;
  gap: 4px;
  align-items: center;
}
.action-ligne-btn {
  --bs-btn-padding-y: 0.1rem;
  --bs-btn-padding-x: 0.35rem;
  --bs-btn-font-size: 0.75rem;
  line-height: 1.2;
}
/* Conteneur défilant des tables de la modale : une table plus large que
   la modale (nombreuses colonnes — lignes brutes MAP/SIFAC) défile
   horizontalement au lieu de déborder. overflow-x: auto suffit — la
   hauteur s'adapte au contenu (pas de défilement vertical ici). */
.modale-defile {
  overflow-x: auto;
  margin-bottom: 12px;
}
.modale-defile > .modale-table {
  margin-bottom: 0;
}
"

# --- Aide contextuelle de champ (tooltip) -----------------------
# Petite icône « ? » (accent tan #a98d76 — la couleur « aide », cf. bouton
# « ? » de la navbar et bandeau du tiroir) déclenchant une infobulle
# bslib::tooltip(). Déclencheur : survol / focus (tabindex="0").
# `onclick` + preventDefault : l'icône vit dans le <label> du switch — sans
# ça, un clic sur l'icône basculait le switch (activation par défaut du
# label) ; on annule pour que cliquer l'aide ne change rien. Le texte est
# une aide PROVISOIRE — à affiner en E1 (cf. note glossaire dans tiroir_aide).
aide_tip <- function(texte, placement = "top") {
  tooltip(
    trigger = tags$span(class = "aide-tip", tabindex = "0",
                        onclick = "event.preventDefault();",
                        icon("circle-question")),
    texte,
    placement = placement
  )
}

# --- Sidebar (repliable — bouton intégré par bslib) -------------
# Section d'import numérotée (onboarding) : titre + pastille de rang +
# infobulle + micro-texte, puis zone d'ajout / puces / statut (rendus
# produits par la fabrique creer_chips côté serveur). La numérotation
# suggère l'ordre de chargement : 1 métadonnées → 2 MAP → 3 SIFAC →
# 4 ventilation.
section_import <- function(n, id, titre, tip, texte) {
  tags$div(
    class = "section-import",
    tags$p(
      class = "chip-titre",
      tags$span(class = "chip-num", as.character(n)),
      titre,
      aide_tip(tip)
    ),
    tags$p(class = "chip-texte", texte),
    uiOutput(paste0(id, "_zone_ajout")),
    uiOutput(paste0(id, "_zone_chips")),
    uiOutput(paste0("statut_", id))
  )
}

# Titre de section de la sidebar (onboarding) : sur-titre en petites
# capitales avec icône, TAN CLAIR sur pétrole (#c9b3a1 — lisible sur fond
# sombre, cf. .sidebar .aide-tip). Regroupe les quatre sources de données
# et les options ; les icônes reprennent celles de la page Aide (`table`
# pour les fichiers, `sliders` pour les options) — cohérence visuelle
# entre la sidebar et la notice.
titre_section_sidebar <- function(icone, label) {
  tags$p(
    class = "sidebar-section-titre",
    icon(icone),
    tags$span(" ", label)
  )
}

sidebar_tbb <- sidebar(
  id = "sidebar",
  # Ouverte au chargement sur desktop, repliée sur mobile (sinon elle
  # couvre le contenu au démarrage — constat test navigateur, socle D.0).
  open = list(desktop = "open", mobile = "closed"),
  width = 340,
  # Titre de section : regroupe les quatre sources de données (icône
  # reprise de la page Aide — `table`).
  titre_section_sidebar("table", "Fichiers de données"),
  # Imports — en HAUT de la sidebar : les sélections de fichiers sont
  # immédiatement visibles. Quatre sources, un seul mécanisme (chips
  # harmonisés — onboarding) : bouton d'ajout, puces retirables avec
  # statut et erreurs par fichier. Métadonnées FACULTATIVES (v2 —
  # cf. PLAN.md, « Métadonnées facultatives ») : sans fichier, le
  # tableau de bord fonctionne en mode partiel (seules les dépenses
  # importées sont affichées).
  section_import(
    1, "metas", "Métadonnées",
    paste0(
      "Fichier du projet (nom, budget, répartition, personnel, autres ",
      "dépenses). Facultatif — sans lui, mode partiel (dépenses importées ",
      "seules). Détails : onglet Aide."
    ),
    "Un fichier unique."
  ),
  section_import(
    2, "map", "Dépenses MAP IRD",
    paste0(
      "Exports de dépenses MAP de l'IRD (un ou plusieurs fichiers ; un ",
      "fichier invalide est ignoré, les autres restent pris en compte). ",
      "Détails : onglet Aide."
    ),
    "Un ou plusieurs fichiers."
  ),
  section_import(
    3, "sifac", "Dépenses SIFAC",
    paste0(
      "Exports de flux SIFAC (un ou plusieurs fichiers ; un fichier ",
      "invalide est ignoré, les autres restent pris en compte). Détails : ",
      "onglet Aide."
    ),
    "Un ou plusieurs fichiers."
  ),
  section_import(
    4, "ventilation", "Ventilation budgétaire",
    paste0(
      "Affectation des dépenses aux rubriques — se définit dans ",
      "l'application (menu « Ventilation ») ; le fichier s'exporte puis se ",
      "réimporte d'une session à l'autre. Détails : onglet Aide."
    ),
    "Un fichier unique."
  ),
  tags$hr(),
  # Titre de section : regroupe les options d'affichage (icône reprise
  # de la page Aide — `sliders`).
  titre_section_sidebar("sliders", "Options"),
  # Options (mêmes identifiants que la v1 — E1). « Simplification des
  # dépenses » est actif par défaut ; le jargon « AE » est retiré du
  # libellé, remplacé par une icône d'aide (tooltip). L'id reste
  # `simplification_ae` pour la compatibilité avec la v1.
  input_switch(
    "simplification_ae",
    tags$span(
      "Simplification des dépenses",
      # Aide contextuelle (chantier H : infobulles COURTES conservées —
      # aide au point d'usage ; le détail vit dans l'onglet Aide,
      # #aide-options, et n'est pas répété dans le tiroir).
      aide_tip(paste0(
        "Évite les engagements négatifs liés aux exercices précédents : ",
        "simplifie la répartition engagé / payé / bloqué, sans modifier ",
        "le montant total de chaque dépense. Détails : onglet Aide."
      ))
    ),
    value = TRUE
  ),
  input_switch(
    "exclure_dep_nulles",
    tags$span(
      "Exclure les dépenses nulles",
      # Aide contextuelle (même mécanisme que « Simplification des
      # dépenses ») ; définition alignée sur la page Aide.
      aide_tip(paste0(
        "Masque les lignes dont toutes les composantes (réservé, engagé, ",
        "payé, bloqué) sont nulles (à un demi-centime près)."
      ))
    )
  ),
  tags$hr(),
  # Le rapport PDF global (E5 — Quarto/Typst) n'a PAS de bouton ici :
  # il vit dans la NAVBAR (item de droite — icône `file-pdf` + « Rapport »,
  # décision utilisateur du 26/12/2026, plus accessible que la sidebar
  # repliable ; voir output$export_pdf_zone). Le fichier de ventilation
  # s'exporte depuis la page « Affectation des dépenses » (menu
  # « Ventilation », décision E4).
  #
  # Confidentialité — règle absolue (D.5). Rappel placée EN BAS de la
  # sidebar (les imports étant en haut). C'est le rappel PERMANENT de la
  # Synthèse : l'encart .confid-app y est désormais INTEGRÉ à la tuile
  # « Premiers pas » (masquée une fois fermée / les 4 sources chargées),
  # ce badge sidebar reste lui visible en toutes circonstances.
  tags$hr(),
  tags$div(
    class = "badge-confid",
    icon("lock"),
    tags$span(
      tags$strong("Aucune donnée conservée sur le serveur."),
      " Fichiers traités dans votre session, supprimés à la fermeture."
    )
  )
)

# --- Tiroir d'aide (offcanvas droit) ----------------------------
# Le PANNEAU est placé hors du <nav> (via `header` de page_navbar) :
# Bootstrap traite tout `.offcanvas` descendant d'un `.navbar` comme le
# menu mobile de la navbar (règle `.navbar .offcanvas { position: static }`)
# — le tiroir serait alors affiché en ligne, à l'intérieur de la navbar
# (bug constaté et corrigé au socle D.0). Le déclencheur (« ? ») reste
# dans la navbar, câblé par data-bs-toggle / data-bs-target — mécanisme
# natif Bootstrap, identique à celui utilisé par l'argument `trigger`
# de bslib (voir ?bslib::offcanvas, exemple 2 : panneau id + trigger séparé).
# --- Aide contextuelle par page (tiroir « ? » — chantier H) -----------
# Le tiroir affiche une aide RENDERISEE SELON L'ONGLET ACTIF (suivi par JS
# dans input$onglet_actif — voir le script dans tags$head). GABARIT COMMUN
# (chantier H — restructuration de l'aide) : aide CONCISE propre à la page
# (intro 1–2 phrases + 3–4 puces) + renvois « Pour en savoir plus » vers
# les ANCRES de l'onglet « Aide » (helper JS tbb_aller_aide, cf.
# tags$head) — le détail pédagogique vit dans l'onglet Aide, jamais deux
# fois. Fonction PURE `aide_contextuelle_page(onglet, map_charge)` —
# testable hors session (stratégie E1). `map_charge` (logique) indique
# qu'au moins un fichier MAP valide est chargé : la note de simplification
# MAP de la page « Dépenses » n'est alors affichée.
# (L'ex-helper `aide_avenir` — notes « page à venir » des placeholders
# E1–E5 — a été supprimé : toutes les pages réelles sont implémentées.)

# Lien vers une ancre de l'onglet « Aide » (tiroir, sommaire, Premiers
# pas — chantier H) : bascule d'onglet + défilement via tbb_aller_aide().
# href="#" + preventDefault : le panneau cible peut être masqué — pas de
# saut de fragment (cf. pièges connus AGENTS.md).
lien_aide <- function(ancre, libelle) {
  tags$a(
    href = "#",
    class = "lien-aide-ancre",
    onclick = paste0(
      "event.preventDefault();",
      "tbb_aller_aide('", ancre, "');",
      "return false;"
    ),
    libelle
  )
}

# Pied d'aide contextuelle (tiroir) : ligne de renvois vers l'onglet
# « Aide », séparés par des puces — « Pour en savoir plus : … ».
renvois_aide <- function(...) {
  liens <- list(...)
  elements <- list()
  for (i in seq_along(liens)) {
    if (i > 1) elements <- c(elements, list(tags$span(" · ")))
    elements <- c(elements, list(liens[[i]]))
  }
  tags$p(
    class = "aide-pied-liens",
    icon("circle-info"),
    " Pour en savoir plus : ",
    elements
  )
}

aide_contextuelle_page <- function(onglet, map_charge = FALSE) {
  contenu <- switch(
    onglet %||% "",
    "Synthèse" = tags$div(
      tags$h6(icon("gauge-high"), " Page « Synthèse »"),
      tags$p(
        "Vue d'ensemble du budget du projet : tuiles (budget total, ",
        "disponible, consommation, composantes de la dépense), ",
        "consommation par nature de dépense et informations générales du ",
        "projet."
      ),
      tags$ul(
        tags$li(
          tags$strong("Pour commencer : "),
          "chargez vos fichiers dans la barre latérale — la carte ",
          "« Premiers pas » suit l'avancement de l'import."
        ),
        tags$li(
          tags$strong("Mode partiel : "),
          "sans fichier de métadonnées, seules les dépenses importées ",
          "(MAP/SIFAC) sont affichées — ni budget, ni prévisionnel."
        ),
        tags$li(
          tags$strong("Confidentialité : "),
          "vos fichiers sont traités dans votre session, puis supprimés à ",
          "la fermeture."
        )
      ),
      renvois_aide(
        lien_aide("aide-demarrage", "Premiers pas"),
        lien_aide("aide-glossaire", "Glossaire")
      )
    ),
    "Vue annuelle" = tags$div(
      tags$h6(icon("chart-simple"), " Page « Vue annuelle »"),
      tags$p(
        "Le prévisionnel face à la consommation, exercice par exercice : ",
        "un bandeau par année (barres horizontales), puis trois tableaux de ",
        "synthèse."
      ),
      tags$ul(
        tags$li(
          tags$strong("Prévisionnel : "),
          "issu de la feuille ", tags$code("repartition"),
          " des métadonnées ; sans dépense mais avec métadonnées, seul le ",
          "prévisionnel est affiché."
        ),
        tags$li(
          tags$strong("Avant simplification : "),
          "le tableau « Consommation par exercice, CFI et eOTP » n'applique ",
          "PAS la simplification des dépenses — les reports d'engagement y ",
          "restent visibles."
        ),
        tags$li(
          tags$strong("AE/CP : "),
          "survolez « Engagé (non payé) » pour afficher les valeurs brutes ",
          "des fichiers MAP/SIFAC."
        )
      ),
      renvois_aide(
        lien_aide("aide-page-vue-annuelle", "Guide de la page"),
        lien_aide("aide-glossaire", "Glossaire")
      )
    ),
    # Onglet « Dépenses » (ex-« Détail des dépenses », renommé le
    # 26/12/2026 — lien direct dans la navbar).
    "Dépenses" = tags$div(
      tags$h6(icon("euro-sign"), " Page « Dépenses »"),
      tags$p(
        "Toutes les dépenses du projet (métadonnées, MAP, SIFAC) : total, ",
        "composantes, statut de la dépense, filtres et exports."
      ),
      # La sémantique des composantes (réservé / engagé / payé / bloqué)
      # vit dans le glossaire de l'onglet Aide (#aide-glossaire — chantier
      # H) : le tiroir ne fait que renvoyer.
      tags$ul(
        tags$li(
          tags$strong("Détail par clic : "),
          "cliquez sur le descriptif d'une dépense — la modale affiche ",
          "montants et statut, auxiliaires MAP bruts, répartition par ",
          "compte et lignes brutes de la source."
        ),
        tags$li(
          tags$strong("Total coloré : "),
          "le tag du « Total » porte le statut de la dépense (libellé en ",
          "info-bulle)."
        ),
        tags$li(
          tags$strong("Exports : "),
          "CSV, Excel, ODS — la table complète (colonnes masquées ",
          "comprises) ; « Imprimer » n'imprime que le tableau."
        ),
        # Note de simplification MAP — affichée uniquement si des fichiers
        # MAP valides sont chargés (argument map_charge, évalué côté serveur).
        if (isTRUE(map_charge)) tags$li(
          tags$strong("Simplification MAP : "),
          "les dépenses multi-années de l'outil MAP de l'IRD sont regroupées ",
          "sur l'année d'engagement initial ; la modale de détail montre le ",
          "détail avant/après simplification."
        )
      ),
      renvois_aide(
        lien_aide("aide-page-depenses", "Guide de la page"),
        lien_aide("aide-glossaire", "Glossaire"),
        lien_aide("aide-personnel", "Dépenses de personnel")
      )
    ),
    "Rubriques (configuration)" = tags$div(
      tags$h6(icon("table"), " Page « Rubriques (configuration) »"),
      tags$p(
        "Définition des rubriques budgétaires de la ventilation : ",
        "identifiant (obligatoire et unique), groupe et prévisionnel."
      ),
      tags$ul(
        tags$li(
          tags$strong("Par ligne : "),
          "ajout, modification et suppression via les boutons de chaque ",
          "ligne ; la suppression est confirmée et les dépenses affectées ",
          "deviennent « non ventilées » (notes conservées)."
        ),
        tags$li(
          tags$strong("En mémoire : "),
          "les modifications ne vivent que dans votre session — exportez le ",
          "fichier de ventilation (encadré en début de page) pour les ",
          "conserver."
        ),
        tags$li(
          tags$strong("Alertes : "),
          "budget non ventilé, sur-ventilation, identifiants manquants ou ",
          "en doublon."
        )
      ),
      renvois_aide(lien_aide("aide-page-rubriques", "Guide de la page"))
    ),
    "Affectation des dépenses" = tags$div(
      tags$h6(icon("table-cells-large"), " Page « Affectation des dépenses »"),
      tags$p(
        "Affectation des dépenses aux rubriques, cellule par cellule — ",
        "édition en place du tableau (filtres : exercice, nature, CFI, eOTP, ",
        "source, recherche)."
      ),
      tags$ul(
        tags$li(
          tags$strong("En place : "),
          "cliquez sur une cellule « Ventilation » ou « Note » — le contrôle ",
          "s'ouvre à l'emplacement de la cellule ; Entrée ou clic en dehors ",
          "valide, Échap annule."
        ),
        tags$li(
          tags$strong("Orphelines : "),
          "les affectations qui pointent une dépense ou une rubrique ",
          "introuvable sont CONSERVÉES et rejouées quand le fichier manquant ",
          "est chargé."
        ),
        tags$li(
          tags$strong("Export : "),
          "l'état en mémoire s'exporte en Excel ou ODS (encadré en début de ",
          "page)."
        )
      ),
      renvois_aide(lien_aide("aide-page-affectation", "Guide de la page"))
    ),
    "Consommation par rubrique" = tags$div(
      tags$h6(icon("chart-pie"), " Page « Consommation par rubrique »"),
      tags$p(
        "La consommation de chaque rubrique face à son prévisionnel : ",
        "graphe (une facette par rubrique) puis deux tableaux — budget et ",
        "annuelle."
      ),
      tags$ul(
        tags$li(
          tags$strong("Groupes : "),
          "les rubriques sont regroupées par groupe (ligne de total), puis ",
          "« NON GROUPÉES » et « Non ventilées »."
        ),
        tags$li(
          tags$strong("Non ventilées : "),
          "dépenses sans affectation + prévisionnel non ventilé (budget des ",
          "métadonnées moins la somme des prévisionnels des rubriques)."
        ),
        tags$li(
          tags$strong("Options : "),
          "la simplification et l'exclusion des dépenses nulles s'appliquent ",
          "ici aussi."
        )
      ),
      renvois_aide(lien_aide("aide-page-conso-rubrique", "Guide de la page"))
    ),
    "Aide" = tags$div(
      tags$h6(icon("circle-info"), " Page « Aide »"),
      tags$p(
        "Vous êtes sur la référence complète du tableau de bord : ",
        "démarrage, formats des fichiers, guide page par page, glossaire, ",
        "dépenses de personnel et options. Le tiroir « ? » rappelle ",
        "l'essentiel de la page affichée."
      )
    ),
    # Onglet inconnu (ou pas encore détecté au démarrage) : aide neutre.
    tags$div(
      tags$h6(icon("circle-info"), " Aide contextuelle"),
      tags$p(
        "L'aide de la page affichée apparaît ici. Le glossaire (essentiel) ",
        "ci-dessous s'applique à tout le tableau de bord."
      )
    )
  )
  tags$div(class = "aide-contextuelle", contenu)
}

tiroir_aide <- offcanvas(
  title = tags$span(class = "accent-crimson", "Aide & glossaire"),
  id = "tiroir_aide",
  placement = "right",
  width = "420px",
  # Aide contextuelle : RENDERISEE selon l'onglet actif (input$onglet_actif,
  # suivi par JS — voir le script dans tags$head). Onboarding O4.
  uiOutput("aide_contextuelle"),
  tags$hr(),
  # Glossaire MINIMAL (chantier H) : le strict nécessaire pour lire un
  # tableau — le glossaire COMPLET (sources/fichiers, sigles, options) vit
  # dans l'onglet « Aide » (#aide-glossaire), auquel renvoie ce pied.
  # Avant le chantier H, le glossaire complet était répété ici, sur toutes
  # les pages (décision utilisateur du 26/12/2026).
  tags$h6(class = "glossaire-groupe", "Glossaire (essentiel)"),
  tags$dl(
    tags$dt("Total"),
    tags$dd("Somme de « Réservé » + « Engagé » + « Payé » + « Bloqué »."),
    tags$dt("Réservé"),
    tags$dd("Crédits réservés (p. ex. salaires ou frais de mission à régler)."),
    tags$dt("Engagé (non payé)"),
    tags$dd("Crédits engagés, pas encore payés (p. ex. commande non livrée)."),
    tags$dt("Payé"),
    tags$dd("Somme payée au fournisseur / bénéficiaire."),
    tags$dt("Bloqué"),
    tags$dd(paste0(
      "Fonds bloqués : non payés, mais plus engageables — à débloquer auprès ",
      "des services financiers."
    ))
  ),
  tags$p(
    class = "aide-pied-liens",
    lien_aide("aide-glossaire", "Glossaire complet & aide par page →")
  )
)

# Déclencheur « ? » — dans la navbar (nav_item), câblé au panneau via
# data-bs-toggle="offcanvas" + data-bs-target (cf. commentaire ci-dessus).
bouton_tiroir <- tags$button(
  class = "btn-tiroir btn-link",
  `data-bs-toggle` = "offcanvas",
  `data-bs-target` = "#tiroir_aide",
  `aria-controls` = "tiroir_aide",
  title = "Aide contextuelle",
  "aria-label" = "Ouvrir l'aide contextuelle",
  "?"
)

# --- Lien du dépôt (onglet « Aide ») ------------------------------
# Le pied de page a été SUPPRIMÉ (décision onboarding O3) : la mention
# logiciel/GitHub est reportée dans l'onglet « Aide » (page_aide).
repo_tbb <- "https://github.com/larmarange/tbb"

# --- Carte « Premiers pas » (onboarding, décision PLAN.md O2) --------
# Checklist ordonnée des 4 sources d'import avec statut VIVANT (✔ quand
# un fichier valide est chargé). Masquée une fois des dépenses importées
# (l'onboarding a fait son travail — option validée par l'utilisateur).
# Fonction PURE : `statuts` = vecteur logique nommé (métadonnées, map,
# sifac, ventilation) — testable hors session (stratégie E1).
premiers_pas_carte <- function(statuts) {
  etapes <- list(
    metas = list(
      titre = "Métadonnées",
      texte = "budget, personnel, autres dépenses — XLSX ou ODS."
    ),
    map = list(
      titre = "Dépenses MAP IRD",
      texte = "exports de dépenses MAP — un ou plusieurs fichiers."
    ),
    sifac = list(
      titre = "Dépenses SIFAC",
      texte = "exports de flux SIFAC — un ou plusieurs fichiers."
    ),
    ventilation = list(
      titre = "Ventilation budgétaire",
      texte = paste0(
        "affectation des dépenses aux rubriques — se définit dans ",
        "l'application (menu « Ventilation ») ; le fichier s'exporte ",
        "puis se réimporte d'une session à l'autre."
      )
    )
  )
  bslib::card(
    class = "premiers-pas-carte",
    bslib::card_header(
      tags$div(
        class = "premiers-pas-entete",
        tags$span(
          tags$span(class = "accent-crimson", icon("list-check")),
          " Premiers pas"
        ),
        # Fermeture manuelle (onboarding) : tag$button + Shiny.setInputValue
        # (PAS actionButton — la carte est recréée par renderUI, un
        # actionButton se redéclencherait ; cf. pièges connus AGENTS.md).
        tags$button(
          class = "btn btn-sm premiers-pas-fermer",
          type = "button",
          title = "Masquer la carte « Premiers pas »",
          onclick = paste0(
            "Shiny.setInputValue('premiers_pas_fermer', ",
            "Math.random(), {priority: 'event'});"
          ),
          icon("xmark"),
          tags$span(" Fermer")
        )
      )
    ),
    bslib::card_body(
      tags$p(
        class = "premiers-pas-intro",
        "Chargez vos fichiers dans la barre latérale — ",
        "le tableau de bord se met à jour au fil de l'import."
      ),
      tags$ul(
        class = "premiers-pas-liste",
        lapply(seq_along(etapes), function(i) {
          cle <- names(etapes)[i]
          e <- etapes[[cle]]
          ok <- isTRUE(statuts[[cle]])
          tags$li(
            class = if (ok) "etape-faite" else "etape-attente",
            tags$span(
              class = "etape-statut",
              if (ok) "✔" else as.character(i)
            ),
            tags$strong(e$titre),
            tags$span(class = "etape-texte", paste0(" — ", e$texte))
          )
        })
      ),
      # Rappel confidentialité INTEGRÉ à la tuile (D.5) — ex-bannière
      # pleine largeur de la page Synthèse. Le rappel PERMANENT reste le
      # badge .badge-confid de la sidebar (visible même tuile masquée).
      tags$div(
        class = "confid-app",
        icon("lock"),
        tags$span(
          tags$strong("Aucune donnée n'est conservée sur le serveur."),
          paste0(
            " Vos fichiers sont traités dans votre session, puis supprimés ",
            "à la fermeture — rien n'est enregistré (ni base de données, ",
            "ni cookie, ni journal)."
          )
        )
      ),
      # Référence à l'onglet « Aide » (lien cliquable) — chantier H :
      # même helper que les liens du tiroir (tbb_aller_aide : bascule
      # d'onglet par TITRE — les ids bslib étant aléatoires par session —
      # + défilement vers l'ancre #aide-demarrage). PAS d'actionButton
      # (carte recréée par renderUI — cf. pièges connus AGENTS.md).
      tags$p(
        class = "premiers-pas-aide",
        icon("circle-info"),
        " Besoin d'aide ? ",
        tags$a(
          href = "#",
          class = "lien-onglet-aide",
          onclick = paste0(
            "event.preventDefault();",
            "tbb_aller_aide('aide-demarrage');",
            "return false;"
          ),
          "Consulter l'onglet « Aide »"
        )
      )
    )
  )
}

# --- Page Synthèse (E1.6) ----------------------------------------
# Tableau de bord budgétaire : value boxes réactives (budget, consommation,
# 5 composantes) rendues par le serveur. Le rappel confidentialité (D.5)
# est INTEGRÉ à la tuile « Premiers pas » (plus de bannière pleine largeur
# en tête). Le graph de consommation annuelle et le panneau métadonnées
# s'ajouteront à la suite de E1.6.

# Value box de la page Synthèse : tuile bslib au fond de couleur passé en
# argument (pétrole pour « Budget total », teal de la marque pour
# « Disponible », couleurs Paul Tol des composantes — couleurs_depenses,
# TEINTE CLAIRE du feu tricolore pour « Consommation du budget » — cf.
# teinte_cellule) avec texte lisible (fg_lisible — noir ou blanc selon la
# luminance + fg_blanc_force).
# `valeur` est une chaîne déjà formatée (« — » si le montant est absent).
value_box_depense <- function(titre, valeur, icone, fond) {
  value_box(
    title = titre,
    value = valeur,
    theme = value_box_theme(bg = fond, fg = fg_lisible(fond)),
    showcase = icon(icone)
  )
}

# Couleur de la tuile « Consommation du budget » selon la proportion
# consommée — FEU TRICOLORI (jauge de severité, cf. couleurs_conso) :
# vert (< 50 %), moutarde (50 – < 85 %), rouge (85 – < 100 %), violet
# (>= 100 %) ; proportion inconnue (pas de budget) -> gris. Seuils
# repris de la v1 ; la sémantique (composantes de la dépense) est
# remplacée par la severité (décision utilisateur du 26/12/2026).
couleur_conso <- function(prop) {
  if (is.null(prop))
    return(couleurs_conso$inconnu)
  if (prop < 0.5)  return(couleurs_conso$ok)
  if (prop < 0.85) return(couleurs_conso$vigilance)
  if (prop < 1)    return(couleurs_conso$alerte)
  couleurs_conso$critique
}

# Valeur affichée de la tuile « Consommation du budget » : « — » si rien ;
# le montant seul si pas de budget (proportion inconnue) ; sinon
# « montant (proportion) » (logique de la v1).
valeur_box_conso <- function(consomme, prop) {
  consomme <- consomme %||% NA_real_
  if (is.null(prop)) {
    if (is.na(consomme)) return("—")
    return(label_euro(consomme))
  }
  paste0(label_euro(consomme), " (", label_pourcent(prop), ")")
}

# --- Tuile « Consommation du budget » (page Synthèse) -----------------
# Tableau agrégé par NATURE de dépense + une ligne « Total » (décision
# utilisateur du 26/12/2026). Colonnes : « Prévisionnel » (somme des
# montants de la feuille `repartition`), « Consommé » (somme des montants
# des dépenses), « Part consommée » (Consommé / Prévisionnel —
# pourcentage) et « Disponible » (Prévisionnel − Consommé). Montants
# NUMÉRIQUES (décision du 26/12/2026 — tri numérique) : formatage
# `colFormat` côté rendu (reactable_std), négatifs en rouge, « Part
# consommée » > 100 % en rouge + barre horizontale en fond
# (creer_style_part_consommee). Modes partiels : sans dépenses, Consommé
# = 0 (budget non entamé) ; sans prévisionnel (rep NULL), colonnes
# Prévisionnel / Part consommée / Disponible omises. Nature consommée
# sans prévisionnel : Prévisionnel = 0 (sémantique D9 — « leur
# prévisionnel est considéré comme nul », cf. alerte D9 de la Vue
# annuelle) et Part consommée = NA (« — » au rendu).
tableau_conso_budget <- function(dep, rep) {
  if (is.null(dep) && is.null(rep))
    return(NULL)

  # Consommé par nature (somme des montants — `dep` applique déjà les
  # options « exclure les dépenses nulles » / « simplification AE »).
  # Sans dépense mais avec prévisionnel : Consommé = 0 par nature.
  consomme_par_nature <- if (!is.null(dep)) {
    dep |>
      dplyr::group_by(nature) |>
      dplyr::summarise(Consommé = sum(montant, na.rm = TRUE),
                       .groups = "drop")
  } else {
    rep |>
      dplyr::group_by(type) |>
      dplyr::summarise(Consommé = 0, .groups = "drop") |>
      dplyr::rename(nature = type)
  }

  prevu_par_nature <- if (!is.null(rep)) {
    rep |>
      dplyr::group_by(nature = type) |>
      dplyr::summarise(Prévisionnel = sum(montant, na.rm = TRUE),
                       .groups = "drop")
  }

  tbl <- if (is.null(prevu_par_nature)) {
    consomme_par_nature
  } else {
    dplyr::full_join(consomme_par_nature, prevu_par_nature, by = "nature")
  }

  # Nature présente d'un seul côté → montant absent à 0 (D9).
  tbl <- tbl |>
    dplyr::mutate(
      dplyr::across(dplyr::where(is.numeric), ~ replace_na(.x, 0))
    ) |>
    dplyr::arrange(nature)

  # Ligne « Total » : sommes des colonnes numériques. Part consommée et
  # Disponible sont calculés APRÈS bind_rows — la Part du Total est le
  # ratio des TOTAUX (pas la somme des ratios).
  total <- tbl |>
    dplyr::summarise(
      dplyr::across(dplyr::where(is.numeric), ~ sum(.x, na.rm = TRUE)),
      .groups = "drop"
    ) |>
    dplyr::mutate(nature = "Total")

  tbl <- dplyr::bind_rows(tbl, total)

  if (!is.null(prevu_par_nature)) {
    tbl <- tbl |>
      dplyr::mutate(
        # A10 : NA (rendu « — ») quand la nature n'a pas de prévisionnel
        `Part consommée` = div_protegee(Consommé, Prévisionnel),
        Disponible = Prévisionnel - Consommé
      ) |>
      dplyr::relocate(Prévisionnel, .before = Consommé)
  }

  tbl |>
    dplyr::rename(`Nature des dépenses` = nature)
}

# Style de la colonne « Part consommée » (tuile « Consommation du
# budget », décision utilisateur du 26/12/2026) :
#   - valeurs supérieures à 100 % (ou négatives) en ROUGE (rouge danger
#     — couleurs_depenses$bloque) ;
#   - BARRE HORIZONTALE en fond : largeur = pourcentage, bornée entre
#     0 et 100 % (linear-gradient — teinte claire de la couleur du feu
#     tricolore de la sévérité, couleur_conso / teinte_cellule : le fond
#     pastel garde le texte lisible, comme les fonds de cellules des
#     autres tableaux).
creer_style_part_consommee <- function() {
  function(value, rowIndex) {
    if (!is.numeric(value) || is.na(value))
      return(NULL)
    out <- list()
    if (value > 1 || value < 0)
      out$color <- unname(couleurs_depenses$bloque)
    part <- max(0, min(1, value))
    if (part > 0) {
      out$background <- sprintf(
        "linear-gradient(to right, %s %.1f%%, transparent %.1f%%)",
        teinte_cellule(couleur_conso(value)), part * 100, part * 100)
    }
    if (!length(out))
      return(NULL)
    out
  }
}

# Style « ligne de groupe » des DEUX tableaux de la page « Consommation
# par rubrique » (S21 — décision utilisateur du 26/12/2026) : la ligne
# d'en-tête d'un groupe (nom du groupe en capitales, sommes) est mise en
# valeur — TITRE en tan (première colonne, `tan = TRUE`) et ligne en GRAS
# (colonnes numériques). Tan de la sidebar (.sidebar-section-titre —
# intertitres « Fichiers de données » / « Options ») : le tan clair
# #c9b3a1 est conçu pour le pétrole (contraste ~6:1) et tombe à ~2:1 sur
# fond blanc — on assombrit la MÊME teinte (#8f6f56, ~4,6:1) pour la
# lisibilité sur les tableaux clairs. `type_ligne` est capturé par
# closure (même principe que est_total de la tuile « Consommation du
# budget » de la Synthèse — pas de piège force() : lapply crée une frame
# par itération).
creer_style_ligne_groupe <- function(type_ligne, tan = FALSE) {
  function(value, rowIndex) {
    if (!identical(type_ligne[rowIndex], "groupe"))
      return(NULL)
    if (tan)
      list(color = "#8f6f56", fontWeight = "bold",
           letterSpacing = "0.06em")
    else
      list(fontWeight = "bold")
  }
}

page_accueil <- function() {
  tags$div(
    class = "accueil-tbb",
    # Titre / sous-titre REACTIFS : nom du projet et porteur (champs des
    # métadonnées) dès qu'un fichier de métadonnées est chargé ; à défaut,
    # identité de l'application (output$titre_projet / sous_titre_projet).
    uiOutput("titre_projet"),
    uiOutput("sous_titre_projet"),
    # Carte « Premiers pas » (onboarding) : checklist des 4 sources avec
    # statut vivant + rappel confidentialité INTEGRÉ (D.5). Masquée une
    # fois les 4 sources chargées ou fermée manuellement (côté serveur).
    uiOutput("premiers_pas"),
    # Note « mode partiel » — affichée UNIQUEMENT si des dépenses MAP ou
    # SIFAC sont chargées SANS métadonnées (pas de budget à afficher) ;
    # placée AVANT la section Budget/Composantes. Masquée dès que des
    # métadonnées sont chargées (le nom du projet tient le titre).
    uiOutput("accueil_note"),
    # Value boxes Budget / Composantes de la dépense — affichées UNIQUEMENT
    # si des métadonnées ou des dépenses sont chargées (rien à afficher
    # sinon ; gardes côté serveur dans output$vb_budget / vb_composantes).
    uiOutput("vb_budget"),
    uiOutput("vb_composantes"),
    # Tuile « Consommation du budget » (tableau agrégé par NATURE de
    # dépense + ligne « Total » — décision utilisateur du 26/12/2026) :
    # mêmes gardes que les value boxes Budget/Composantes (output
    # dédié $tuile_conso_budget).
    uiOutput("tuile_conso_budget"),
    # Panneau « Métadonnées » (infos générales + répartition budgétaire) —
    # affiché uniquement quand des métadonnées sont chargées (E1.6b).
    uiOutput("meta_panel")
  )
}

# --- Page « Vue annuelle » (E1) -----------------------------------
# Graphe (ggplot statique — décision D5, carte « Synthèse ») + tableau
# « Prévisionnel annuel » (répartition budgétaire prévisionnelle, déplacée
# de la page Synthèse — décision utilisateur du 26/12/2026) + tableau de
# consommation annuelle + alerte D9 (natures consommées sans
# prévisionnel) + tuile « Consommation par exercice, CFI et eOTP »
# (tableau agrégé par compte, décision du 26/12/2026). Les deux tableaux
# de synthèse sont en orientation NON transposée (décision utilisateur du
# 26/12/2026 : une ligne par nature, une colonne par année, colonne
# « Total » en gras). L'onglet s'appelait « Prévisionnel & Consommation
# annuelle » — renommé « Vue annuelle » (même décision). Outputs rendus
# côté serveur (output$conso_annuelle_plot / repartition_previsionnelle /
# _alerte / _table / conso_exercice_cfi_eotp) — voir server.

page_conso_annuelle <- function() {
  tags$div(
    class = "page-conso-annuelle",
    card(
      card_header(icon("chart-simple"), "Synthèse"),
      # Hauteur DYNAMIQUE (un bandeau par exercice depuis l'harmonisation
      # en barres horizontales) — zone dédiée, cf.
      # output$conso_annuelle_plot_zone côté serveur.
      uiOutput("conso_annuelle_plot_zone")
    ),
    card(
      card_header(icon("table"), "Prévisionnel annuel"),
      uiOutput("repartition_previsionnelle")
    ),
    card(
      card_header(icon("table"), "Consommation annuelle"),
      uiOutput("conso_annuelle_table")
    ),
    card(
      card_header(icon("table"), "Consommation par exercice, CFI et eOTP"),
      tags$p(
        class = "note-explicative",
        icon("circle-info"),
        " La simplification des dépenses n'est pas prise en compte dans ",
        "cette vue : les montants affichés sont les montants bruts — les ",
        "reports d'engagement (engagements négatifs d'une année à l'autre) ",
        "y restent visibles."
      ),
      uiOutput("conso_exercice_cfi_eotp")
    )
  )
}

# --- Page « Détail des dépenses » (E1) -----------------------------
# Tableau reactable avec exports (CSV / Excel / ODS) et impression du seul
# tableau. Les explications (sémantique des composantes, simplification
# MAP) ont été DÉPLACÉES dans l'aide contextuelle du tiroir « ? » (décision
# utilisateur du 26/12/2026 — redondantes avec celle-ci). Output rendu côté
# serveur (output$depenses_table) — voir server.

page_depenses <- function() {
  tags$div(
    class = "page-depenses",
    card(
      card_header(icon("table"), "Détail des dépenses"),
      # Ligne explicative (décision utilisateur du 26/12/2026) : le
      # descriptif est cliquable et ouvre la modale de détail.
      tags$p(
        class = "note-explicative",
        icon("circle-info"),
        " Cliquez sur la description d'une dépense pour en afficher les ",
        "détails."
      ),
      # Filtres globaux COMPACTS (output dédié — les selects sont rendus
      # INDÉPENDAMMENT de la table pour ne pas être remontés à chaque
      # changement de filtre : cf. filtres_depenses_ui).
      uiOutput("depenses_filtres"),
      # Boutons d'export / impression — STATIQUES (indépendants des
      # données et des filtres), style compact (.depenses-actions).
      tags$div(
        class = "depenses-actions",
        boutons_export_std("depenses",
                           cible = "#depenses_table_impression")
      ),
      uiOutput("depenses_table")
    ),
    # Table COMPLÈTE pour l'impression : toutes les lignes (pagination
    # DÉSACTIVÉE — reactable ne rend que la page courante dans le DOM sinon),
    # masquée par hauteur nulle. IMPORTANT : le masquage se fait en
    # `height: 0; overflow: hidden` et JAMAIS en `display: none` — un
    # conteneur display:none empêche l'initialisation de reactable (0 ligne
    # rendue, vérifié). `aria-hidden` : doublon de la table affichée, exclu
    # de l'arbre d'accessibilité. Clonée par imprimer_tableau() (cible
    # « #depenses_table_impression ») à l'impression.
    tags$div(
      id = "conteneur_table_impression",
      `aria-hidden` = "true",
      style = "height: 0; overflow: hidden;",
      reactableOutput("depenses_table_impression")
    )
  )
}

# --- Pages « Ventilation » (E4) : trois sous-pages -------------------
# Menu déroulant « Ventilation » (décision E4.3, 26/12/2026) :
# « Rubriques (configuration) », « Affectation des dépenses »,
# « Consommation par rubrique ». Tous les outputs dépendent de l'ÉTAT
# en mémoire (rv_vent — cf. serveur) ; les boutons STATIQUES de ces
# pages ne sont jamais recréés (pas de renderUI autour — les
# actionButton sont stables) ; les compteurs de sélection et bannières
# (recréés par renderUI) utilisent des outputs TEXTUELS ou des
# tags$button + setInputValue (pièges AGENTS.md).

page_vent_config <- function() {
  tags$div(
    class = "page-vent",
    # Encadré de rappel de sauvegarde (décision du 26/12/2026) : EN
    # DÉBUT D'ONGLET (décision utilisateur du 26/12/2026 — l'info est
    # importante), AVANT la carte — même présentation que la page
    # « Affectation des dépenses » ; affiché une fois la ventilation
    # constituée ; boutons de téléchargement XLSX / ODS (output dédié —
    # ids suffixés « cfg »).
    uiOutput("vent_sauvegarde_cfg"),
    card(
      card_header(icon("folder"), "Rubriques de ventilation"),
      tags$p(
        class = "note-explicative",
        icon("circle-info"),
        " Rubriques budgétaires de la ventilation. L'identifiant est ",
        "obligatoire et unique. Modifiez ou supprimez une rubrique via les ",
        "boutons de sa ligne."
      ),
      # Alertes de configuration (alertes_config_ventilation) : le couple
      # « budget non ventilé / sur-ventilation » RESTE ici (décision
      # utilisateur du 26/12/2026 — révision : c'est bien sur cette page
      # que les rubriques — et leurs prévisionnels — sont définies ;
      # l'explicatif du « non ventilé » est une aide contextuelle pour
      # alléger l'alerte) ; « identifiants manquants » + « doublons »
      # (relatifs aux lignes) aussi. Output dédié (dépend de l'état + du
      # budget).
      uiOutput("vent_config_alertes"),
      # Bouton d'AJOUT — bouton STATIQUE (stable). La modification et la
      # suppression se font PAR LIGNE (boutons de la colonne Action de la
      # table — décision du 26/12/2026, la sélection par cases est
      # supprimée).
      tags$div(
        class = "depenses-actions",
        actionButton("vent_cfg_ajouter", "Ajouter une rubrique",
                     icon = icon("plus"), class = "btn-sm btn-primary")
      ),
      reactableOutput("vent_cfg_table")
    )
  )
}

page_vent_affectation <- function() {
  tags$div(
    class = "page-vent",
    # Encadré de rappel de sauvegarde (décision du 26/12/2026) : EN
    # DÉBUT D'ONGLET (décision utilisateur du 26/12/2026 — l'info est
    # importante), avant la bannière des orphelines ; deux boutons de
    # téléchargement directs XLSX / ODS (ids suffixés « aff » — une
    # instance par page).
    uiOutput("vent_sauvegarde_aff"),
    # Bannière des affectations orphelines (E4.5) — output dédié
    # (dépend de l'état + des dépenses + configuration) ; contient des
    # tags$button + Shiny.setInputValue (PAS d'actionButton — bannière
    # recréée par renderUI).
    uiOutput("vent_orphelines_alerte"),
    card(
      card_header(icon("table-cells-large"), "Affectation des dépenses"),
      tags$p(
        class = "note-explicative",
        icon("circle-info"),
        " Affectez les dépenses aux rubriques : cliquez sur la cellule ",
        "« Ventilation » d'une ligne — un sélect s'ouvre À L'EMPLACEMENT ",
        "de la cellule, la valeur est enregistrée à la sélection ; ",
        "cliquez sur ",
        "la cellule « Note » pour la modifier (elle s'ouvre SOUS le ",
        "texte ; Entrée ou clic en dehors ",
        "valide, Échap annule). La page est masquée de la navigation tant ",
        "qu'aucune rubrique n'est définie ou qu'aucune dépense n'est ",
        "chargée."
      ),
      # Filtres — output DÉDIÉ (rendu indépendamment de la table : un
      # select dans le même output que la table filtrée serait remonté
      # à chaque changement de filtre — piège AGENTS.md).
      uiOutput("vent_affectation_filtres"),
      # ÉDITION EN PLACE (décision utilisateur du 26/12/2026 — remplace
      # la sélection par cases + l'affectation par lot + la modale
      # individuelle) : les cellules « Ventilation » et « Note » sont
      # cliquables (creer_cellule_edition_affectation /
      # creer_cellule_edition_note) ; le script délégué du <head> ouvre
      # le contrôle sous la cellule et renvoie la valeur
      # (input$vent_cellule_affectation / input$vent_cellule_note).
      # L'ancienne barre « rubrique du lot + Appliquer/Vider la
      # sélection » est supprimée (plus de colonne de sélection).
      reactableOutput("vent_affectation_table")
    )
  )
}

page_vent_conso <- function() {
  tags$div(
    class = "page-vent",
    card(
      card_header(icon("chart-pie"), "Consommation par rubrique"),
      # Zone graphe : hauteur DYNAMIQUE (une facette par rubrique —
      # plotOutput construit dans un renderUI dépendant de l'état).
      # La note d'information au-dessus du graphe a été SUPPRIMÉE
      # (décision utilisateur du 26/12/2026 — « non pertinente ») ;
      # l'explication vit dans le tiroir d'aide contextuelle.
      uiOutput("vent_conso_plot_zone")
    ),
    # DEUX tableaux, chacun dans sa tuile (décision utilisateur du
    # 26/12/2026 — S21) : « Consommation du budget » (format de la tuile
    # homonyme de la Synthèse) et « Consommation annuelle » (format du
    # tableau homonyme de la Vue annuelle) — lignes groupées par GROUPE
    # (intitulés en tan). Outputs rendus côté serveur (cartes complètes :
    # mêmes gardes que la tuile « Consommation du budget » de la
    # Synthèse — rien à afficher sans dépense ventilée).
    uiOutput("tuile_conso_budget_vent"),
    uiOutput("tuile_conso_annuelle_vent")
  )
}

# --- Page « Aide » (référence globale — onboarding O3, chantier H) ----
# Notice utilisateur de la v2, RESTRUCTURÉE au chantier H (26/12/2026) :
# sections ANCRÉES (#aide-demarrage, #aide-fichiers, #aide-pages,
# #aide-glossaire, #aide-personnel, #aide-options, #aide-exercices) +
# sommaire — cibles des renvois du tiroir « ? » et de la carte
# « Premiers pas » (helper JS tbb_aller_aide, cf. tags$head). Principe
# éditorial : cette page est la RÉFÉRENCE pédagogique (public : chercheurs
# non comptables — termes expliqués en place) ; le tiroir ne garde que
# l'essentiel de la page courante. Modèle de métadonnées EMBARQUÉ
# (v2/www/modele/, décision O3 — liens relatifs, fonctionne hors ligne
# et au déploiement), attendus des fichiers MAP/SIFAC GÉNÉRÉS depuis
# les constantes de colonnes (source unique de vérité, AGENTS.md),
# limites de l'import SIFAC, dépenses de personnel (conseil utilisateur
# du 26/12/2026), options et mention logiciel — ex-pied de page SUPPRIMÉ
# (décision O3 : l'info logiciel/GitHub est reportée ici). Contenu
# STATIQUE (constantes + textes) : aucune réactivité nécessaire.

# Lien de téléchargement d'un modèle embarqué (www/modele/) — URL
# RELATIVE (résolue à la racine de l'app → compatible …/tbb/v2/ en prod).
lien_modele <- function(fichier, libelle) {
  tags$a(
    class = "btn btn-sm btn-outline-primary",
    href = paste0("modele/", fichier),
    download = fichier,
    icon("download"),
    tags$span(" ", libelle)
  )
}

# Liste de noms de colonnes (attendus MAP/SIFAC) — <ul> compact.
liste_colonnes <- function(cols) {
  tags$ul(class = "liste-colonnes", lapply(cols, tags$li))
}

# --- Schémas SVG de la tuile « Composantes de la dépense » (onglet Aide) --
# SVG INLINE (pas de fichier externe — imprimable, style cohérent avec la
# marque), construits en paste de lignes à guillemets SIMPLES R : un
# marqueur brut r"(...)" se fermerait à la première séquence `)"` (cf.
# pièges connus dans AGENTS.md).
#
# Schéma 1 — grille des notions sources → composantes
# (validation utilisateur du 26/12/2026, stylage des box du panneau 2) :
#   ligne 1 : Solde réservations (1/4, haute sur 2 lignes) + AE consommés
#             (3/4) ;
#   ligne 2 : suite de Solde réservations + case vide (le « reste » des AE)
#             + CP consommés + Blocage de fonds ;
#   ligne 3 : les 4 composantes MUTUELLEMENT EXCLUSIVES (fonds pleins) ;
#   ligne 4 : Total consommé (pleine largeur).
# AUCUNE flèche (décision utilisateur du 26/12/2026 : il n'y a pas de flux
# mais des équivalences) — symboles + entre les composantes et = devant le
# Total, dans les gouttières.
schema_composantes_svg <- function() {
  htmltools::HTML(paste(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 760 420" font-family="Open Sans, Arial, sans-serif" role="img" aria-label="Grille : des notions sources aux composantes">',
    '  <rect width="760" height="420" fill="#ffffff"/>',
    '',
    '  <text x="24" y="28" font-size="15" font-weight="700" fill="#003d4c">Des notions sources aux composantes</text>',
    '  <text x="24" y="46" font-size="11" fill="#5a5a5a">Notions sources (lignes 1–2) compatibles ; composantes (ligne 3) mutuellement exclusives — chaque euro compté une fois.</text>',
    '',
    '  <!-- ===== Ligne 1 ===== -->',
    '  <!-- Solde réservations : 1/4 de large, 2 lignes de haut -->',
    '  <rect x="24" y="60" width="169" height="154" rx="6" fill="#fdfaeb" stroke="#CCBB44" stroke-width="1.5"/>',
    '  <text x="108.5" y="132" text-anchor="middle" font-size="11" font-weight="700" fill="#6e621a">Solde réservations</text>',
    '  <text x="108.5" y="146" text-anchor="middle" font-size="8.5" fill="#5a5a5a">crédits mis de côté,</text>',
    '  <text x="108.5" y="157" text-anchor="middle" font-size="8.5" fill="#5a5a5a">non engagés</text>',
    '',
    '  <!-- AE consommés : 3/4 de large, 1 ligne -->',
    '  <rect x="205" y="60" width="531" height="64" rx="6" fill="#ffffff" stroke="#4477AA" stroke-width="1.5"/>',
    '  <text x="470.5" y="88" text-anchor="middle" font-size="11" font-weight="700" fill="#4477AA">AE consommés</text>',
    '  <text x="470.5" y="102" text-anchor="middle" font-size="8.5" fill="#5a5a5a">autorisations d\'engagement (commande signée, contrat)</text>',
    '',
    '  <!-- ===== Ligne 2 ===== -->',
    '  <!-- (case vide en 1/4 — l\'espace entre AE et Engagé est le « reste ») -->',
    '  <rect x="386" y="150" width="169" height="64" rx="6" fill="#ffffff" stroke="#228833" stroke-width="1.5"/>',
    '  <text x="470.5" y="178" text-anchor="middle" font-size="11" font-weight="700" fill="#228833">CP consommés</text>',
    '  <text x="470.5" y="192" text-anchor="middle" font-size="8.5" fill="#5a5a5a">crédits de paiements (⊂ AE)</text>',
    '',
    '  <rect x="567" y="150" width="169" height="64" rx="6" fill="#ffffff" stroke="#B24C59" stroke-width="1.5"/>',
    '  <text x="651.5" y="178" text-anchor="middle" font-size="11" font-weight="700" fill="#B24C59">Blocage de fonds</text>',
    '  <text x="651.5" y="192" text-anchor="middle" font-size="8.5" fill="#5a5a5a">montants bloqués</text>',
    '',
    '  <!-- ===== Ligne 3 — composantes (fonds pleins) ===== -->',
    '  <rect x="30" y="240" width="157" height="64" rx="6" fill="#CCBB44"/>',
    '  <text x="108.5" y="268" text-anchor="middle" font-size="12.5" font-weight="700" fill="#2b2a1e">Réservé</text>',
    '  <text x="108.5" y="284" text-anchor="middle" font-size="9.5" fill="#2b2a1e">mis de côté, non engagé</text>',
    '',
    '  <rect x="211" y="240" width="157" height="64" rx="6" fill="#4477AA"/>',
    '  <text x="289.5" y="268" text-anchor="middle" font-size="12.5" font-weight="700" fill="#ffffff">Engagé (non payé)</text>',
    '  <text x="289.5" y="284" text-anchor="middle" font-size="9.5" fill="#ffffff">pas encore payé</text>',
    '',
    '  <rect x="392" y="240" width="157" height="64" rx="6" fill="#228833"/>',
    '  <text x="470.5" y="268" text-anchor="middle" font-size="12.5" font-weight="700" fill="#ffffff">Payé</text>',
    '  <text x="470.5" y="284" text-anchor="middle" font-size="9.5" fill="#ffffff">réglé (CP)</text>',
    '',
    '  <rect x="573" y="240" width="157" height="64" rx="6" fill="#B24C59"/>',
    '  <text x="651.5" y="268" text-anchor="middle" font-size="12.5" font-weight="700" fill="#ffffff">Bloqué</text>',
    '  <text x="651.5" y="284" text-anchor="middle" font-size="9.5" fill="#ffffff">plus engageables</text>',
    '',
    '  <!-- ===== Ligne 4 — Total ===== -->',
    '  <rect x="24" y="330" width="712" height="52" rx="8" fill="#ebe7e0" stroke="#a98d76"/>',
    '  <text x="380" y="352" text-anchor="middle" font-size="12.5" font-weight="700" fill="#003d4c">Total consommé</text>',
    '  <text x="380" y="366" text-anchor="middle" font-size="9.5" fill="#5a5a5a">somme des 4 composantes</text>',
    '',
    '  <!-- Symboles d\'addition et d\'égalité (pas de flèches : il n\'y a pas',
    '       de flux, mais des équivalences) -->',
    '  <text x="199" y="278" text-anchor="middle" font-size="16" font-weight="700" fill="#003d4c">+</text>',
    '  <text x="380" y="278" text-anchor="middle" font-size="16" font-weight="700" fill="#003d4c">+</text>',
    '  <text x="561" y="278" text-anchor="middle" font-size="16" font-weight="700" fill="#003d4c">+</text>',
    '  <text x="380" y="322" text-anchor="middle" font-size="16" font-weight="700" fill="#003d4c">=</text>',
    '',
    '  <!-- Note de bas de page -->',
    '  <text x="380" y="404" text-anchor="middle" font-size="10" fill="#5a5a5a">AE consommés = CP consommés + Blocage de fonds + Engagé (non payé) — l\'engagé est le reste des AE.</text>',
    '</svg>',
    collapse = "\n"
  ))
}

# Schéma 2 — du consommé au disponible (même grille, validation
# utilisateur du 26/12/2026) : ligne 1 Total consommé + Disponible (teal
# de la marque) ; ligne 2 Budget total prévisionnel (pétrole, pleine
# largeur) ; symbole = au centre (équivalence, pas de flux — aucune flèche).
schema_consomme_dispo_svg <- function() {
  htmltools::HTML(paste(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 760 240" font-family="Open Sans, Arial, sans-serif" role="img" aria-label="Schéma : du consommé au disponible">',
    '  <rect width="760" height="240" fill="#ffffff"/>',
    '',
    '  <text x="24" y="28" font-size="15" font-weight="700" fill="#003d4c">Du consommé au disponible</text>',
    '  <text x="24" y="46" font-size="11" fill="#5a5a5a">Le budget total prévisionnel se décompose en total consommé et en disponible.</text>',
    '',
    '  <!-- ===== Ligne 1 — Total consommé + Disponible ===== -->',
    '  <rect x="24" y="64" width="330" height="64" rx="8" fill="#ebe7e0" stroke="#a98d76"/>',
    '  <text x="189" y="90" text-anchor="middle" font-size="12.5" font-weight="700" fill="#003d4c">Total consommé</text>',
    '  <text x="189" y="106" text-anchor="middle" font-size="9.5" fill="#5a5a5a">somme des 4 composantes</text>',
    '',
    '  <text x="380" y="102" text-anchor="middle" font-size="18" font-weight="700" fill="#003d4c">+</text>',
    '',
    '  <rect x="406" y="64" width="330" height="64" rx="8" fill="#3b9e95"/>',
    '  <text x="571" y="90" text-anchor="middle" font-size="12.5" font-weight="700" fill="#ffffff">Disponible</text>',
    '  <text x="571" y="106" text-anchor="middle" font-size="9.5" fill="#ffffff">= Budget − Total consommé</text>',
    '',
    '  <!-- Symbole d\'égalité (pas de flèche : équivalence, pas de flux) -->',
    '  <text x="380" y="146" text-anchor="middle" font-size="16" font-weight="700" fill="#003d4c">=</text>',
    '',
    '  <!-- ===== Ligne 2 — Budget total prévisionnel ===== -->',
    '  <rect x="24" y="154" width="712" height="52" rx="8" fill="#003d4c"/>',
    '  <text x="380" y="176" text-anchor="middle" font-size="13" font-weight="700" fill="#ffffff">Budget total prévisionnel</text>',
    '  <text x="380" y="191" text-anchor="middle" font-size="10" fill="#c9dde3">métadonnées — hors frais de gestion</text>',
    '',
    '  <!-- Note de bas de page -->',
    '  <text x="380" y="226" text-anchor="middle" font-size="10" fill="#5a5a5a">Total consommé + Disponible = Budget total prévisionnel.</text>',
    '</svg>',
    collapse = "\n"
  ))
}

page_aide <- function() {
  tags$div(
    class = "page-aide",
    tags$h1("Aide"),
    # Intro — comment s'organise l'aide (chantier H) : cette page est la
    # RÉFÉRENCE complète ; le tiroir « ? » rappelle l'essentiel de la page
    # courante et renvoie vers les sections ancrées ci-dessous.
    tags$p(
      class = "aide-intro",
      "Cette page est la ",
      tags$strong("référence complète"),
      " du tableau de bord : démarrage, formats des fichiers attendus, ",
      "guide page par page, glossaire, dépenses de personnel et options. ",
      "Le tiroir « ? » de la barre supérieure rappelle, pour la page ",
      "affichée, l'essentiel en quelques lignes — avec les renvois vers ",
      "les sections détaillées ci-dessous."
    ),
    # Confidentialité — rappel (règle absolue du projet)
    tags$div(
      class = "confid-app",
      icon("lock"),
      tags$span(
        tags$strong("Aucune donnée n'est conservée sur le serveur."),
        " Les fichiers sont traités dans votre session, puis supprimés à la ",
        "fermeture (ni base de données, ni cookie, ni journal)."
      )
    ),
    # Sommaire (chantier H) : liens vers les sections ancrées — même
    # mécanisme que les liens du tiroir (helper JS tbb_aller_aide, cf.
    # tags$head) : bascule sur l'onglet Aide (déjà actif ici) + défilement.
    tags$nav(
      class = "aide-sommaire",
      tags$p(class = "sommaire-titre", icon("list-ul"), " Sommaire"),
      tags$ul(
        tags$li(lien_aide("aide-demarrage", "Premiers pas")),
        tags$li(lien_aide("aide-exercices",
                          "Quel(s) exercice(s) prendre en compte ?")),
        tags$li(lien_aide("aide-personnel",
                          "Dépenses de personnel (ressources humaines)")),
        tags$li(lien_aide("aide-composantes",
                          "Les composantes de la dépense")),
        tags$li(lien_aide("aide-fichiers", "Formats des fichiers")),
        tags$li(lien_aide("aide-pages", "Guide page par page")),
        tags$li(lien_aide("aide-glossaire", "Glossaire")),
        tags$li(lien_aide("aide-options", "Options"))
      )
    ),

    # --- Premiers pas (démarrage — chantier H) -------------------------
    # Absorbe les explications détaillées de la sidebar (infobulles
    # courtes conservées comme aide au point d'usage).
    tags$section(
      id = "aide-demarrage",
      card(
        class = "aide-carte",
        card_header(tags$span(icon("rocket"), " Premiers pas")),
        card_body(
          tags$p(
            "Chargez vos fichiers dans la ",
            tags$strong("barre latérale"),
            " (sidebar) : chaque fichier s'ajoute comme une ",
            tags$strong("puce"),
            " retirable individuellement, avec son statut (✔ fichier valide ",
            "chargé, ✖ fichier invalide — la raison du refus est affichée ",
            "sous la puce). L'ordre de chargement n'est pas imposé ; le ",
            "tableau de bord se met à jour au fil de l'import."
          ),
          tags$ul(
            tags$li(
              tags$strong("Métadonnées"),
              " (facultatif) — le projet : nom, porteur, budget, répartition, ",
              "personnel, autres dépenses."
            ),
            tags$li(
              tags$strong("Dépenses MAP"),
              " — exports de dépenses de l'outil MAP de l'IRD (un ou ",
              "plusieurs fichiers)."
            ),
            tags$li(
              tags$strong("Dépenses SIFAC"),
              " — exports de flux SIFAC (un ou plusieurs fichiers)."
            ),
            tags$li(
              tags$strong("Ventilation budgétaire"),
              " (facultatif) — affectation des dépenses aux rubriques ; se ",
              "définit dans l'application (menu « Ventilation »), puis le ",
              "fichier s'exporte et se réimporte d'une session à l'autre."
            )
          ),
          tags$p(
            class = "aide-note",
            icon("circle-info"),
            " Un fichier invalide n'invalide que LUI-MÊME : les autres ",
            "fichiers restent pris en compte."
          ),
          tags$p(
            tags$strong("Mode partiel : "),
            "le fichier de métadonnées est facultatif. Sans lui, le tableau ",
            "de bord fonctionne avec les seules dépenses importées ",
            "(MAP/SIFAC) — ni budget, ni prévisionnel."
          )
        )
      )
    ),

    # --- Quel(s) exercice(s) prendre en compte ? (guidage v1) ---------
    # Recommandations de périmètre (toute la convention vs un seul
    # exercice pour une dotation non fongible) — repris de l'aide v1.
    tags$section(
      id = "aide-exercices",
      card(
        class = "aide-carte",
        card_header(tags$span(icon("calendar-days"),
                              " Quel(s) exercice(s) prendre en compte ?")),
        card_body(
          tags$p(
            "Pour suivre les dépenses d'une convention de recherche, il est ",
            "préférable de considérer l'ensemble de la convention depuis le ",
            "début — donc tous les exercices (années) qui la concernent. Le ",
            "fichier de métadonnées décrit alors tout le prévisionnel (du ",
            "début à la fin de la convention), tandis que les exports de ",
            "dépenses couvrent tous les exercices comptables : les informations ",
            "d'une mission ou d'une commande sur plusieurs exercices sont ",
            "ainsi fusionnées."
          ),
          tags$p(
            "Pour le suivi d'une dotation non fongible (non reportable d'une ",
            "année sur l'autre), il est préférable de limiter le suivi à un ",
            "seul exercice à la fois."
          )
        )
      )
    ),

    # --- Dépenses de personnel (ressources humaines) (chantier H) ------
    # Conseil général de l'utilisateur du 26/12/2026 : le suivi du
    # personnel se fait MANUELLEMENT dans la feuille personnel des
    # métadonnées ; MAP/SIFAC ne sont pas fidèles (pas de PPE, salariés
    # non identifiés) ; la feuille permet de distinguer prévu (réserve)
    # et payé.
    tags$section(
      id = "aide-personnel",
      card(
        class = "aide-carte",
        card_header(tags$span(icon("users"),
                              " Dépenses de personnel (ressources humaines)")),
        card_body(
          tags$p(
            tags$strong("Recommandation : "),
            "suivre les dépenses de personnel ",
            tags$strong("manuellement dans la feuille ",
                        tags$code("personnel"),
                        " du fichier de métadonnées"),
            " — et non via les exports MAP/SIFAC."
          ),
          tags$p(
            "La feuille ", tags$code("personnel"),
            " permet de distinguer les deux temps de la dépense de ",
            "personnel : ce qui est ", tags$strong("prévu"),
            " (colonne « réserve » — p. ex. réservation de crédits pour des ",
            "salaires à venir) et ce qui est ", tags$strong("déjà payé"),
            " (colonne « payé »). Le tableau de bord reflète cette ",
            "distinction."
          ),
          tags$p(
            class = "aide-note",
            icon("triangle-exclamation"),
            tags$strong("Pourquoi pas MAP/SIFAC ? "),
            "MAP ne récupère qu'une partie des dépenses de personnel : ",
            "n'inclut pas la PPE (provision pour pertes d'emploi) et ",
            "n'identifie pas les salariés. SIFAC n'identifie pas le ",
            "personnel du tout. Les exports ne permettent donc pas un suivi ",
            "fidèle — la saisie manuelle dans les métadonnées est le seul ",
            "moyen de le maîtriser."
          )
        )
      )
    ),

    # --- Les composantes de la dépense (tuile dédiée) -----------------
    # Concept central : passage des notions sources COMPATIBLES (AE, CP,
    # blocage, solde réservations — elles coexistent sur une même ligne) au
    # découpage MUTUELLEMENT EXCLUSIF des crédits consommés (réservé,
    # engagé non payé, payé, bloqué), puis consommé = somme des 4 et
    # disponible = budget − consommé. Illustré par schema_composantes_svg()
    # (grille des notions sources → composantes) et schema_consomme_dispo_svg()
    # (consommé + disponible = budget).
    tags$section(
      id = "aide-composantes",
      tags$h2(class = "aide-titre-section", icon("diagram-project"),
              " Les composantes de la dépense"),
      card(
        class = "aide-carte",
        card_body(
          tags$p(
            "Le tableau de bord décompose chaque dépense — et le budget du ",
            "projet — en ", tags$strong("quatre composantes"), " qui ne se ",
            "chevauchent pas : chaque euro n'est compté qu'une seule fois. ",
            "Comprendre leur articulation est la clé pour lire les tuiles et ",
            "les tableaux."
          ),

          tags$h6(icon("arrow-right-arrow-left"),
                  " Des notions sources aux composantes"),
          tags$p(
            "Les outils de gestion (MAP, SIFAC) et les métadonnées expriment ",
            "la consommation par des notions ", tags$strong("compatibles"),
            " : elles peuvent coexister sur une même ligne."
          ),
          tags$ul(
            tags$li(tags$strong("Solde réservations"),
                    " — crédits mis de côté pour une dépense pas encore ",
                    "engagée (mission à venir, salaires)."),
            tags$li(tags$strong("AE consommés"),
                    " — montants engagés (commande signée, contrat)."),
            tags$li(tags$strong("CP consommés"),
                    " — montants payés ; le paiement est une sous-partie de ",
                    "l'engagement : on paie ce qu'on a engagé."),
            tags$li(tags$strong("Blocage de fonds"),
                    " — montants bloqués (p. ex. mission de fin d'année) : ",
                    "ni payés, ni réengageables.")
          ),
          tags$p(
            "L'application réorganise ces notions en ",
            tags$strong("quatre composantes mutuellement exclusives"), " :"
          ),
          tags$ul(
            tags$li(tags$strong("Réservé"),
                    " = solde réservations (mis de côté, non engagé)."),
            tags$li(tags$strong("Payé"), " = CP consommés."),
            tags$li(tags$strong("Bloqué"), " = blocage de fonds."),
            tags$li(tags$strong("Engagé (non payé)"), " = le ",
                    tags$strong("reste"), " des AE une fois déduits les CP et ",
                    "les blocages : ", tags$code("AE − CP − Blocage"), ".")
          ),
          # Schéma explicatif (SVG inline) — en fin de sous-section
          tags$div(class = "aide-schema", schema_composantes_svg()),

          tags$h6(icon("calculator"), " Du consommé au disponible"),
          tags$ul(
            tags$li(tags$strong("Total consommé"),
                    " = Réservé + Engagé (non payé) + Payé + Bloqué."),
            tags$li(tags$strong("Disponible"),
                    " = Budget total prévisionnel − Total consommé.")
          ),

          # Schéma explicatif (SVG inline) — en fin de sous-section
          tags$div(class = "aide-schema", schema_consomme_dispo_svg()),

          tags$h6(icon("scale-balanced"),
                  " Pourquoi ? Les règles de la comptabilité publique"),
          tags$ul(
            tags$li(tags$strong("Engagement (AE) : "),
                    "une institution publique n'inscrit une dépense que si ",
                    "celle-ci est couverte par une autorisation d'engagement. ",
                    "S'engager = créer une obligation légale de payer."),
            tags$li(tags$strong("Paiement (CP) : "),
                    "chaque paiement doit être couvert par des crédits de ",
                    "paiement disponibles l'année où la dépense est exigible. ",
                    "AE et CP sont deux autorisations distinctes : on engage en ",
                    "N, on paie en N — ou plus tard pour un contrat pluriannuel."),
            tags$li(tags$strong("Annuité : "),
                    "les crédits sont ouverts pour un exercice budgétaire ; ",
                    "selon la nature de la dépense, les crédits non consommés ",
                    "sont plus ou moins reportables — d'où l'importance du ",
                    "périmètre retenu (voir ",
                    lien_aide("aide-exercices",
                              "Quel(s) exercice(s) prendre en compte ?"),
                    ")."),
            tags$li(tags$strong("Spécialité : "),
                    "les crédits sont fléchés (par nature, par compte) : on ne ",
                    "les transfère pas librement d'un objet à un autre.")
          ),
          tags$p(
            "Ces règles expliquent qu'une même ligne porte à la fois une ",
            "réservation, un engagement (AE), un paiement (CP) et un blocage — ",
            "et pourquoi l'application doit les réorganiser en un découpage ",
            "lisible."
          )
        )
      )
    ),

    # --- Formats des fichiers attendus --------------------------------
    # Cartes de référence (colonnes générées depuis les constantes
    # cols_* — source unique de vérité, AGENTS.md), chacune ancrée pour
    # les renvois du tiroir.
    tags$section(
      id = "aide-fichiers",
      tags$h2(class = "aide-titre-section", icon("table"),
              " Formats des fichiers"),

      # Fichier de métadonnées (facultatif)
      tags$div(
        id = "aide-fichier-metadonnees",
        card(
          class = "aide-carte",
          card_header(tags$span(icon("table"), " Fichier de métadonnées")),
          card_body(
            tags$p(
              "Fichier Excel ou ODS décrivant le projet : nom, porteur, budget, ",
              "répartition budgétaire, personnel et autres dépenses. ",
              tags$strong("Facultatif"), " — sans lui, le tableau de bord fonctionne ",
              "en mode partiel (seules les dépenses MAP/SIFAC importées sont ",
              "affichées, sans budget ni prévisionnel)."
            ),
            tags$p(
              class = "aide-telechargement",
              "Télécharger le modèle : ",
              lien_modele("metadonnees_modele.xlsx", "modèle Excel (.xlsx)"),
              " ",
              lien_modele("metadonnees_modele.ods", "modèle LibreOffice (.ods)")
            ),
            tags$p(
              class = "aide-note",
              icon("circle-info"),
              " Le modèle contient quatre feuilles. Respectez leurs en-têtes et ",
              "l'offset d'en-tête (nombre de lignes ignorées avant la ligne de ",
              "colonnes) — un écart rend le fichier invalide."
            ),
            tags$table(
              class = "table table-sm aide-tableau",
              tags$thead(tags$tr(
                tags$th("Feuille"),
                tags$th("En-tête (lignes ignorées)"),
                tags$th("Colonnes requises")
              )),
              tags$tbody(
                tags$tr(
                  tags$td(tags$code("metadonnees")),
                  tags$td("2"),
                  tags$td(paste(cols_feuille_metadonnees, collapse = ", "))
                ),
                tags$tr(
                  tags$td(tags$code("repartition")),
                  tags$td("2"),
                  tags$td(paste(cols_feuille_repartition, collapse = ", "))
                ),
                tags$tr(
                  tags$td(tags$code("personnel")),
                  tags$td("6"),
                  tags$td(paste0(paste(cols_feuille_personnel, collapse = ", "),
                                 " (+ « notes » optionnel)"))
                ),
                tags$tr(
                  tags$td(tags$code("autres_depenses")),
                  tags$td("7"),
                  tags$td(paste0(paste(cols_feuille_autres_depenses, collapse = ", "),
                                 " (+ « notes » optionnel)"))
                )
              )
            ),
            tags$p(
              class = "aide-note",
              icon("circle-info"),
              " Format ODS : les cellules datées converties en chaînes ",
              "« jj/mm/aaaa » (LibreOffice) sont reconverties automatiquement."
            ),
            # Tip (chantier H — conseil utilisateur du 26/12/2026) : la
            # feuille autres_depenses comme réserve de dépenses prévues.
            tags$p(
              class = "aide-note",
              icon("lightbulb"),
              tags$strong("Astuce — dépenses prévues non encore engagées : "),
              "la feuille ", tags$code("autres_depenses"),
              " peut accueillir des dépenses que vous prévoyez mais qui ne ",
              "sont pas encore engagées auprès des services de gestion : ",
              "saisies en « réserve », elles réservent des sommes retirées ",
              "du ", tags$strong("disponible"),
              ". Retirez-les dès que la dépense est effectivement engagée ",
              "(elle est alors visible dans MAP ou SIFAC) : le système ne ",
              "réconcilie pas les lignes entre les sources — sinon double ",
              "comptage."
            )
          )
        )
      ),

      # Fichiers MAP IRD
      tags$div(
        id = "aide-fichier-map",
        card(
          class = "aide-carte",
          card_header(tags$span(icon("table"), " Fichiers MAP IRD")),
          card_body(
            tags$p(
              "Exports de dépenses MAP (un ou plusieurs fichiers .xlsx). Chaque ",
              "fichier s'ajoute comme une puce retirable ; un fichier invalide ",
              "n'est ignoré que lui-même (les autres restent pris en compte)."
            ),
            tags$h6("Colonnes requises"),
            liste_colonnes(cols_map_requises),
            tags$h6(
              "Colonnes optionnelles ",
              tags$span(class = "aide-optionnel",
                        "(détail des dépenses et diagnostics)")
            ),
            liste_colonnes(cols_map_optionnelles_toutes)
          )
        )
      ),

      # Fichiers SIFAC
      tags$div(
        id = "aide-fichier-sifac",
        card(
          class = "aide-carte",
          card_header(tags$span(icon("table"), " Fichiers SIFAC")),
          card_body(
            tags$p(
              "Exports de flux SIFAC (un ou plusieurs fichiers .xlsx ; plusieurs ",
              "lignes par n° de flux). Les dépenses SIFAC sont calculées (engagé ",
              "et payé ; « Montant engagé HTR » / « Montant payé HTR ») et ",
              "présentées dans le détail des dépenses — cliquez sur un descriptif ",
              "pour en voir le détail (lignes du flux)."
            ),
            tags$h6("Colonnes requises"),
            liste_colonnes(cols_sifac_requises),
            # Limites actuelles de l'import SIFAC (chantier H — point
            # demandé par l'utilisateur, 26/12/2026) : décisions S2–S7 de
            # PLAN.md (reserve = bloque = 0, nature « Fonctionnement »,
            # bf = sr = NA — identifier les blocages : piste future).
            tags$p(
              class = "aide-note",
              icon("triangle-exclamation"),
              tags$strong("Limites actuelles de l'import SIFAC : "),
              "l'export SIFAC ne permet pas d'identifier les ",
              tags$strong("réservations"), " ni les ",
              tags$strong("blocages de fonds"), " : pour les dépenses SIFAC, ",
              "les composantes « Réservé » et « Bloqué » sont toujours à 0 ",
              "(un flux « BLOCAGE DE FONDS », s'il existe, est compté en ",
              "« engagé non payé » — l'identifier est une piste ",
              "d'amélioration). Le personnel n'est pas identifié non plus ",
              "(voir « Dépenses de personnel (ressources humaines) »). ",
              "Toutes les dépenses SIFAC sont classées en nature ",
              "« Fonctionnement ». Ces choix sont ",
              tags$strong("assumés"), " — ils reprennent le comportement de ",
              "la version stable — et seront à revoir avec la migration ",
              "SIFAC+ (2027)."
            )
          )
        )
      ),

      # Fichier de ventilation budgétaire (facultatif)
      # Structure vérifiée au chargement (valider_ventilation) : feuilles et
      # colonnes requises documentées ici — sources : les constantes
      # cols_feuille_configuration / cols_feuille_ventilation (source unique
      # de vérité, AGENTS.md).
      tags$div(
        id = "aide-fichier-ventilation",
        card(
          class = "aide-carte",
          card_header(
            tags$span(icon("table"), " Fichier de ventilation budgétaire")
          ),
          card_body(
            tags$p(
              "Fichier Excel ou ODS associant les dépenses aux rubriques de ",
              "ventilation du budget. ",
              tags$strong("Il se construit directement dans l'application"),
              " — pas besoin de le préparer en amont :"
            ),
            tags$ol(
              tags$li(
                "définir les ", tags$strong("rubriques"),
                " (menu « Ventilation », page « Rubriques (configuration) ») ;"
              ),
              tags$li(
                tags$strong("affecter les dépenses"),
                " aux rubriques (page « Affectation des dépenses ») ;"
              ),
              tags$li(
                tags$strong("exporter"),
                " le fichier (encadré de sauvegarde en tête de page, au ",
                "format Excel ou ODS)."
              )
            ),
            tags$p(
              "L'état de travail (rubriques et affectations) vit ",
              tags$strong("en mémoire pour la session uniquement"),
              " : le fichier exporté ",
              tags$strong("se réimporte lors d'une session future"),
              " pour retrouver cette ventilation. Un fichier de ventilation ",
              "déjà existant peut aussi être importé directement — sa ",
              "structure est alors vérifiée au chargement (deux feuilles, ",
              "en-têtes en ligne 1, colonnes requises ci-dessous)."
            ),
            tags$table(
              class = "table table-sm aide-tableau",
              tags$thead(tags$tr(
                tags$th("Feuille"),
                tags$th("Colonnes requises")
              )),
              tags$tbody(
                tags$tr(
                  tags$td(tags$code("configuration")),
                  tags$td(paste(cols_feuille_configuration, collapse = ", "))
                ),
                tags$tr(
                  tags$td(tags$code("ventilation")),
                  tags$td(paste(cols_feuille_ventilation, collapse = ", "))
                )
              )
            )
          )
        )
      )
    ),

    # --- Guide page par page (chantier H) ------------------------------
    # Absorbe le détail pédagogique aujourd'hui (avant le chantier H) noyé
    # dans l'aide contextuelle du tiroir : les 6 pages dans UNE tuile,
    # séparateurs (<hr>) entre chaque page ; les ancres #aide-page-*
    # (cibles des renvois « Guide de la page » du tiroir) sont portées
    # par les blocs internes.
    tags$section(
      id = "aide-pages",
      tags$h2(class = "aide-titre-section", icon("compass"),
              " Guide page par page"),
      tags$p(
        class = "aide-intro",
        "À quoi sert chaque page et comment la lire. Le tiroir « ? » de ",
        "chaque page en rappelle l'essentiel — cette section en donne le ",
        "détail."
      ),
      card(
        class = "aide-carte",
        card_body(
          tags$div(
            id = "aide-page-synthese",
            class = "aide-guide-page",
            tags$h3(icon("gauge-high"), " Synthèse"),
            tags$p(
              "Vue d'ensemble du budget : tuiles (budget total, disponible, ",
              "consommation au feu tricolore, composantes de la dépense), tuile ",
              "« Consommation du budget » (tableau par nature : prévisionnel, ",
              "consommé, part consommée, disponible) et, une fois les ",
              "métadonnées chargées, panneau « Informations générales » ",
              "(métadonnées du projet)."
            ),
            tags$ul(
              tags$li(
                "La carte « Premiers pas » liste les fichiers à charger (statut ",
                "vivant) ; elle disparaît une fois les 4 sources chargées."
              ),
              tags$li(
                "Part consommée : rouge au-delà de 100 %, avec une barre ",
                "proportionnelle bornée à 100 %."
              ),
              tags$li(
                "Sans métadonnées : mode partiel (seules les dépenses importées ",
                "sont affichées — ni budget, ni prévisionnel)."
              )
            )
          ),

          tags$hr(class = "aide-sep-guide"),

          tags$div(
            id = "aide-page-vue-annuelle",
            class = "aide-guide-page",
            tags$h3(icon("chart-simple"), " Vue annuelle"),
            tags$p(
              "Le prévisionnel face à la consommation, exercice par exercice : ",
              "un bandeau par année (barres horizontales — prévisionnel vs ",
              "composantes consommées), puis trois tableaux de synthèse."
            ),
            tags$ul(
              tags$li(
                "« Prévisionnel annuel » : répartition budgétaire par nature et ",
                "par année (feuille ", tags$code("repartition"),
                " des métadonnées)."
              ),
              tags$li(
                "« Consommation annuelle » : une ligne par nature, une colonne ",
                "par année ; négatifs en rouge."
              ),
              tags$li(
                "« Consommation par exercice, CFI et eOTP » : consommation ",
                "agrégée par compte, calculée AVANT simplification — les ",
                "reports d'engagement y restent visibles ; le survol de ",
                "« Engagé (non payé) » révèle les valeurs brutes AE/CP des ",
                "fichiers MAP/SIFAC."
              ),
              tags$li(
                "Sans dépense mais avec métadonnées : seul le prévisionnel est ",
                "affiché."
              )
            )
          ),

          tags$hr(class = "aide-sep-guide"),

          tags$div(
            id = "aide-page-depenses",
            class = "aide-guide-page",
            tags$h3(icon("euro-sign"), " Dépenses"),
            tags$p(
              "Toutes les dépenses du projet (métadonnées, MAP, SIFAC) : total, ",
              "composantes, statut, filtres (exercice, nature, CFI, eOTP, ",
              "statut, source, ventilation) et exports."
            ),
            tags$ul(
              tags$li(
                "Le « Total » est un tag coloré portant le statut de la dépense ",
                "(libellé en info-bulle)."
              ),
              tags$li(
                "Cliquez sur le descriptif : la modale de détail affiche montants ",
                "et statut, auxiliaires MAP bruts (AE/CP, blocages), répartition ",
                "par compte et lignes brutes de la source — les colonnes masquées ",
                "du tableau (nature, identifiant, notes) y sont exposées."
              ),
              tags$li(
                "Exports CSV / Excel / ODS : la table COMPLÈTE est exportée ",
                "(colonnes masquées comprises) ; « Imprimer » n'imprime que le ",
                "tableau."
              ),
              tags$li(
                "Simplification MAP : pour les dépenses multi-années de l'outil ",
                "MAP de l'IRD, tout est regroupé sur l'année d'engagement ",
                "initial ; la modale de détail compare avant/après simplification."
              ),
              tags$li(
                "Les dépenses de personnel ne doivent PAS venir de MAP/SIFAC — ",
                "voir « Dépenses de personnel (ressources humaines) »."
              )
            )
          ),

          tags$hr(class = "aide-sep-guide"),

          tags$div(
            id = "aide-page-rubriques",
            class = "aide-guide-page",
            tags$h3(icon("folder"), " Rubriques (configuration)"),
            tags$p(
              "Définition des rubriques budgétaires de la ventilation : chaque ",
              "rubrique a un identifiant (obligatoire et unique), un groupe ",
              "(regroupement dans les tableaux de consommation) et un ",
              "prévisionnel."
            ),
            tags$ul(
              tags$li(
                "Ajout, modification et suppression par bouton de ligne ; la ",
                "suppression est confirmée et les dépenses affectées deviennent ",
                "« non ventilées » (leurs notes libres sont conservées)."
              ),
              tags$li(
                "Renommer un identifiant propage automatiquement le nouveau nom ",
                "aux dépenses déjà affectées."
              ),
              tags$li(
                "Alertes : budget non ventilé, sur-ventilation (somme des ",
                "prévisionnels supérieure au budget), identifiants manquants ou ",
                "en doublon."
              ),
              tags$li(
                "L'état vit en MÉMOIRE pour la session — l'encadré de sauvegarde ",
                "(en début de page) exporte le fichier de ventilation (Excel ou ",
                "ODS), à réimporter dans une session future."
              )
            )
          ),

          tags$hr(class = "aide-sep-guide"),

          tags$div(
            id = "aide-page-affectation",
            class = "aide-guide-page",
            tags$h3(icon("table-cells-large"), " Affectation des dépenses"),
            tags$p(
              "Affectation des dépenses aux rubriques, cellule par cellule ",
              "(édition en place) : filtres (exercice, nature, CFI, eOTP, source, ",
              "recherche) et tableau."
            ),
            tags$ul(
              tags$li(
                "Cliquez sur une cellule « Ventilation » : le sélecteur s'ouvre ",
                "À L'EMPLACEMENT de la cellule ; « — Non ventilée — » retire ",
                "l'affectation. La cellule « Note » s'ouvre sous le texte ",
                "(Entrée ou clic en dehors valide, Échap annule)."
              ),
              tags$li(
                "La page est masquée tant qu'aucune rubrique n'est définie ou ",
                "qu'aucune dépense n'est chargée (rien à affecter)."
              ),
              tags$li(
                "Affectations orphelines (dépense non retrouvée ou rubrique ",
                "inconnue) : CONSERVÉES et rejouées automatiquement quand le ",
                "fichier manquant est chargé ; supprimables uniquement par ",
                "« Tout supprimer » (avec confirmation)."
              ),
              tags$li(
                "L'état en mémoire s'exporte en Excel ou ODS (feuilles ",
                tags$code("configuration"), " et ", tags$code("ventilation"),
                " — format figé)."
              )
            )
          ),

          tags$hr(class = "aide-sep-guide"),

          tags$div(
            id = "aide-page-conso-rubrique",
            class = "aide-guide-page",
            tags$h3(icon("chart-pie"), " Consommation par rubrique"),
            tags$p(
              "La consommation de chaque rubrique face à son prévisionnel : ",
              "graphe en barres horizontales (une facette par rubrique) puis ",
              "deux tableaux — « Consommation du budget » (prévisionnel, ",
              "consommé, part consommée, disponible) et « Consommation ",
              "annuelle » (par année)."
            ),
            tags$ul(
              tags$li(
                "Les rubriques sont regroupées par groupe (ligne de total par ",
                "groupe), puis « NON GROUPÉES » et « Non ventilées »."
              ),
              tags$li(
                "« Non ventilées » = dépenses sans affectation + prévisionnel ",
                "non ventilé (budget des métadonnées moins la somme des ",
                "prévisionnels des rubriques)."
              ),
              tags$li(
                "Les options d'affichage (simplification, exclusion des dépenses ",
                "nulles) s'appliquent, comme dans le tableau des dépenses."
              )
            )
          )
        )
      )
    ),

    # --- Glossaire (chantier H) ----------------------------------------
    # Glossaire COMPLET — déplacé du tiroir (qui ne garde qu'un minimum :
    # Total / Réservé / Engagé / Payé / Bloqué). Définitions des
    # composantes fidèles à la page « Explications » de la v1.
    # TUILE À DEUX COLONNES (demande utilisateur du 26/12/2026) : les
    # 3 groupes coulent en colonnes de texte ; chaque groupe (titre + dl)
    # est un bloc ATOMIQUE (break-inside: avoid — jamais scindé entre
    # les colonnes).
    tags$section(
      id = "aide-glossaire",
      tags$h2(class = "aide-titre-section", icon("book"), " Glossaire"),
      card(
        class = "aide-carte",
        card_body(
          tags$div(
            class = "aide-glossaire-colonnes",
            tags$div(
              tags$p(class = "aide-glossaire-groupe",
                     "Composantes de la dépense"),
              tags$dl(
                tags$dt("Total"),
                tags$dd("Somme de « Réservé » + « Engagé » + « Payé » + « Bloqué »."),
                tags$dt("Réservé"),
                tags$dd(paste0(
                  "Réservation de crédits — typiquement pour des frais de missions à ",
                  "régler ultérieurement ou pour des salaires."
                )),
                tags$dt("Engagé (non payé)"),
                tags$dd(paste0(
                  "Engagement de crédits qui ne sont pas encore payés (par exemple ",
                  "une commande non livrée). Techniquement : AE consommés − CP ",
                  "consommés − blocages de fonds (fichiers MAP/SIFAC)."
                )),
                tags$dt("Payé"),
                tags$dd("La somme a été payée au fournisseur / bénéficiaire (CP consommés)."),
                tags$dt("Bloqué"),
                tags$dd(paste0(
                  "Blocage de fonds — peut arriver notamment lors de missions en fin ",
                  "d'année. Cette somme n'a pas été payée mais ne peut plus être ",
                  "engagée : il faut contacter les services financiers pour demander ",
                  "un déblocage."
                )),
                tags$dt("Disponible"),
                # NB : PAS de paste0() — il coercerait tags$code() en chaîne
                # (markup HTML échappé, affiché LITTÉREMENT) ; les enfants
                # successifs de tags$dd sont rendus dans l'ordre.
                tags$dd(
                  "Budget moins la somme des consommations. Retire aussi les ",
                  "réservations saisies dans la feuille ",
                  tags$code("autres_depenses"),
                  " (voir « Formats des fichiers »)."
                )
              )
            ),

            tags$div(
              tags$p(class = "aide-glossaire-groupe", "Sources et fichiers"),
              tags$dl(
                tags$dt("Métadonnées"),
                tags$dd(paste0(
                  "Fichier du projet (nom, porteur, budget, répartition, personnel, ",
                  "autres dépenses) — facultatif."
                )),
                tags$dt("MAP"),
                tags$dd(paste0(
                  "Outil de gestion des dépenses de l'IRD ; dépenses multi-années ",
                  "regroupées sur l'année d'engagement initial (présentation simplifiée)."
                )),
                tags$dt("SIFAC"),
                tags$dd(paste0(
                  "Outil de gestion financière de l'IRD ; plusieurs lignes par n° de ",
                  "flux. Réservations, blocages et personnel non identifiés — voir ",
                  "« Formats des fichiers » (limites de l'import)."
                )),
                tags$dt("Ventilation"),
                tags$dd(paste0(
                  "Affectation des dépenses aux rubriques budgétaires (fichier ",
                  "importé ou généré par l'application)."
                ))
              )
            ),

            tags$div(
              tags$p(class = "aide-glossaire-groupe", "Sigles et colonnes"),
              tags$dl(
                tags$dt("AE / CP consommés"),
                tags$dd(paste0(
                  "AE = autorisations d'engagement, CP = crédits de paiements. ",
                  "Valeurs brutes des fichiers MAP/SIFAC (engagements et paiements) ",
                  "— exposées dans la modale de détail d'une dépense et en ",
                  "info-bulle sur « Engagé (non payé) »."
                )),
                tags$dt("CFI"),
                tags$dd(paste0(
                  "Code du centre de financement (MAP : « CF - Code » ; SIFAC : ",
                  "« Centre fin. ») — clé de suivi budgétaire."
                )),
                tags$dt("eOTP"),
                tags$dd(paste0(
                  "Code d'élément d'OTP (MAP : « eOTP : Code » ; SIFAC : « Elément ",
                  "d'OTP ») — clé de suivi budgétaire."
                )),
                tags$dt("PPE"),
                tags$dd(paste0(
                  "Provision pour pertes d'emploi — non incluse dans les exports MAP ",
                  "(voir « Dépenses de personnel (ressources humaines) »)."
                ))
              )
            )
          )
        )
      )
    ),

    # --- Options ----------------------------------------------------
    tags$section(
      id = "aide-options",
      card(
        class = "aide-carte",
        card_header(tags$span(icon("sliders"), " Options")),
        card_body(
          tags$ul(
            tags$li(
              tags$strong("Simplification des dépenses"), " (actif par défaut) — ",
              "évite les engagements négatifs liés aux exercices précédents : ",
              "elle peut modifier la décomposition entre « engagé », « payé » ",
              "et « bloqué », sans effet sur le montant consommé (le total ",
              "de chaque dépense reste inchangé). Les reports d'engagement ",
              "d'une année sur l'autre (engagements négatifs) sont ainsi ",
              "neutralisés."
            ),
            tags$li(
              tags$strong("Exclure les dépenses nulles"), " — masque les lignes ",
              "dont toutes les composantes (réservé, engagé, payé, bloqué) sont ",
              "nulles (à un demi-centime près)."
            )
          ),
          tags$p(
            class = "aide-note",
            icon("circle-info"),
            " Les options modifient la présentation des dépenses (tableaux, ",
            "graphes et exports) — jamais les fichiers sources chargés."
          )
        )
      )
    ),

    # --- Logiciel (ex-pied de page — décision O3) -------------------
    tags$div(
      class = "aide-logiciel",
      icon("code-branch"),
      tags$span(
        "Propulsé par ",
        tags$a(href = repo_tbb, "TBB", target = "_blank", rel = "noopener"),
        " · Code source sur ",
        tags$a(href = repo_tbb, "GitHub", target = "_blank", rel = "noopener"),
        " · ",
        tags$a(href = "../v1/", title = "Ouvrir TBB v1 (flexdashboard)",
               "TBB v1")
      )
    )
  )
}

# --- Navbar : disponibilité des onglets selon les fichiers chargés ----
# (décision utilisateur du 26/12/2026) : au démarrage, seuls « Synthèse »
# et « Aide » sont accessibles ; les autres entrées dépendent des sources
# chargées. Critère « au moins un fichier valide » par source — celui de
# la checklist « Premiers pas ». Le calcul est une FONCTION PURE
# (testable hors session) ; le reactive `nav_dispo` l'applique aux puces
# d'import et l'état est envoyé au client par message personnalisé
# « nav_visibilite » (gestionnaire JS dans le <head>, cf. UI). Les
# identifiants de panneaux bslib étant aléatoires, le JS cible les onglets
# par leur TITRE (convention déjà employée pour le suivi d'onglet actif).
nav_dispo_calc <- function(metas_ok, map_ok, sifac_ok, vent_ok,
                           rubriques_ok = FALSE, depenses_ok = FALSE) {
  sources_depenses <- metas_ok || map_ok || sifac_ok
  ventilation <- vent_ok || sources_depenses
  c(
    conso       = sources_depenses,   # Vue annuelle (le prévisionnel des
                                      # métadonnées suffit — décision du
                                      # 26/12/2026 : « prévisionnel seul
                                      # affiché »)
    # Dépenses (onglet « Détail des dépenses » renommé le 26/12/2026) —
    # MASQUÉ quand il n'y a AUCUNE dépense (décision utilisateur du
    # 26/12/2026) : `depenses_ok` = au moins une ligne dans le tableau
    # intermédiaire (toute source : métadonnées / MAP / SIFAC). Critère
    # STABLE (avant options « exclure les dépenses nulles » /
    # « simplification AE » — l'onglet ne disparaît pas au survol d'une
    # option). Si aucune dépense, la page serait vide : mieux vaut la
    # masquer (la Synthèse et la Vue annuelle restent).
    detail      = depenses_ok,
    ventilation = ventilation,        # Menu « Ventilation »
                                      # (E4 : 3 sous-pages)
    # « Affectation des dépenses » — MASQUÉ quand aucune catégorie de
    # ventilation n'est définie OU quand il n'y a AUCUNE dépense
    # (décisions utilisateur du 26/12/2026) : `rubriques_ok` = au moins
    # une rubrique (identifiant non vide) dans l'état de ventilation
    # (fichier importé ou rubriques créées dans l'app) ; `depenses_ok` =
    # au moins une dépense (cf. « Dépenses » — rien à affecter sans
    # dépense). Clé DISTINCTE de « ventilation » (les deux autres
    # sous-pages gardent la clé commune).
    affectation = ventilation && rubriques_ok && depenses_ok
  )
}

# Pied de la modale de détail d'une dépense (E5.4) : bouton « Imprimer »
# — IMPRESSION NAVIGATEUR (note utilisateur du 26/12/2026 : « télécharger
# le contenu de cette modale en PDF » ; fenêtre dédiée — cf.
# imprimer_modale dans tags$head : contenu cloné + CSS de l'app, puis
# choix de l'impression dans la fenêtre du navigateur — orientation LAISSÉE
# AU CHOIX de l'utilisateur, aucun format forcé). AUCUN passage serveur ni
# compilation (la compilation Quarto/Typst du rapport global, elle,
# reste un downloadHandler — cf. output$rapport_pdf). Libellé et icône
# « Imprimer » alignés sur les autres boutons d'impression de l'app.
# Bouton « Fermer » COMPACT (btn-sm — décision utilisateur du 26/12/2026).
# Helper PUR (testable — le pied est construit dans un observeEvent Shiny).
pied_modale_depense <- function() {
  tagList(
    tags$button(
      type = "button",
      class = "btn btn-sm btn-outline-secondary",
      onclick = "imprimer_modale()",
      icon("print"),
      " Imprimer"
    ),
    tags$button(
      type = "button",
      class = "btn btn-sm btn-outline-secondary modale-fermer-bas",
      "data-bs-dismiss" = "modal",
      "Fermer"
    )
  )
}

# --- UI ------------------------------------------------------------
ui <- tagList(
  tags$head(
    # Favicon provisoire (le logo TBB définitif est à trancher en D.0)
    tags$link(rel = "icon", type = "image/svg+xml", href = "brand/favicon.svg"),
    # Polices auto-hébergées (servies depuis v2/www/fonts/)
    tags$link(rel = "stylesheet", type = "text/css", href = "fonts/fonts.css"),
    tags$style(HTML(css_tbb)),
    # Suivi de l'ONGLET ACTIF (tiroir d'aide contextuel — onboarding O4) :
    # bslib::page_navbar n'expose pas l'onglet actif comme input Shiny ; on
    # l'alimente nous-mêmes. Les identifiants de panneaux bslib étant
    # aléatoires par session, la clé est le TITRE de l'onglet (lien
    # role="tab", texte net — les nav_panel n'ont pas d'icône). Hooks :
    #   - « shown.bs.tab » (Bootstrap 5, événement natif qui remonte) à chaque
    #     changement d'onglet ;
    #   - détection INITIALE sur « shiny:connected » ET window « load » :
    #     Bootstrap pose la classe .active après le connexion Shiny, donc un
    #     seul hook peut manquer le premier affichage (le serveur prend alors
    #     le défaut « Synthèse » — cf. output$aide_contextuelle).
    tags$script(HTML("
      (function() {
        function envoyer(onglet) {
          if (typeof Shiny !== 'undefined' && Shiny.setInputValue) {
            Shiny.setInputValue('onglet_actif', onglet, {priority: 'event'});
          }
        }
        function titre(el) {
          return ((el && el.textContent) || '').replace(/\\s+/g, ' ').trim();
        }
        function initial() {
          var actif = document.querySelector(\".navbar [role='tab'].active\");
          if (actif) envoyer(titre(actif));
        }
        document.addEventListener('shown.bs.tab', function(e) {
          var el = e.target;
          if (el && el.getAttribute('role') === 'tab') envoyer(titre(el));
        });
        document.addEventListener('shiny:connected', initial);
        window.addEventListener('load', initial);
      })();
    ")),
    # Renvoi vers une ANCRE de l'onglet « Aide » (chantier H — liens du
    # tiroir « ? », sommaire de la page Aide, lien « Premiers pas ») :
    # bascule sur l'onglet Aide (clé = TITRE, les ids bslib étant aléatoires
    # — même mécanisme que le script ci-dessus) PUIS défilement vers
    # l'ancre. Si l'onglet Aide est déjà actif : défilement seul.
    # Le défilement vise .tab-content (fillable = TRUE — cf. css_tbb).
    tags$script(HTML("
      window.tbb_aller_aide = function(ancre) {
        function scroller() {
          var el = ancre ? document.getElementById(ancre) : null;
          if (el && el.scrollIntoView) {
            el.scrollIntoView({behavior: 'smooth', block: 'start'});
          }
        }
        var onglets = document.querySelectorAll(\".navbar [role='tab']\");
        var aide = null;
        for (var i = 0; i < onglets.length; i++) {
          var t = ((onglets[i].textContent) || '').replace(/\\s+/g, ' ').trim();
          if (t === 'Aide') { aide = onglets[i]; break; }
        }
        if (!aide) return false;
        if (aide.classList.contains('active')) {
          scroller();
        } else {
          var handler = function(e) {
            if (e.target === aide) {
              aide.removeEventListener('shown.bs.tab', handler);
              window.setTimeout(scroller, 60);
            }
          };
          aide.addEventListener('shown.bs.tab', handler);
          aide.click();
        }
        return false;
      };
    ")),
    # Formulaire rubrique (modale) — deux scripts délégués (décision
    # utilisateur du 26/12/2026) : l'input vit dans une modale RECRIÉE à
    # chaque ouverture, d'où l'écoute DÉLÉGUÉE à document.
    #  1. Identifiant : transformation À LA VOLÉE en snake_case —
    #     minuscules, sans accents (NFD + suppression des diacritiques),
    #     séquences de caractères non [a-z0-9] -> UN seul underscore.
    #     Le caret est conservé (position bornée à la nouvelle longueur).
    #     Sans effet si la valeur est déjà un slug (pas de saut de caret).
    #  2. Groupe : suggestions (datalist HTML5 #vent_cfg_groupes_list,
    #     rendu dans la modale avec les groupes existants) associées au
    #     champ à l'affichage de la modale — la saisie Libre d'un nouveau
    #     groupe reste possible (datalist = suggestions, pas contrainte).
    #  3. Prévisionnel (décision utilisateur du 26/12/2026) : à la sortie
    #     du champ (focusout), normalisation de la saisie — virgule OU
    #     point décimal, séparateurs de milliers (espaces) ignorés — puis
    #     formatage à DEUX décimales. La grammaire reprend
    #     lire_montant_saisi (serveur) ; une saisie invalide n'est PAS
    #     reformattée (le serveur la signalera à l'enregistrement).
    tags$script(HTML("
      (function() {
        document.addEventListener('input', function(e) {
          var el = e.target;
          if (!el || el.id !== 'vent_cfg_id') return;
          var brut = el.value;
          var slug = brut.toLowerCase();
          if (typeof slug.normalize === 'function')
            slug = slug.normalize('NFD').replace(/[\\u0300-\\u036f]/g, '');
          slug = slug.replace(/[^a-z0-9]+/g, '_');
          if (slug !== brut) {
            var debut = el.selectionStart;
            var fin = el.selectionEnd;
            el.value = slug;
            try {
              el.setSelectionRange(
                Math.min(debut == null ? slug.length : debut, slug.length),
                Math.min(fin == null ? slug.length : fin, slug.length));
            } catch (err) { /* ignoré */ }
          }
        });
        document.addEventListener('shown.bs.modal', function() {
          var inp = document.getElementById('vent_cfg_groupe');
          if (inp) inp.setAttribute('list', 'vent_cfg_groupes_list');
        });
        document.addEventListener('focusout', function(e) {
          var el = e.target;
          if (!el || el.id !== 'vent_cfg_previsionnel') return;
          var v = (el.value || '').trim();
          if (v === '') return;
          var v2 = v.replace(/\\s/g, '');
          var virg = (v2.match(/,/g) || []).length;
          if (virg > 1) return;
          if (virg === 1)
            v2 = v2.replace(/\\./g, '').replace(',', '.');
          if (/^-?(\\d+\\.?\\d*|\\.\\d+)$/.test(v2)) {
            var x = parseFloat(v2);
            if (!isNaN(x)) el.value = x.toFixed(2);
          }
        });
      })();
    ")),
    # Édition EN PLACE des cellules « Ventilation » / « Note » de la
    # table d'affectation (décision utilisateur du 26/12/2026 — remplace
    # la modale « Affecter » et l'affectation par lot) : le clic sur une
    # cellule (rendue par creer_cellule_edition_affectation /
    # creer_cellule_edition_note — classes .cellule-edition + data-*)
    # ouvre un contrôle (select des rubriques / textarea de note)
    # positionné en coordonnées de viewport (.edition-cellule, FIXED —
    # ajouté à <body>, ancrage calculé dans afficher ; la cellule est
    # marquée par .cellule-edition-ouverte).
    # Un seul contrôle ouvert à la fois ; clic en dehors et Échap
    # ferment (Échap sur la note = ANNULER sans enregistrer) ; Entrée
    # (sans Maj) valide la note ; la perte de focus valide aussi la
    # note (le clic sur une autre cellule enchaîne : blur → validation
    # → ouverture de la nouvelle cellule). Les valeurs partent à
    # Shiny par Shiny.setInputValue priorité « event »
    # (input$vent_cellule_affectation / input$vent_cellule_note —
    # listes {id, valeur|note}, état clée par id_depense).
    # Les choix du select (rubriques) voyagent par message personnalisé
    # « vent_rubriques_choix » (serveur : observe sur la configuration
    # normalisée) — même mécanisme que « nav_visibilite » (un premier
    # envoi éventuellement perdu est sans risque : la configuration ne
    # devient non vide qu'après un import, client déjà connecté).
    tags$script(HTML("
      (function() {
        var ouvert = null;    /* {td, wrap} — contrôle actuellement ouvert */
        var annuler = false;  /* Échap pressé : ne pas enregistrer au blur */
        window.__ventRubriques = [];

        function fermer() {
          if (!ouvert) return;
          var w = ouvert.wrap, t = ouvert.td;
          ouvert = null;
          /* DEFENSIF : le DOM peut avoir été REMPLACÉ entre-temps par
             le re-rendu de reactable (changement de données / filtres) —
             le nœud peut être détaché ou réarrangé par la
             réconciliation React ; un removeChild dans cet état lève
             NotFoundError (constat en validation navigateur : blur du
             textarea déclenché par le remplacement du DOM). */
          if (w && w.parentNode) {
            try { w.parentNode.removeChild(w); } catch (e) { /* déjà retiré */ }
          }
          if (t && t.classList) {
            try { t.classList.remove('cellule-edition-ouverte'); } catch (e) {}
          }
        }

        /* Bord DROIT (décision utilisateur du 26/12/2026) — NOTES
           (textarea) : la colonne « Notes » est TOUT À DROITE de la
           table d'affectation — un contrôle débordait de la fenêtre.
           Si la cellule est près du bord droit (seuil : largeur
           MAXIMALE du contrôle 340 px + 8 px de marge), la bordure
           DROITE du contrôle est alignée sur la bordure droite de la
           cellule (calculé dans afficher). NE s'applique PAS au select
           de rubrique (ancré coin haut gauche sur la cellule). */
        function versLaDroite(td) {
          var r = td.getBoundingClientRect();
          return r.right + 348 > document.documentElement.clientWidth;
        }

        /* Le contrôle est ajouté à <body> (PAS à la cellule) et
           positionné en coordonnées de VIEWPORT (position: FIXED) :
           il s'ouvre À L'EMPLACEMENT de la cellule cliquée et ne se
           déplace PAS au défilement — ni le défilement horizontal de
           la table dans .rt-table (qui rognerait tout contrôle ancré
           dans la cellule près du bord droit), ni le défilement
           vertical de la page ; il se ferme au clic en dehors / Échap.
           Ancrages (décisions utilisateur du 26/12/2026) : « select »
           (rubrique de ventilation) — le coin HAUT GAUCHE du contrôle
           sur le coin haut gauche de la cellule (le contrôle recouvre
           la cellule) ; « note » — SOUS le TEXTE cliquable (pas sous la
           cellule entière, qui peut être très haute), bord DROIT aligné
           sur le bord droit de la cellule si elle est près du bord
           droit de la fenêtre. */
        function afficher(td, wrap, type, lien) {
          fermer();
          td.classList.add('cellule-edition-ouverte');
          document.body.appendChild(wrap);
          var r = td.getBoundingClientRect();
          var rs = lien.getBoundingClientRect();
          var w = wrap.offsetWidth;
          var top;
          var left;
          if (type === 'select') {
            top = r.top;
            left = r.left;
          } else {
            top = rs.bottom;
            left = versLaDroite(td) ? r.right - w : r.left;
          }
          /* Bridage à la fenêtre (marge 8 px) : si le contrôle est plus
             large que l'espace disponible à droite de son ancrage, on
             réduit sa largeur maximale (la liste déroulante NATIVE
             s'affiche pleine largeur quelle que soit la largeur du
             contrôle fermé — aucune perte de lisibilité des intitulés
             de rubriques). */
          var lim = document.documentElement.clientWidth - 8;
          if (left + w > lim) {
            wrap.style.minWidth = '0';
            wrap.style.maxWidth = Math.max(lim - left, 120) + 'px';
            w = wrap.offsetWidth;
            if (left + w > lim) left = Math.max(8, lim - w);
          }
          wrap.style.top = top + 'px';
          wrap.style.left = left + 'px';
          ouvert = {td: td, wrap: wrap};
        }

        function option(sel, v, l) {
          var o = document.createElement('option');
          o.value = v;
          o.textContent = l;
          sel.appendChild(o);
        }

        function iconfa(nom) {
          var i = document.createElement('i');
          i.className = 'fas ' + nom;
          i.setAttribute('aria-hidden', 'true');
          return i;
        }

        /* En-tête du contrôle (décision utilisateur du 26/12/2026) :
           rappel de l'identifiant de la dépense (le contrôle est FIXED
           — il ne suit pas la cellule au défilement — l'identifiant
           confirme la cible ; ellipse + infobulle native) et boutons
           d'action : croix (fermer sans enregistrer — select ET note)
           et, si `onValider` est fourni (note), coche (enregistrer à
            la souris). Boutons de type button + stopPropagation (ne
           pas déclencher la délégation du document). */
        function creerEntete(id, onFermer, onValider) {
          var ent = document.createElement('div');
          ent.className = 'edition-entete';
          var rap = document.createElement('span');
          rap.className = 'edition-id';
          rap.textContent = id;
          rap.title = 'Dépense : ' + id;
          ent.appendChild(rap);
          var bx = document.createElement('button');
          bx.type = 'button';
          bx.className = 'edition-btn';
          bx.title = 'Fermer sans enregistrer (Échap ou clic en dehors)';
          bx.setAttribute('aria-label', 'Fermer sans enregistrer');
          bx.appendChild(iconfa('fa-xmark'));
          bx.addEventListener('click', function(ev) {
            ev.stopPropagation();
            onFermer();
          });
          ent.appendChild(bx);
          if (onValider) {
            var bv = document.createElement('button');
            bv.type = 'button';
            bv.className = 'edition-btn edition-btn-valider';
            bv.title = 'Enregistrer la note (Entrée ou clic en dehors)';
            bv.setAttribute('aria-label', 'Enregistrer la note');
            bv.appendChild(iconfa('fa-check'));
            bv.addEventListener('click', function(ev) {
              ev.stopPropagation();
              onValider();
            });
            ent.appendChild(bv);
          }
          return ent;
        }

        function ouvrirAffectation(td, lien, id, valeur) {
          var wrap = document.createElement('div');
          wrap.className = 'edition-cellule';
          wrap.appendChild(
            creerEntete(id, function() { fermer(); }, null));
          var sel = document.createElement('select');
          sel.className = 'form-select form-select-sm';
          option(sel, '', '— Non ventilée —');
          (window.__ventRubriques || []).forEach(function(c) {
            option(sel, c.v, c.l);
          });
          sel.value = valeur || '';
          if (valeur && sel.value !== valeur) {
            /* Rubrique courante absente de la configuration (orpheline
               — E4.5) : option dédiée, rien n'est perdu. */
            option(sel, valeur, '[' + valeur + '] (rubrique inconnue)');
            sel.value = valeur;
          }
          sel.addEventListener('change', function() {
            Shiny.setInputValue('vent_cellule_affectation',
              {id: id, valeur: sel.value}, {priority: 'event'});
            fermer();
          });
          wrap.appendChild(sel);
          afficher(td, wrap, 'select', lien);
          sel.focus();
        }

        function ouvrirNote(td, lien, id, note) {
          annuler = false;
          /* Un seul envoi par ouverture : la validation peut être
             appelée deux fois dans certains chemins (clic sur la coche
             + blur de la textarea à la fermeture du contrôle) — un
             doublon n'est pas nuisible côté serveur mais salit le
             flux ; ce drapeau le coupe. */
          var envoye = false;
          var wrap = document.createElement('div');
          wrap.className = 'edition-cellule';
          /* En-tête : identifiant + croix (fermer SANS enregistrer) +
             coche (enregistrer à la souris). `validerNote` est une
             déclaration de fonction (hissée) — utilisable ici. */
          wrap.appendChild(creerEntete(
            id,
            function() { annuler = true; fermer(); },
            validerNote));
          var ta = document.createElement('textarea');
          ta.className = 'form-control form-control-sm';
          ta.rows = 2;
          ta.placeholder = 'Note libre…';
          ta.value = note || '';
          function validerNote() {
            if (annuler || envoye) return;
            /* DOM remplacé entre-temps (re-rendu reactable) : la note
               n'est PAS renvoyée — la cellule n'existe plus et un envoi
               créerait une affectation fantôme (voire une orpheline si
               l'id a disparu des dépenses). */
            if (!ta.isConnected) return;
            Shiny.setInputValue('vent_cellule_note',
              {id: id, note: ta.value}, {priority: 'event'});
            envoye = true;
            fermer();
          }
          ta.addEventListener('keydown', function(ev) {
            if (ev.key === 'Escape') {
              annuler = true;
              fermer();
            } else if (ev.key === 'Enter' && !ev.shiftKey) {
              ev.preventDefault();
              validerNote();
            }
          });
          ta.addEventListener('blur', function(e) {
            /* Le focus passe-t-il vers un bouton du contrôle (croix /
               coche) ? L'action est portée par le bouton — sinon le
               blur enregistrerait AVANT le clic (la croix, qui ne doit
               rien enregistrer, serait inopérante). */
            if (e.relatedTarget && wrap.contains(e.relatedTarget))
              return;
            validerNote();
          });
          wrap.appendChild(ta);
          afficher(td, wrap, 'note', lien);
          ta.focus();
          ta.setSelectionRange(ta.value.length, ta.value.length);
        }

        /* Clic délégué : ouverture d'une cellule (bascule si la même
           cellule est re-cliquée) ; fermeture sur clic en dehors.
           NB : reactable rend ses cellules en DIV (rt-td), PAS en <td>
           — le closest doit cibler .rt-td (repli <td> pour une table
           HTML classique). */
        document.addEventListener('click', function(e) {
          var lien = e.target.closest('.cellule-edition');
          if (lien) {
            e.preventDefault();
            var td = lien.closest('.rt-td') || lien.closest('td');
            if (!td) return;
            if (ouvert && ouvert.td === td) {
              fermer();
              return;
            }
            annuler = false;
            var id = lien.getAttribute('data-id') || '';
            if (lien.classList.contains('cellule-edition-vent'))
              ouvrirAffectation(td, lien, id,
                                lien.getAttribute('data-valeur') || '');
            else
              ouvrirNote(td, lien, id, lien.getAttribute('data-note') || '');
            return;
          }
          if (ouvert && !e.target.closest('.edition-cellule'))
            fermer();
        });

        /* Choix du select (rubriques) — message personnalisé serveur. */
        function enregistrer() {
          if (typeof Shiny !== 'undefined' && Shiny.addCustomMessageHandler) {
            Shiny.addCustomMessageHandler('vent_rubriques_choix',
              function(etat) {
                window.__ventRubriques = (etat && etat.choix) || [];
              });
            return true;
          }
          return false;
        }
        if (!enregistrer())
          document.addEventListener('DOMContentLoaded', enregistrer);
      })();
    ")),
    # Impression SEULEMENT d'un tableau (bouton « Imprimer » — décision
    # utilisateur du 26/12/2026) : `selecteur` est le conteneur du tableau
    # (ex. « #depenses_table »). Ouvre une nouvelle fenêtre ne contenant que
    # la table reactable + les feuilles de style de l'application, puis lance
    # l'impression une fois les styles chargés.
    # LE CLONE EST LE WRAPPER « .Reactable » (et non .rt-table seul) : les
    # règles CSS de reactable sont scopées « .Reactable … » (largeur 100 %,
    # mise en page flex de .rt-table/.rt-thead/.rt-tbody/.rt-tr). Cloner la
    # table seule ferait perdre ce style (table empilée, largeur non résolue).
    # Largeur imposée à 100 % de la page d'impression (décision utilisateur).
    # LES DEUX TYPES DE FEUILLES SONT COPIÉS : les <link rel=stylesheet>
    # (reactable, bslib, polices — href déjà absolu via .href) ET les
    # <style> inline (css_tbb, injecté via tags$style) — sans ces derniers,
    # les règles à base de classes seraient perdues à l'impression (ex.
    # .badge-statut : padding + coins arrondis des tags de statut, constat
    # utilisateur du 26/12/2026). Les surcharges propres à l'impression
    # (marge, print-color-adjust, largeur) sont ajoutées APRÈS pour l'emporter.
    # Replis : pas de table rendue ou fenêtre popup bloquée → impression
    # navigateur de toute la page (comportement précédent).
    # ⚠ PIÈGE SHINY SERVER (bug de prod du 26/12/2026) : ne JAMAIS écrire
    # de littéral « </head> » (ni « </body> ») dans ces scripts inline —
    # Shiny Server injecte son client JS (sockjs, shiny-server-client) avant
    # la PREMIÈRE occurrence de « </head> » dans la réponse HTML : l'injection
    # tombait DANS la chaîne document.write ci-dessous, le « </script> » du
    # script injecté fermait le script en avance → erreur de syntaxe JS
    # (fonctions indéfinies) ET JS restant AFFICHÉ EN TEXTE sur la page.
    # Inobservable en local (shiny::runApp n'injecte rien). D'où les
    # « <\/head> » / « <\/body> » : la valeur JS reste « </head> » /
    # « </body> », mais le parser HTML (et Shiny Server) n'y voient plus de
    # balise fermante. (Dans le source R, écrire « <\\/head> » : R rejette
    # « \/ » non échappé dans une chaîne.)
    tags$script(HTML("
      function imprimer_tableau(selecteur) {
        var table = document.querySelector(selecteur + ' .rt-table');
        if (!table) { window.print(); return; }
        var zone = table.closest('.Reactable') || table;
        var w = window.open('', '_blank');
        if (!w) { window.print(); return; }
        var tete = '<meta charset=\"utf-8\"><title>Tableau — impression</title>';
        var liens = document.querySelectorAll(\"link[rel='stylesheet']\");
        for (var i = 0; i < liens.length; i++) {
          tete += '<link rel=\"stylesheet\" href=\"' + liens[i].href + '\">';
        }
        var styles = document.querySelectorAll('style');
        for (var j = 0; j < styles.length; j++) {
          tete += '<style>' + styles[j].innerHTML + '</style>';
        }
        tete += '<style>body { margin: 1.2rem; }' +
                ' * { -webkit-print-color-adjust: exact; print-color-adjust: exact; }' +
                ' .Reactable { width: 100%; }' +
                ' .rt-table { font-size: 12px; }</style>';
        w.document.open();
        w.document.write('<!DOCTYPE html><html><head>' + tete +
                         '<\\/head><body>' + zone.outerHTML + '<\\/body></html>');
        w.document.close();
        var lance = false;
        var lancer = function() {
          if (lance) return;
          lance = true;
          setTimeout(function() {
            try { w.focus(); w.print(); } catch (e) { /* ignoré */ }
          }, 150);
        };
        w.addEventListener('load', lancer);
        setTimeout(lancer, 2500);   /* filet : si « load » ne se déclenche pas */
      }

      /* Impression SEULEMENT de la modale de détail d'une dépense (E5.4 —
         note utilisateur du 26/12/2026 : « télécharger le contenu de cette
         modale en PDF »). MÊME mécanisme qu'imprimer_tableau (fenêtre
         dédiée : contenu cloné + <link> ET <style> de l'app, puis
         window.print()) — l'UTILISATEUR choisit ensuite le format
         d'impression (orientation, marges) dans la fenêtre du navigateur :
         AUCUN format forcé (décision utilisateur du 26/12/2026 — le
         « size: A4 landscape » initial est retiré). AUCUN passage serveur
         (RGPD : la donnée ne quitte pas le navigateur). Différences avec
         l'impression d'un tableau :
         - le clone est le wrapper .modale-detail (tables HTML simples —
           PAS de reactable dans la modale, donc rien à ré-initialiser) ;
         - la croix de fermeture (.modale-fermer-haut) est RETIRÉE du clone
           (et masquée par CSS — double filet) ;
         - débordement visible : les tables brutes (toutes les colonnes du
           fichier MAP/SIFAC) sont défilantes à l'écran (.modale-defile) —
           à l'impression, on les déploie plutôt que de les rogner. */
      function imprimer_modale() {
        var detail = document.querySelector('.modale-detail');
        if (!detail) { window.print(); return; }
        var w = window.open('', '_blank');
        if (!w) { window.print(); return; }
        var tete = '<meta charset=\"utf-8\"><title>Détail de la dépense — impression</title>';
        var liens = document.querySelectorAll(\"link[rel='stylesheet']\");
        for (var i = 0; i < liens.length; i++) {
          tete += '<link rel=\"stylesheet\" href=\"' + liens[i].href + '\">';
        }
        var styles = document.querySelectorAll('style');
        for (var j = 0; j < styles.length; j++) {
          tete += '<style>' + styles[j].innerHTML + '</style>';
        }
        var clone = detail.cloneNode(true);
        var croix = clone.querySelectorAll('.modale-fermer-haut');
        for (var k = 0; k < croix.length; k++) { croix[k].remove(); }
        tete += '<style>body { margin: 1rem; }' +
                ' * { -webkit-print-color-adjust: exact; print-color-adjust: exact; }' +
                '.modale-detail { width: 100% !important; max-width: none !important; }' +
                '.modale-defile { overflow: visible !important; }' +
                '.modale-fermer-haut, .modale-fermer-bas { display: none !important; }</style>';
        w.document.open();
        w.document.write('<!DOCTYPE html><html><head>' + tete +
                         '<\\/head><body>' + clone.outerHTML + '<\\/body></html>');
        w.document.close();
        var lance = false;
        var lancer = function() {
          if (lance) return;
          lance = true;
          setTimeout(function() {
            try { w.focus(); w.print(); } catch (e) { /* ignoré */ }
          }, 150);
        };
        w.addEventListener('load', lancer);
        setTimeout(lancer, 2500);   /* filet : si « load » ne se déclenche pas */
      }
    ")),
    # Visibilité des entrées de la navbar selon les fichiers chargés
    # (serveur : nav_dispo / nav_dispo_calc — message personnalisé
    # « nav_visibilite »). Clé = TITRE de l'onglet (ids bslib aléatoires,
    # convention déjà employée pour l'onglet actif). « Synthèse » et
    # « Aide » ne sont jamais masquées ; un menu déroulant dont toutes
    # les entrées sont masquées est également masqué ; si l'onglet actif
    # vient d'être masqué, retour automatique sur « Synthèse ».
    # Défaut (avant le premier message du serveur) : navbar minimale —
    # état initial correct quand aucune source n'est chargée.
    tags$script(HTML("
      (function() {
        var CLES = {
          'Vue annuelle': 'conso',
          'Dépenses': 'detail',
          'Rubriques (configuration)': 'ventilation',
          'Affectation des dépenses': 'affectation',
          'Consommation par rubrique': 'ventilation'
        };
        function titre(el) {
          return ((el && el.textContent) || '').replace(/\\s+/g, ' ').trim();
        }
        function appliquer(etat) {
          etat = etat || {};
          document.querySelectorAll(\".navbar a[role='tab']\").forEach(function(a) {
            var cle = CLES[titre(a)];
            if (!cle) return;   /* Synthèse, Aide : jamais masquées */
            var li = a.closest('li');
            if (li) li.style.display = etat[cle] ? '' : 'none';
          });
          /* Menus déroulants sans entrée visible : masquer le menu */
          document.querySelectorAll('.navbar li.dropdown').forEach(function(dd) {
            var items = dd.querySelectorAll('ul.dropdown-menu li');
            var visible = false;
            items.forEach(function(li) {
              if (li.style.display !== 'none') visible = true;
            });
            dd.style.display = visible ? '' : 'none';
          });
          /* Onglet actif masqué -> retour sur « Synthèse » */
          var actif = document.querySelector(\".navbar a[role='tab'].active\");
          var liActif = actif && actif.closest('li');
          if (liActif && liActif.style.display === 'none') {
            var synthese = null;
            document.querySelectorAll(\".navbar a[role='tab']\").forEach(function(a) {
              if (!synthese && titre(a) === 'Synthèse') synthese = a;
            });
            if (synthese) synthese.click();
          }
        }
        function enregistrer() {
          if (typeof Shiny !== 'undefined' && Shiny.addCustomMessageHandler) {
            Shiny.addCustomMessageHandler('nav_visibilite', function(etat) {
              appliquer(etat);
            });
            return true;
          }
          return false;
        }
        if (!enregistrer())
          document.addEventListener('DOMContentLoaded', enregistrer);
        document.addEventListener('DOMContentLoaded', function() {
          appliquer({});   /* défaut : navbar minimale */
        });
      })();
    "))
  ),
  page_navbar(
    theme          = theme_tbb,
    title          = tags$span(
      class = "marque-tbb",
      # Logo TBB — variante navbar (carré crème, sigle pétrole) : le carré
      # pétrole du monogramme canonique se fondrait dans la navbar pétrole.
      # Canonique (carré pétrole) : v2/www/brand/logo.svg + favicon.svg.
      tags$img(src = "brand/logo-navbar.svg", class = "marque-logo", alt = "TBB"),
      # Nom REACTIF : nom du projet (métadonnées chargées) à défaut «
      # Tableau de Bord Budgétaire » (output$marque_nom).
      uiOutput("marque_nom")
    ),
    window_title   = "TBB — Tableau de Bord Budgétaire",
    lang           = "fr",
    id             = "page",
    fillable       = TRUE,
    sidebar        = sidebar_tbb,
    # Panneau du tiroir d'aide : hors du <nav> (voir commentaire sur
    # tiroir_aide) — `header` est rendu dans le body, sous la navbar.
    header         = tiroir_aide,
    # Pied de page SUPPRIMÉ (décision onboarding O3) : la mention
    # logiciel/GitHub est reportée dans l'onglet « Aide ».
    navbar_options = navbar_options(bg = "#003d4c"), # pétrole
    # Menus (gauche) — « Synthèse », « Vue annuelle » et « Dépenses » en
    # LIENS DIRECTS (décision utilisateur du 26/12/2026 : les pages
    # « Détails MAP » / « Détails SIFAC » ayant été supprimées — absorbées
    # par la modale de détail, S10 —, les menus à un ou deux items ne se
    # justifient plus ; le menu « Vue d'ensemble » disparaît et l'onglet
    # « Détail des dépenses » est renommé « Dépenses »). Icônes des trois
    # entrées racine = mêmes icônes que les titres du tiroir d'aide
    # contextuelle (cohérence visuelle ; l'icône est un <i> sans texte —
    # le textContent de l'onglet reste son titre, les JS clé = TITRE ne
    # changent pas).
    # Icône « gauge-high » (tableau de bord — FA 6.5.2) : plus adaptée à
    # la notion de SYNTHÈSE que la maison d'origine (décision utilisateur
    # du 26/12/2026) — MÊME icône que le titre du tiroir d'aide
    # contextuelle (cohérence visuelle navbar ↔ tiroir).
    nav_panel("Synthèse", icon = icon("gauge-high"), page_accueil()),
    nav_panel("Vue annuelle", icon = icon("chart-simple"),
              page_conso_annuelle()),
    nav_panel("Dépenses", icon = icon("euro-sign"), page_depenses()),
    # Menu « Ventilation » (E4.3 — décision du 26/12/2026) : trois
    # sous-pages (configuration des rubriques, affectation des dépenses,
    # consommation par rubrique). Les titres sont dans le JS CLES : clé
    # commune « ventilation » (Rubriques, Consommation) et clé DISTINCTE
    # « affectation » — « Affectation des dépenses » est masquée quand
    # aucune rubrique n'est définie OU aucune dépense n'existe
    # (décisions du 26/12/2026, nav_dispo_calc).
    nav_menu("Ventilation", icon = icon("chart-pie"),
             nav_panel("Rubriques (configuration)",
                       page_vent_config()),
             nav_panel("Affectation des dépenses",
                       page_vent_affectation()),
             nav_panel("Consommation par rubrique",
                       page_vent_conso())),
    nav_panel("Aide", page_aide()),
    # Éléments à droite : spacer puis liens.
    # NB : le lien externe n'a PAS la classe « nav-link » (voir css_tbb) —
    # Bootstrap Tab résoudrait son href comme sélecteur de panneau.
    nav_spacer(),
    # Rapport PDF (E5) — icône `file-pdf` + « Rapport » (décision
    # utilisateur du 26/12/2026 : navbar toujours visible, contrairement
    # à la sidebar repliable). Rendu serveur conditionnel
    # (output$export_pdf_zone — lien absent tant qu'aucune métadonnée ni
    # dépense n'est chargée : le <li> reste alors vide, donc invisible).
    nav_item(uiOutput("export_pdf_zone")),
    nav_item(tags$a(class = "tbb-lien-nav", href = "../v1/",
                    title = "Ouvrir TBB v1 (flexdashboard)",
                    "TBB v1")),
    # Déclencheur du tiroir d'aide (le panneau est dans `header`, hors nav)
    nav_item(bouton_tiroir)
  )
)

# --- Server ------------------------------------------------------
# Pipeline réactif (E1.6) : imports, fusion des dépenses, totaux, value
# boxes de la Synthèse. Rappel : aucune donnée n'est conservée sur le
# serveur (règle absolue — AGENTS.md) ; les fichiers uploadés vivent dans
# tempdir() et disparaissent à la fermeture de session.
server <- function(input, output, session) {

  # --- Imports : fabrique « chips » harmonisée (onboarding) -----------
  # Les quatre sources partagent le même mécanisme (chips nés en E2) :
  # bouton d'ajout (fileInput remis à neuf via nonce), puces retirables
  # avec statut ✔/✖ par fichier + raison d'invalidité, état en mémoire de
  # session (règle absolue — aucune persistance). Sources multi-fichiers
  # (MAP, SIFAC) : accumulation ; sources mono-fichier (métadonnées,
  # ventilation) : REMPLACEMENT à l'ajout.
  # CHANGEMENT vs v1 (PLAN.md) : un fichier invalide n'exclut plus que
  # LUI-MEME du calcul (la v1 : un fichier invalide invalidait tout
  # l'import — règle C4 assouplie).
  creer_chips <- function(id, valider, multiple = TRUE,
                          accept = ".xlsx", bouton = "Charger",
                          avant_ajout = NULL) {
    rv <- reactiveValues(fichiers = list(), compteur = 0L, nonce = 0L)

    # ajout : chip_ajouter (doublons name+size ignorés) ; le nonce remet
    # le fileInput à neuf (ré-ajout du même fichier possible).
    # `avant_ajout(f)` : hook OPTIONNEL appelé AVANT l'ajout, avec la
    # valeur brute du fileInput (data.frame name/size/type/datapath).
    # TRUE (ou NULL — pas de hook) = ajout immédiat ; FALSE = ajout
    # DIFFÉRÉ (le hook a ouvert une modale de confirmation — ex.
    # ventilation : écrasement d'une saisie en mémoire, décision du
    # 26/12/2026 ; l'ajout est rejoué à la confirmation).
    observeEvent(input[[paste0(id, "_ajouter")]], {
      f <- input[[paste0(id, "_ajouter")]]
      if (is.null(f) || nrow(f) == 0)
        return()
      if (!is.null(avant_ajout) && !isTRUE(avant_ajout(f)))
        return()
      if (!multiple)
        rv$fichiers <- list()   # source mono-fichier : remplacement
      res <- chip_ajouter(rv$fichiers, rv$compteur, f)
      rv$fichiers <- res$fichiers
      rv$compteur <- res$compteur
      rv$nonce <- rv$nonce + 1L
    }, ignoreNULL = TRUE, ignoreInit = TRUE)

    # retrait par puce (id stable + nonce : re-déclenchement garanti)
    observeEvent(input[[paste0(id, "_retirer")]], {
      req(input[[paste0(id, "_retirer")]])
      rv$fichiers <- chip_retirer(rv$fichiers,
                                  input[[paste0(id, "_retirer")]]$id)
      rv$nonce <- rv$nonce + 1L
    }, ignoreNULL = TRUE, ignoreInit = TRUE)

    # validation par fichier (mémoïsée : partagée entre les puces et les
    # pipelines). tryCatch : une erreur inattendue vaut « illisible ».
    verifs <- reactive(
      lapply(rv$fichiers, function(f)
        tryCatch(valider(f),
                 error = function(e)
                   list(ok = FALSE, raison = "illisible", donnees = NULL)))
    )

    # zone d'ajout : fileInput remis à neuf à chaque opération (nonce)
    output[[paste0(id, "_zone_ajout")]] <- renderUI({
      rv$nonce
      fileInput(
        paste0(id, "_ajouter"), NULL, multiple = multiple, accept = accept,
        buttonLabel = bouton,
        # Traduction du placeholder par défaut de shiny::fileInput
        # (« No file selected » — décision utilisateur du 26/12/2026).
        placeholder = "Aucun fichier sélectionné"
      )
    })

    # puces : statut ✔/✖ + nom + bouton « retirer » (id algonumérique :
    # aucun échappement JS) ; sous les puces, la liste des erreurs par
    # fichier invalide (raison lisible — onboarding).
    output[[paste0(id, "_zone_chips")]] <- renderUI({
      fich <- rv$fichiers
      if (length(fich) == 0)
        return(tags$div(class = "chip-vide", "Aucun fichier chargé"))

      v <- verifs()
      ko <- v[!vapply(v, function(x) x$ok, logical(1))]
      tagList(
        tags$div(
          class = "chips",
          lapply(names(fich), function(i) {
            f <- fich[[i]]
            ok <- v[[i]]$ok
            tags$span(
              class = "chip",
              tags$span(
                class = if (ok) "chip-statut chip-ok" else "chip-statut chip-ko",
                title = if (ok) "Fichier valide" else v[[i]]$raison,
                if (ok) "✔" else "✖"
              ),
              tags$span(class = "chip-nom", title = f$name, f$name),
              tags$button(
                class = "chip-retirer", type = "button", "×",
                title = "Retirer ce fichier",
                onclick = paste0(
                  "Shiny.setInputValue('", id, "_retirer', {id: '", i,
                  "', nonce: Math.random()});"
                )
              )
            )
          })
        ),
        if (length(ko) > 0)
          tags$div(
            class = "chips-erreurs",
            lapply(names(ko), function(i)
              tags$div(
                class = "chip-erreur",
                tags$span(class = "chip-erreur-symbole", "✖"),
                tags$span(class = "chip-erreur-nom", fich[[i]]$name),
                tags$span(class = "chip-erreur-msg", ko[[i]]$raison)
              ))
          )
      )
    })

    list(rv = rv, verifs = verifs)
  }

  # Hook « avant ajout » de la puce ventilation : CONFIRMATION avant
  # d'écraser une saisie en mémoire (décision utilisateur du
  # 26/12/2026 — le rechargement d'un fichier remplace l'état ; tant que
  # aucune modification n'a été faite en mémoire, le chargement direct
  # est maintenu ; sinon une modale annonce ce qui sera écrasé).
  # Retour : TRUE = ajout immédiat ; FALSE = différé (modale ouverte —
  # l'ajout est rejoué par input$vent_ecraser_confirmer, et le
  # fileInput est remis à neuf par input$vent_ecraser_annuler).
  # NB : `rv_vent` est défini plus bas — résolu à l'appel (scoping
  # lexical), pas à la définition.
  avant_ajout_ventilation <- function(f) {
    if (!isTRUE(rv_vent$saisie_locale))
      return(TRUE)   # rien à perdre : chargement direct
    # Comptage de ce qui sera écrasé (si le fichier est lisible) ; un
    # fichier INVALIDE remplace aussi l'état (la ventilation serait
    # vidée) — la confirmation s'applique quand même.
    val <- tryCatch(valider_ventilation(f), error = function(e) NULL)
    valide <- !is.null(val) && isTRUE(val$ok)
    n_aff <- 0L
    cfg_eccrasee <- FALSE
    if (valide) {
      n_aff <- compter_affectations_eccrasees(
        rv_vent$affectations,
        affectations_depuis_fichier(val$donnees$ventilation))
      cfg_eccrasee <- !identical(
        rv_vent$config, config_avec_colonnes(val$donnees$configuration))
    }
    rv_vent$pending_ecrasement <- f
    showModal(modale_confirmation_ecrasement_vent_ui(
      nom_fichier = f$name[1], n_aff = n_aff,
      cfg_eccrasee = cfg_eccrasee, valide = valide))
    FALSE
  }

  chips_metas <- creer_chips(
    "metas", valider_metas, multiple = FALSE,
    accept = c(".xlsx", ".ods"), bouton = "Charger"
  )
  chips_map <- creer_chips(
    "map", valider_map, multiple = TRUE, accept = ".xlsx",
    bouton = tags$span(icon("plus"), " Ajouter")
  )
  chips_sifac <- creer_chips(
    "sifac", valider_sifac, multiple = TRUE, accept = ".xlsx",
    bouton = tags$span(icon("plus"), " Ajouter")
  )
  chips_vent <- creer_chips(
    "ventilation", valider_ventilation, multiple = FALSE,
    accept = c(".xlsx", ".ods"), bouton = "Charger",
    avant_ajout = avant_ajout_ventilation
  )

  # --- Métadonnées (puce mono-fichier) --------------------------------
  # Métadonnées FACULTATIVES (v2) : sans fichier, toutes les lecture_*
  # retournent NULL — le mode partiel (seules les dépenses importées) en
  # découle naturellement, comme dans la v1.
  fichier_meta <- reactive({
    fich <- chips_metas$rv$fichiers
    if (length(fich) == 0)
      return(NULL)
    fich[[1]]
  })
  metas <- reactive({
    f <- fichier_meta()
    if (is.null(f))
      return(NULL)
    valider_metas(f)$donnees
  })
  repartition <- reactive({
    f <- fichier_meta()
    if (is.null(f)) NULL else lecture_repartition(f)
  })
  personnel <- reactive({
    f <- fichier_meta()
    if (is.null(f)) NULL else lecture_personnel(f)
  })
  autres_depenses <- reactive({
    f <- fichier_meta()
    if (is.null(f)) NULL else lecture_autres_depenses(f)
  })

  # --- Dépenses MAP (pipeline) ----------------------------------------
  # Fusion des fichiers VALIDES uniquement (fusionner_map : un invalide
  # s'exclut lui-même — C4 assoupli) ; les `donnees` validées viennent
  # des puces (chips_map$verifs()).
  depenses_map_brutes <- reactive(
    fusionner_map(lapply(chips_map$verifs(), function(v) v$donnees))
  )

  depenses_map <- reactive(depenses_map_brutes() |> calcul_depenses_map())

  # --- Dépenses SIFAC (pipeline données, E3) -------------------------------
  # Fusion des fichiers VALIDES uniquement (fusionner_sifac : un invalide
  # s'exclut lui-même — C4 assoupli) ; les `donnees` validées viennent des
  # puces (chips_sifac$verifs()). Le calcul des dépenses passe par le
  # tableau INTERMÉDIAIRE (branche SIFAC de tableau_intermediaire — S2–S7),
  # comme MAP et les métadonnées.
  depenses_sifac_brutes <- reactive(
    fusionner_sifac(lapply(chips_sifac$verifs(), function(v) v$donnees))
  )

  # Ventilation (E4) : puces + statuts câblés, mais pipeline (affectation,
  # consommation par rubrique) pas encore branché.

  # Tableau INTERMÉDIAIRE (S7) : socle commun du tableau des dépenses ET de
  # la vue agrégée par compte (tuile « Consommation par exercice, CFI et
  # eOTP » — page « Vue annuelle »). Granularité (id, année, nature, cfi,
  # eotp), AVANT simplification. Les 4 sources y contribuent (SIFAC :
  # branche dédiée — S2–S7).
  tbl_inter <- reactive(
    tableau_intermediaire(
      dep_p = personnel(),
      dep_ad = autres_depenses(),
      dep_map_brut = depenses_map_brutes(),
      dep_sifac_brut = depenses_sifac_brutes()
    )
  )

  # Fusion des dépenses : TABLEAU INTERMÉDIAIRE (granularité id × année ×
  # nature × cfi × eotp, AVANT simplification) puis tableau DES DÉPENSES dérivé
  # (par id : min(année), mode(nature), 1re description/note, montant recalculé).
  # Chemin ÉQUIVALENT à l'ancien assembler_depenses() (équivalence prouvée —
  # tests/testthat/test-v2-intermediaire.R, dotations + PRINCESSE, avec et sans
  # simplification). `depenses_map()` subsiste pour le statut d'import MAP ;
  # tableau_intermediaire() recalcule la description/notes MAP depuis les
  # lignes brutes (rattachement au niveau dépense — cf. commentaire de la
  # fonction).
  depenses <- reactive({
    depenses_depuis_intermediaire(
      tbl_inter(),
      exclure_nulles = isTRUE(input$exclure_dep_nulles),
      simplifier = isTRUE(input$simplification_ae)
    )
  })

  # --- Totaux (mêmes formules que la v1, fonctions pures E1.4) -----
  total_reserve <- reactive({
    dep <- depenses()
    if (is.null(dep)) return(NULL)
    sum(dep$reserve, na.rm = TRUE)
  })
  total_engage <- reactive({
    dep <- depenses()
    if (is.null(dep)) return(NULL)
    sum(dep$engage, na.rm = TRUE)
  })
  total_paye <- reactive({
    dep <- depenses()
    if (is.null(dep)) return(NULL)
    sum(dep$paye, na.rm = TRUE)
  })
  total_bloque <- reactive({
    dep <- depenses()
    if (is.null(dep)) return(NULL)
    sum(dep$bloque, na.rm = TRUE)
  })
  budget_total <- reactive(budget_total_hors_fg(repartition()))
  consomme <- reactive(total_consomme(depenses()))
  disponible <- reactive(total_disponible(depenses(), repartition()))
  proportion <- reactive(proportion_consomme(depenses(), repartition()))

  # --- Identité du projet (navbar + titre/sous-titre Synthèse) ----------
  # Dès qu'un fichier de métadonnées est chargé, le NOM du projet (champ
  # « nom ») remplace l'identité de l'application dans la navbar, et le
  # TITRE de la page Synthèse ; le champ « porteur » remplace le
  # sous-titre. À défaut (ou champ absent/vide), repli sur l'identité de
  # l'application. Logique factorisée via champ_meta() (pure).
  output$marque_nom <- renderUI({
    nom <- champ_meta(metas(), "nom")
    tags$span(
      class = "marque-nom",
      # Infobulle : le nom complet (tronqué visuellement si trop long).
      title = nom %||% "Tableau de Bord Budgétaire",
      nom %||% "Tableau de Bord Budgétaire"
    )
  })

  output$titre_projet <- renderUI({
    nom <- champ_meta(metas(), "nom")
    tags$h1(nom %||% "Tableau de Bord Budgétaire")
  })

  output$sous_titre_projet <- renderUI({
    porteur <- champ_meta(metas(), "porteur")
    tags$p(
      class = "accent-crimson",
      porteur %||% paste0(
        "Outil de suivi budgétaire des conventions de recherche et de la ",
        "dotation de l'unité"
      )
    )
  })

  # --- Statuts d'import (sidebar) ------------------------------------
  # Un badge par source : en attente / erreur (la raison détaillée par
  # fichier est portée par la liste d'erreurs sous les puces) / succès.
  # Le détail des colonnes attendues est renvoyé vers la page Aide.

  output$statut_metas <- renderUI({
    fich <- chips_metas$rv$fichiers
    if (length(fich) == 0)
      return(tags$div(class = "statut-import", "⏳ En attente de fichier"))

    v <- chips_metas$verifs()[[1]]
    if (!v$ok)
      return(tags$div(
        class = "statut-import statut-ko",
        paste0("✖ ", v$raison, ".")
      ))

    # Dépenses apportées par le FICHIER de métadonnées (RH + autres) :
    # PAS depenses() — qui inclut MAP (E2) et SIFAC (E3) et fausserait
    # le décompte annoncé par le badge.
    n_dep <- nrow(personnel() %||% tibble::tibble()) +
      nrow(autres_depenses() %||% tibble::tibble())
    tags$div(
      class = "statut-import statut-ok",
      paste0("✔ Métadonnées chargées — ", n_dep, " dépense(s) (RH + autres).")
    )
  })

  output$statut_map <- renderUI({
    fich <- chips_map$rv$fichiers
    if (length(fich) == 0)
      return(tags$div(class = "statut-import", "⏳ En attente de fichier"))

    d <- depenses_map()
    if (is.null(d))
      return(tags$div(
        class = "statut-import statut-ko",
        "✖ Aucun fichier MAP valide (voir l'erreur ci-dessous)."
      ))

    n_fich <- sum(vapply(chips_map$verifs(), function(v) v$ok, logical(1)))
    tags$div(
      class = "statut-import statut-ok",
      paste0("✔ ", nrow(d), " dépense(s) MAP chargée(s) (",
             n_fich, " fichier(s)).")
    )
  })

  output$statut_sifac <- renderUI({
    fich <- chips_sifac$rv$fichiers
    if (length(fich) == 0)
      return(tags$div(class = "statut-import", "⏳ En attente de fichier"))

    n_ok <- sum(vapply(chips_sifac$verifs(), function(v) v$ok, logical(1)))
    if (n_ok == 0)
      return(tags$div(
        class = "statut-import statut-ko",
        "✖ Aucun fichier SIFAC valide (voir l'erreur ci-dessous)."
      ))

    # Nombre de dépenses = nombre de flux distincts (pipeline branché :
    # fusion -> tableau_intermediaire, branche SIFAC — décisions S2–S7).
    n_dep <- depenses_sifac_brutes() |>
      dplyr::distinct(`Numéro de flux`) |>
      nrow()
    tags$div(
      class = "statut-import statut-ok",
      paste0("✔ ", n_ok, " fichier(s) SIFAC chargé(s) — ",
             n_dep, " dépense(s) (flux).")
    )
  })

  output$statut_ventilation <- renderUI({
    fich <- chips_vent$rv$fichiers
    if (length(fich) == 0)
      return(tags$div(class = "statut-import", "⏳ En attente de fichier"))

    v <- chips_vent$verifs()[[1]]
    if (!v$ok)
      return(tags$div(
        class = "statut-import statut-ko",
        paste0("✖ ", v$raison, ".")
      ))

    # Comptages sur les ids non NA (les feuilles peuvent contenir des
    # lignes vides — en-têtes de modèle conservés).
    d <- v$donnees
    n_rub <- sum(!is.na(d$configuration$id_ventilation))
    n_aff <- sum(!is.na(d$ventilation$id_depense))

    statut <- tags$div(
      class = "statut-import statut-ok",
      paste0("✔ Fichier de ventilation chargé — ",
             n_rub, " rubrique(s), ", n_aff, " affectation(s).")
    )

    # Saisie en mémoire (E4) : modifications de l'app absentes du
    # fichier — rappel d'exporter (la ré-importation les écraserait,
    # décision E4.4).
    if (isTRUE(rv_vent$saisie_locale)) {
      statut <- tagList(
        statut,
        tags$div(
          class = "statut-import",
          "Saisie en mémoire — exportez le fichier pour la conserver."
        )
      )
    }

    # Affectations orphelines (E4.5) : signalées ici quand des dépenses
    # sont chargées (orph_aff() est NULL sinon — tout serait en cas A).
    orph <- orph_aff()
    if (!is.null(orph) && nrow(orph)) {
      statut <- tagList(
        statut,
        tags$div(
          class = "statut-import statut-ko",
          paste0("⚠ ", nrow(orph), " affectation(s) orpheline(s) — page ",
                 "« Affectation des dépenses ».")
        )
      )
    }
    statut
  })

  # --- Page Synthèse : value boxes ----------------------------------
  # La section Budget/Composantes de la dépense ne s'affiche QUE si des
  # métadonnées OU des dépenses sont chargées (sinon rien à montrer — les
  # tuiles seraient toutes à « — »). Gardes identiques sur vb_budget et
  # vb_composantes.
  output$vb_budget <- renderUI({
    if (is.null(metas()) && is.null(depenses()))
      return(NULL)

    budget <- budget_total()
    prop <- proportion()
    csw <- consomme()

    tags$div(
      tags$h5(class = "titre-section-vb", "Budget"),
      tags$div(
        class = "vb-grille-2",
        # Budget total (hors frais de gestion) — pétrole (marque).
        value_box_depense(
          "Budget total (hors frais de gestion)",
          label_euro(budget %||% NA_real_),
          "euro-sign",
          "#003d4c"
        ),
        # Disponible — SOLDE budgétaire (budget − consommé), pas une
        # composante de la dépense : teal de la marque
        # (couleurs_depenses$disponible). Déplacé ici depuis la section
        # « Composantes de la dépense » (décision utilisateur du
        # 26/12/2026).
        value_box_depense(
          "Disponible",
          label_euro(disponible() %||% NA_real_),
          "wallet",
          couleurs_depenses$disponible
        ),
        # Consommation du budget — TEINTE CLAIRE de la couleur du feu
        # tricolore (cf. couleur_conso) : les couleurs PLEINES restent
        # réservées aux composantes de la dépense (tuiles « Composantes »
        # + tags de statut) — la tuile de consommation se distingue ainsi
        # visuellement des composantes (décision utilisateur du
        # 26/12/2026). Texte noir sur teinte claire (fg_lisible).
        value_box_depense(
          "Consommation du budget",
          valeur_box_conso(csw, prop),
          "percent",
          teinte_cellule(couleur_conso(prop))
        )
      )
    )
  })

  output$vb_composantes <- renderUI({
    if (is.null(metas()) && is.null(depenses()))
      return(NULL)

    tags$div(
      tags$h5(class = "titre-section-vb", "Composantes de la dépense"),
      tags$div(
        class = "vb-grille",
        value_box_depense(
          "Réservé", label_euro(total_reserve() %||% NA_real_),
          # hourglass-start (solide, comme les autres tuiles composantes) :
          # « réservation en attente d'exécution » — évite la confusion avec
          # l'icône d'aide (circle-question) utilisée ailleurs.
          "hourglass-start", couleurs_depenses$reserve
        ),
        value_box_depense(
          "Engagé (non payé)", label_euro(total_engage() %||% NA_real_),
          "file-signature", couleurs_depenses$engage
        ),
        value_box_depense(
          "Payé", label_euro(total_paye() %||% NA_real_),
          "money-bill", couleurs_depenses$paye
        ),
        value_box_depense(
          "Bloqué", label_euro(total_bloque() %||% NA_real_),
          "ban", couleurs_depenses$bloque
        )
      )
    )
  })

  # --- Page Synthèse : tuile « Consommation du budget » ----------------
  # Tableau agrégé par NATURE de dépense + ligne « Total » (décision
  # utilisateur du 26/12/2026) : Prévisionnel / Consommé / Part
  # consommée / Disponible. Mêmes gardes que les value boxes Budget /
  # Composantes (métadonnées OU dépenses). Montants NUMÉRIQUES (décision
  # du 26/12/2026 — tri numérique) formatés par reactable ; négatifs en
  # rouge ; « Part consommée » en rouge au-delà de 100 % + barre
  # horizontale proportionnelle en fond (creer_style_part_consommee) ;
  # ligne « Total » en GRAS — reactable n'ayant PAS de style par ligne,
  # le style est porté par TOUTES les colonnes et ferme sur les libellés
  # de la table (fixes au rendu — `tbl` n'est pas réaffecté : pas le
  # piège force() des boucles de reactable_std).
  output$tuile_conso_budget <- renderUI({
    if (is.null(metas()) && is.null(depenses()))
      return(NULL)

    tbl <- tableau_conso_budget(depenses(), repartition())
    if (is.null(tbl))
      return(NULL)

    cols_montants <- intersect(
      c("Prévisionnel", "Consommé", "Disponible"), names(tbl))

    est_total <- function(rowIndex)
      identical(tbl$`Nature des dépenses`[rowIndex], "Total")
    style_total <- function(value, rowIndex)
      if (est_total(rowIndex)) list(fontWeight = "bold")

    # Styles COMPOSÉS par colonne : Total (gras) + négatifs rouges
    # (montants) / > 100 % rouges + barre (Part consommée).
    styles <- setNames(lapply(names(tbl), function(col) {
      base <- NULL
      if (identical(col, "Part consommée"))
        base <- creer_style_part_consommee()
      else if (col %in% cols_montants)
        base <- style_rouge_negatif()
      function(value, rowIndex) {
        out <- style_total(value, rowIndex)
        if (!is.null(base)) {
          r <- base(value, rowIndex)
          if (!is.null(r))
            out <- c(out, r)
        }
        out
      }
    }), names(tbl))

    card(
      card_header(icon("percent"), "Consommation du budget"),
      tags$p(
        class = "note-explicative",
        icon("circle-info"),
        " Consommation par nature de dépense : prévisionnel (feuille ",
        tags$code("repartition"),
        " des métadonnées), part consommée (barre proportionnelle, ",
        "bornée à 100 %) et disponible. Les valeurs supérieures à 100 % ",
        "sont signalées en rouge."
      ),
      reactable_std(
        tbl,
        colonnes_euro = cols_montants,
        # « Part consommée » : pourcentage via le renderer (label_pourcent
        # — « — » pour NA) ; les DONNÉES restent NUMÉRIQUES (tri + barre
        # proportionnelle calculée sur la valeur brute — le style reçoit
        # la valeur brute, indépendamment du renderer).
        renderers = list(
          `Part consommée` = function(value, rowIndex)
            label_pourcent(value)
        ),
        styles = styles
      )
    )
  })

  # --- Synthèse : sous-titre projet ou note « mode partiel » ---------
  # --- Carte « Premiers pas » (onboarding, décision PLAN.md O2) -------
  # Checklist des 4 sources avec statut vivant. Règles d'affichage
  # (affinage onboarding) :
  #   - MASQUÉE automatiquement seulement quand les 4 sources sont
  #     chargées (métadonnées, MAP, SIFAC, ventilation) ;
  #   - fermable manuellement (bouton « Fermer » de la carte) ;
  #   - RÉOUVERTE si ni dépenses ni métadonnées ne sont chargées APRÈS
  #     en avoir eu (suppression de tous les fichiers — la fermeture
  #     manuelle est alors remise à zéro) ; dans une session neuve, un
  #     clic sur « Fermer » reste fermé.
  # Les statuts viennent de la validation mémoïsée des puces
  # (chips_*$verifs(), partagée entre puces et pipelines).
  premiers_pas_rv <- reactiveValues(ferme = FALSE)

  # Fermeture manuelle (« Fermer » — tag$button + Shiny.setInputValue en
  # priorité événement ; PAS actionButton, cf. pièges connus AGENTS.md).
  observeEvent(input$premiers_pas_fermer, {
    premiers_pas_rv$ferme <- TRUE
  }, ignoreNULL = TRUE, ignoreInit = TRUE)

  # Mémorise qu'il y a eu des données chargées (dépenses ou métadonnées
  # valides) au cours de la session — sert à la réouverture après
  # suppression de tous les fichiers (voir ci-dessous).
  donnees_vues_rv <- reactiveValues(deja = FALSE)
  observe({
    metas_chargees <- any(
      vapply(chips_metas$verifs(), function(v) v$ok, logical(1))
    )
    if (!is.null(depenses()) || metas_chargees)
      donnees_vues_rv$deja <- TRUE
  })

  # Réouverture : passage à « vide » (ni dépenses ni métadonnées) APRÈS
  # avoir eu des données (suppression de tous les fichiers) → la fermeture
  # manuelle est remise à zéro et la carte réapparaît. Dans une session
  # neuve (aucun fichier jamais chargé), le clic sur « Fermer » doit RESTER
  # fermé : la réouverture ne se déclenche que sur suppression, jamais sur
  # un simple clic dans un état déjà vide. Garde (deja) pour consommer la
  # mémorisation et éviter toute réécriture en boucle.
  observe({
    metas_chargees <- any(
      vapply(chips_metas$verifs(), function(v) v$ok, logical(1))
    )
    vide <- is.null(depenses()) && !metas_chargees
    if (vide && donnees_vues_rv$deja) {
      donnees_vues_rv$deja <- FALSE   # consomme la mémorisation
      if (isTRUE(premiers_pas_rv$ferme))
        premiers_pas_rv$ferme <- FALSE
    }
  })

  output$premiers_pas <- renderUI({
    statuts <- lapply(
      list(chips_metas, chips_map, chips_sifac, chips_vent),
      function(ch) any(vapply(ch$verifs(), function(v) v$ok, logical(1)))
    )
    names(statuts) <- c("metas", "map", "sifac", "ventilation")
    # MASQUÉE si les 4 sources sont chargées (automatique) ou si la carte
    # a été fermée manuellement.
    if (all(unlist(statuts)) || isTRUE(premiers_pas_rv$ferme))
      return(NULL)
    premiers_pas_carte(statuts)
  })

  # --- Navbar : disponibilité des onglets (cf. nav_dispo_calc) ---------
  # « Au moins un fichier valide » par source — même critère que la
  # checklist « Premiers pas » (chips_*$verifs()). « Affectation des
  # dépenses » en plus : masquée tant qu'AUCUNE rubrique (catégorie de
  # ventilation) n'est définie dans l'état (décision utilisateur du
  # 26/12/2026) — identifiant non vide dans la configuration
  # normalisée (fichier importé ou rubriques créées dans l'app).
  # « Dépenses » : masquée tant qu'IL N'Y A AUCUNE dépense (décision
  # utilisateur du 26/12/2026) — au moins une ligne dans le tableau
  # intermédiaire (toute source ; NULL si aucune).
  nav_dispo <- reactive(
    nav_dispo_calc(
      metas_ok = any(vapply(chips_metas$verifs(), function(v) v$ok, logical(1))),
      map_ok   = any(vapply(chips_map$verifs(), function(v) v$ok, logical(1))),
      sifac_ok = any(vapply(chips_sifac$verifs(), function(v) v$ok, logical(1))),
      vent_ok  = any(vapply(chips_vent$verifs(), function(v) v$ok, logical(1))),
      rubriques_ok = {
        cfg <- config_ventilation_etat()
        !is.null(cfg) && nrow(cfg) > 0 &&
          any(nzchar(trimws(as.character(cfg$id_ventilation))))
      },
      depenses_ok = {
        inter <- tbl_inter()
        !is.null(inter) && nrow(inter) > 0
      }
    )
  )

  # Envoi de l'état au client (message personnalisé « nav_visibilite »,
  # gestionnaire JS dans le <head>). L'état initial (aucune source
  # chargée) correspondant au défaut JS (navbar minimale), une éventuelle
  # perte du premier message (client pas encore prêt) est sans effet
  # visible ; le suivant (au premier chargement) recadre l'affichage.
  observe({
    session$sendCustomMessage("nav_visibilite", as.list(nav_dispo()))
  })

  # --- Tiroir : aide contextuelle par page (onboarding O4) -------------
  # Rendue selon l'onglet actif (input$onglet_actif, alimenté par le script
  # JS du <head>). Défaut « Synthèse » : l'app démarre toujours sur cet
  # onglet, et la détection JS du DOM (.active) peut manquer le tout premier
  # affichage (Bootstrap ne l'a pas encore posé quand shiny:connected se
  # déclenche) — le défaut garantit la bonne aide dès le chargement.
  # `map_charge` : note de simplification MAP de « Détail des dépenses »,
  # affichée seulement si un fichier MAP valide est chargé (ex-« Explications »
  # en tête de page, déplacées ici — décision utilisateur du 26/12/2026).
  output$aide_contextuelle <- renderUI({
    map_charge <- any(vapply(chips_map$verifs(), function(v) v$ok, logical(1)))
    aide_contextuelle_page(input$onglet_actif %||% "Synthèse",
                           map_charge = map_charge)
  })

  output$accueil_note <- renderUI({
    # Note « mode partiel » — affichée UNIQUEMENT si des dépenses MAP ou
    # SIFAC sont chargées SANS métadonnées (pas de budget à afficher).
    # Métadonnées chargées → le nom du projet tient le titre (titre_projet),
    # plus de note. Rien chargé → rien (la section Budget/Composantes est
    # également masquée : cf. gardes vb_budget / vb_composantes).
    if (!is.null(metas()))
      return(NULL)

    a_des_depenses <-
      any(vapply(chips_map$verifs(), function(v) v$ok, logical(1))) ||
      any(vapply(chips_sifac$verifs(), function(v) v$ok, logical(1)))
    if (!a_des_depenses)
      return(NULL)

    tags$div(
      class = "note-import",
      icon("circle-info"),
      tags$span(
        tags$strong("Aucune métadonnée chargée — mode partiel. "),
        "Le fichier de métadonnées est facultatif : vous pouvez charger ",
        "seulement un fichier de dépenses (MAP ou SIFAC). Le tableau de ",
        "bord affichera alors les dépenses importées (totaux, ",
        "consommation par année, détail), mais pas le budget ni le ",
        "prévisionnel."
      )
    )
  })

  # --- Page « Vue annuelle » (E1) ---------------------------------
  # Fonctions pures (tableau_consommation_annuelle, plot_conso_annuelle)
  # appliquées à depenses() + repartition() — mêmes données que la v1.
  # L'onglet « Prévisionnel & Consommation annuelle » a été renommé
  # « Vue annuelle » et agrémenté de la tuile « Consommation par
  # exercice, CFI et eOTP » (décision utilisateur du 26/12/2026).
  # L'alerte « natures sans prévisionnel » (output
  # conso_annuelle_alerte) a été SUPPRIMÉE le 26/12/2026 (S17).

  conso_annuelle <- reactive(consommation_annuelle(depenses()))

  # Zone du graphe : hauteur DYNAMIQUE (même principe que le graphe de
  # ventilation « Consommation par rubrique » — facet_grid rows = vars).
  # Un bandeau par exercice ; exercices = union des années consommées
  # (conso) et prévisionnées (repartition) — le graphe facettes les deux.
  output$conso_annuelle_plot_zone <- renderUI({
    conso <- conso_annuelle()
    rep <- repartition()
    annees <- union(
      if (is.null(conso)) character(0) else as.character(conso$annee),
      if (is.null(rep)) character(0) else as.character(rep$annee)
    )
    n <- max(1L, length(unique(annees)))
    # 55 px par facette + 30 px de marge pour la légende (décision
    # utilisateur du 26/12/2026) ; plafond de sécurité 2400 px.
    hauteur <- min(2400, 55 * n + 30)
    plotOutput("conso_annuelle_plot", height = hauteur)
  })

  output$conso_annuelle_plot <- renderPlot({
    p <- plot_conso_annuelle(conso_annuelle(), repartition())
    if (is.null(p))
      return(NULL)
    p
  })

  # Tableau « Prévisionnel annuel » : répartition budgétaire prévisionnelle
  # (feuille repartition des métadonnées) — une ligne par nature, UNE
  # COLONNE PAR ANNÉE + « Total » en gras (décision utilisateur du
  # 26/12/2026 : orientation NON transposée). Déplacée de la page
  # Synthèse vers celle-ci (décision du 26/12/2026).
  output$repartition_previsionnelle <- renderUI({
    rep <- tableau_repartition(repartition())
    if (is.null(rep))
      return(tags$p(
        class = "text-muted",
        "Aucune répartition budgétaire — chargez un fichier de métadonnées ",
        "(feuille repartition)."
      ))
    reactable_std(
      rep,
      colonnes_euro = setdiff(names(rep), "Nature des dépenses"),
      colonnes_grasses = "Total"
    )
  })

  output$conso_annuelle_table <- renderUI({
    tbl <- tableau_consommation_annuelle(conso_annuelle())
    if (is.null(tbl))
      return(tags$p(class = "text-muted", "Aucune dépense enregistrée."))
    cols_montants <- setdiff(names(tbl), "Nature des dépenses")
    reactable_std(
      tbl,
      colonnes_euro = cols_montants,
      colonnes_grasses = "Total",
      # Négatifs en rouge (décision utilisateur du 26/12/2026 — reports
      # d'engagement possibles d'une année à l'autre).
      styles = setNames(
        lapply(cols_montants, function(col) style_rouge_negatif()),
        cols_montants
      )
    )
  })

  # Tuile « Consommation par exercice, CFI et eOTP » (décision du
  # 26/12/2026) : tableau AGRÉGÉ par compte (tableau_agrege depuis
  # tbl_inter — AVANT simplification, les reports d'engagement à montant
  # négatif restent visibles). Mises en forme IDENTIQUES au détail des
  # dépenses (décision utilisateur du 26/12/2026) :
  # - montants NUMÉRIQUES (tri numérique + détection non-nuls/négatifs/
  #   zéros), formatés par reactable (colFormat, locale fr — décision du
  #   26/12/2026) ; label_euro SEULEMENT dans les renderers (tag statut
  #   Total, info-bulle AE/CP) ;
  # - colonne « Total » en gras + tags de statut (statuts_colonne_total —
  #   calculés depuis les composantes numériques) ;
  # - surbrillance des composantes NON NULLES (fond clair de leur couleur
  #   + gras — comme depenses_surbrillance) ; « Total » (déjà gras + tags)
  #   hors surbrillance;
  # - montants NÉGATIFS en rouge et À ZÉRO grisés (style_rouge_negatif,
  #   gris_si_nul = TRUE — reports d'engagement, décision du 26/12/2026) ;
  # - valeurs brutes AE/CP (auxiliaires S1) en colonnes MASQUÉES
  #   (numériques), exposées en info-bulle sur « Engagé (non payé) »
  #   (creer_cellule_survol_ae_cp — « AE consommés : X € - CP consommés :
  #   Y € »).
  # Colonnes Exercice / CFI / eOTP réduites : les autres absorbent
  # l'espace en flexbox. « Exercice » à 90 px (70 coupait l'intitulé —
  # retour utilisateur du 26/12/2026).
  output$conso_exercice_cfi_eotp <- renderUI({
    tbl <- tableau_conso_exercice_cfi_eotp(tbl_inter())
    if (is.null(tbl))
      return(tags$p(class = "text-muted", "Aucune dépense enregistrée."))
    # Statuts de « Total » depuis les composantes NUMÉRIQUES (comme le
    # détail des dépenses). Les montants RESTENT numériques (tri numérique
    # + détection non-nuls/négatifs/zéros) ; reactable les formate
    # (colFormat, locale fr). Seuls les renderers (tag statut Total,
    # info-bulle AE/CP) formatent en label_euro.
    statuts <- statuts_colonne_total(tbl)
    reactable_std(
      tbl,
      colonnes_euro = cols_conso_exercice_cfi_eotp_euros,
      colonnes_grasses = c("Exercice", "Total"),
      colonnes_largeur = c(Exercice = 90, CFI = 70, eOTP = 70),
      # Surbrillance des composantes non nulles (fond clair de leur couleur
      # + gras) — « Total » (déjà gras + tags de statut) non concerné.
      surbrillance_non_nul = c(
        `Réservé` = couleurs_depenses$reserve,
        `Engagé (non payé)` = couleurs_depenses$engage,
        `Payé` = couleurs_depenses$paye,
        `Bloqué` = couleurs_depenses$bloque
      ),
      tags_statut = statuts,
      colonnes_cachees = cols_conso_exercice_cfi_eotp_cachees,
      # Négatifs en rouge, zéros grisés (reports d'engagement — décision
      # du 26/12/2026).
      styles = list(
        Total = style_rouge_negatif(gris_si_nul = TRUE),
        `Réservé` = style_rouge_negatif(gris_si_nul = TRUE),
        `Engagé (non payé)` = style_rouge_negatif(gris_si_nul = TRUE),
        `Payé` = style_rouge_negatif(gris_si_nul = TRUE),
        `Bloqué` = style_rouge_negatif(gris_si_nul = TRUE)
      ),
      renderers = list(`Engagé (non payé)` = creer_cellule_survol_ae_cp(tbl))
    )
  })

  # --- Page « Détail des dépenses » (E1) -----------------------------
  # Ventilation importée (puce validée) : colonnes « Identifiant » et
  # « Ventilation » dès qu'un fichier valide est chargé (v1 : reactives
  # ventilation() / config_ventilation()). DEPUIS E4, la colonne « Ventilation »
  # et la note de ventilation proviennent de l'ÉTAT en mémoire (rv_vent —
  # ci-dessous), initialisé depuis le fichier et éditable dans l'app.
  vent_donnees <- reactive({
    fich <- chips_vent$rv$fichiers
    if (length(fich) == 0)
      return(NULL)
    v <- chips_vent$verifs()[[1]]
    if (!v$ok)
      return(NULL)
    v$donnees
  })

  # --- État de la ventilation en mémoire (E4) --------------------------
  # Décisions E4.1–E4.5 (26/12/2026) : la configuration des rubriques et
  # les affectations sont ÉDITABLES dans l'app (modales + affectation par
  # lot) ; l'état vit en MÉMOIRE (jamais sur le disque — règle absolue
  # AGENTS.md). Initialisé depuis le fichier importé ; ré-initialisé à
  # chaque (ré-)import ou retrait de la puce, avec notification si une
  # saisie en mémoire est écrasée (E4.4). Les affectations orphelines
  # (E4.5 — décision : dépense non retrouvée ou rubrique inconnue) ne
  # sont JAMAIS supprimées automatiquement : elles restent dans
  # l'état, sont signalées et supprimables uniquement par
  # l'utilisateur (« Tout supprimer » + confirmation).
  rv_vent <- reactiveValues(
    config = NULL,                  # configuration BRUTE (fichier + modales)
    affectations = NULL,            # état d'affectation (contrat du fichier)
    saisie_locale = FALSE,          # saisie en mémoire absente du fichier
    # fichier de ventilation en attente de CONFIRMATION (hook
    # avant_ajout_ventilation — saisie en mémoire à écraser, décision du
    # 26/12/2026) ; NULL si aucune confirmation en cours.
    pending_ecrasement = NULL
  )

  # Configuration normalisée POUR L'AFFICHAGE (tableau des dépenses,
  # modale, pages E4) : lignes sans identifiant écartées, déduplication,
  # prévisionnel arrondi, tri par groupe (cf. zone E4). Jamais NULL
  # (tibble 0 ligne si pas de configuration) — tbl_depenses et
  # rubrique_depense peuvent la joindre sans garde.
  config_ventilation_etat <- reactive(
    normaliser_config_ventilation(rv_vent$config)
  )

  # Cycle de vie de l'état : à CHAQUE changement du fichier importé
  # (chargement, remplacement, retrait de la puce) :
  #   - fichier retiré / invalide → état vidé (une saisie en mémoire
  #     existante est effacée — notification) ;
  #   - fichier chargé → état ré-initialisé depuis le fichier ; une
  #     saisie en mémoire (saisie_locale) est écrasée — notification
  #     explicite du nombre d'affectations écrasées (E4.4), pas de
  #     dialogue bloquant.
  observe({
    vent <- vent_donnees()
    anciennes_aff <- isolate(rv_vent$affectations)
    anciennes_cfg <- isolate(rv_vent$config)
    locale <- isolate(rv_vent$saisie_locale)

    if (is.null(vent)) {
      if (isTRUE(locale) && !is.null(anciennes_aff) &&
          nrow(anciennes_aff)) {
        showNotification(
          paste0("Fichier de ventilation retiré : ",
                 nrow(anciennes_aff),
                 " affectation(s) en mémoire effacée(s)."),
          type = "warning", duration = 10)
      }
      rv_vent$config <- NULL
      rv_vent$affectations <- NULL
      rv_vent$saisie_locale <- FALSE
      return()
    }

    if (isTRUE(locale)) {
      n <- compter_affectations_eccrasees(
        anciennes_aff, affectations_depuis_fichier(vent$ventilation))
      cfg_eccrasee <- !identical(
        anciennes_cfg, config_avec_colonnes(vent$configuration))
      msg <- if (n > 0) {
        paste0("Ré-initialisation depuis le fichier importé : ", n,
               " affectation(s) écrasée(s).")
      } else if (isTRUE(cfg_eccrasee)) {
        paste0("Ré-initialisation depuis le fichier importé : ",
               "la configuration a été écrasée.")
      } else {
        NULL
      }
      if (!is.null(msg))
        showNotification(msg, type = "warning", duration = 10)
    }

    rv_vent$config <- config_avec_colonnes(vent$configuration)
    rv_vent$affectations <- affectations_depuis_fichier(vent$ventilation)
    rv_vent$saisie_locale <- FALSE
  })

  # Confirmation d'écrasement (hook avant_ajout_ventilation — décision
  # utilisateur du 26/12/2026) : « Écraser et charger » rejoue l'ajout
  # de la puce (même code que l'observateur de creer_chips : la puce
  # mono-fichier REMPLACE la liste) ; « Annuler » ne charge rien et
  # remet le fileInput à neuf (nonce — sinon la sélection persisterait
  # dans le champ).
  observeEvent(input$vent_ecraser_confirmer, {
    f <- rv_vent$pending_ecrasement
    rv_vent$pending_ecrasement <- NULL
    removeModal()
    req(!is.null(f))
    rv <- chips_vent$rv
    rv$fichiers <- list()   # source mono-fichier : remplacement
    res <- chip_ajouter(rv$fichiers, rv$compteur, f)
    rv$fichiers <- res$fichiers
    rv$compteur <- res$compteur
    rv$nonce <- rv$nonce + 1L
  }, ignoreInit = TRUE)

  observeEvent(input$vent_ecraser_annuler, {
    rv_vent$pending_ecrasement <- NULL
    removeModal()
    chips_vent$rv$nonce <- chips_vent$rv$nonce + 1L
  }, ignoreInit = TRUE)

  # Table des dépenses : la ventilation vient de l'ÉTAT en mémoire
  # (initialisé depuis le fichier — comportement identique en l'absence
  # de saisie dans l'app ; décision E4).
  tbl_depenses_rv <- reactive(
    tbl_depenses(depenses(), rv_vent$affectations,
                 config_ventilation_etat())
  )

  # Table des dépenses FILTRÉE (filtres globaux — décision du
  # 26/12/2026) : table affichée ET table d'impression (WYSIWYG). Les
  # exports fichiers ne passent PAS par le filtrage (table complète).
  tbl_depenses_filtree <- reactive({
    ids <- ids_cfi_eotp(tbl_inter(), input$filtre_cfi, input$filtre_eotp)
    filtrer_tbl_depenses(
      tbl_depenses_rv(),
      list(annee = input$filtre_annee,
           nature = input$filtre_nature,
           source = input$filtre_source,
           statut = input$filtre_statut,
           rubrique = input$filtre_rubrique),
      ids
    )
  })

  # Les explications (sémantique des composantes de la dépense, note de
  # simplification MAP) ont été déplacées dans l'aide contextuelle du
  # tiroir « ? » (output$aide_contextuelle, décision utilisateur du
  # 26/12/2026) — la note MAP n'y est affichée que si des fichiers MAP
  # valides sont chargés (argument map_charge).

  # Mises en forme du tableau des dépenses — PARTAGÉES entre la table
  # affichée (paginée) et la table COMPLÈTE cachée pour l'impression.
  # Colonnes en gras et montants en euros — mêmes mises en forme que
  # la v1 (A21 : colonnes par leur nom). Les montants RESTENT numériques
  # (tri numérique, statuts, surbrillance des non-nuls, rouge des
  # négatifs, exports fichiers) et sont formatés par reactable
  # (colFormat, locale fr — « 1 234,56 € », décision utilisateur du
  # 26/12/2026 ; label_euro seulement dans le renderer du tag statut
  # « Total »). Largeurs (décision utilisateur
  # du 26/12/2026) : « Année » et les colonnes de montants réduites ;
  # « Description » est la seule colonne SANS largeur fixe → en flexbox
  # (reactable, fullWidth) elle absorbe tout l'espace restant (élargie).
  # Somme des largeurs fixes ~= 790 px : tient dans une zone de contenu
  # moyenne ; sur écran plus étroit, défilement horizontal (10 colonnes).
  # La définition « Ventilation » est filtrée par reactable_std si le
  # fichier n'est pas chargé.
  depenses_euro <- c("Total", "Réservé", "Engagé (non payé)", "Payé", "Bloqué")
  depenses_grasses <- c("Année", "Total")
  depenses_largeur <- c(
    `Identifiant` = 85,
    `Nature de la dépense` = 110,
    `Année` = 60,
    Total = 85,
    `Réservé` = 85,
    `Engagé (non payé)` = 95,
    `Payé` = 85,
    `Bloqué` = 85,
    `Notes` = 100,
    `Ventilation` = 100
  )
  # Surbrillance des montants NON NULS (décision utilisateur du 26/12/2026) :
  # chaque colonne de composante met en évidence ses valeurs non nulles avec
  # un fond clair de SA couleur (couleurs_depenses — mêmes codes couleurs que
  # les graphiques) + gras. La colonne « Total » (déjà grasse) n'est pas
  # concernée.
  depenses_surbrillance <- c(
    `Réservé`          = couleurs_depenses$reserve,
    `Engagé (non payé)` = couleurs_depenses$engage,
    `Payé`             = couleurs_depenses$paye,
    `Bloqué`           = couleurs_depenses$bloque
  )
  # Colonnes masquées à l'affichage mais CONSERVÉES dans les exports
  # (CSV/Excel/ODS) et exposées dans la MODALE de détail (décision
  # utilisateur du 26/12/2026) : le clic sur le descriptif ouvre la modale
  # (modale_depense) qui révèle la nature, l'identifiant, les notes et le
  # détail complet de la dépense (cf. .description-lien).
  # La table d'impression reprend le même masquage (WYSIWYG) — les données
  # complètes restent dans les exports fichiers.
  depenses_cachees <- c("Nature de la dépense", "Identifiant", "Notes")

  # Filtres globaux (rendu DÉDIÉ — cf. filtres_depenses_ui : les selects
  # ne doivent PAS dépendre des valeurs des filtres, sinon remontage et
  # réinitialisation à chaque changement — piège du remontage, AGENTS.md).
  output$depenses_filtres <- renderUI({
    filtres_depenses_ui(tbl_depenses_rv(), tbl_inter())
  })

  output$depenses_table <- renderUI({
    tbl <- tbl_depenses_filtree()
    if (is.null(tbl))
      return(NULL)
    # Montants NUMÉRIQUES (tri numérique, statuts, surbrillance, rouge
    # des négatifs, exports fichiers) ; reactable les formate (colFormat,
    # locale fr — décision du 26/12/2026). Seul le tag statut « Total »
    # (renderer) est formaté en label_euro.
    reactable_std(
      tbl,
      colonnes_euro = depenses_euro,
      colonnes_grasses = depenses_grasses,
      colonnes_largeur = depenses_largeur,
      surbrillance_non_nul = depenses_surbrillance,
      # Montants négatifs en rouge (reports d'engagement quand la
      # simplification est désactivée — décision du 26/12/2026, même
      # traitement que la tuile « Consommation par exercice »).
      styles = list(
        Total = style_rouge_negatif(),
        `Réservé` = style_rouge_negatif(),
        `Engagé (non payé)` = style_rouge_negatif(),
        `Payé` = style_rouge_negatif(),
        `Bloqué` = style_rouge_negatif()
      ),
      tags_statut = statuts_colonne_total(tbl),
      show_page_size = TRUE,
      colonnes_cachees = depenses_cachees,
      # Descriptif CLIQUABLE (modale de détail — décision du 26/12/2026) :
      # le clic envoie l'identifiant (input$depense_clic → observeEvent).
      renderers = list(Description = creer_cellule_lien_description(tbl))
    )
  })

  # Table COMPLÈTE cachée (TOUTES les lignes — pagination désactivée, car
  # reactable ne rend que la page courante dans le DOM — et sans encadré de
  # recherche) : clonée par imprimer_tableau() à l'impression (cible
  # « #depenses_table_impression », bouton « Imprimer »). Le conteneur
  # (#conteneur_table_impression, voir page_depenses) est masqué en
  # `height: 0` — JAMAIS `display: none`, qui empêcherait l'initialisation
  # de reactable (0 ligne rendue).
  output$depenses_table_impression <- renderReactable({
    tbl <- tbl_depenses_filtree()
    if (is.null(tbl))
      return(NULL)
    # Même table numérique + colFormat que la table affichée (WYSIWYG —
    # y compris le FILTRAGE global : l'impression reprend la vue
    # affichée, décision du 26/12/2026).
    reactable_std(
      tbl,
      colonnes_euro = depenses_euro,
      colonnes_grasses = depenses_grasses,
      colonnes_largeur = depenses_largeur,
      surbrillance_non_nul = depenses_surbrillance,
      # Montants négatifs en rouge (WYSIWYG avec la table affichée).
      styles = list(
        Total = style_rouge_negatif(),
        `Réservé` = style_rouge_negatif(),
        `Engagé (non payé)` = style_rouge_negatif(),
        `Payé` = style_rouge_negatif(),
        `Bloqué` = style_rouge_negatif()
      ),
      tags_statut = statuts_colonne_total(tbl),
      colonnes_cachees = depenses_cachees,
      # Descriptif en TEXTE BRUT à l'impression (le lien vers la modale
      # n'a pas de sens dans la fenêtre d'impression).
      pagination = FALSE,
      searchable = FALSE
    )
  })

  # --- Modale de détail d'une dépense (clic sur le descriptif) -----------
  # Le renderer `creer_cellule_lien_description` envoie l'identifiant de la
  # dépense (Shiny.setInputValue 'depense_clic', priorité « event » — chaque
  # clic déclenche cet observateur, même pour la même dépense). Le contenu
  # est construit par la fonction PURE `modale_depense` depuis les MÊMES
  # réactifs que le tableau des dépenses, puis affiché dans une modale.
  observeEvent(input$depense_clic, {
    id <- input$depense_clic
    contenu <- modale_depense(
      dep = depenses(),
      id = id,
      inter = tbl_inter(),
      map_brut = depenses_map_brutes(),
      pers = personnel(),
      ad = autres_depenses(),
      sifac_brut = depenses_sifac_brutes(),
      # DEPUIS E4 : la ventilation vient de l'ÉTAT en mémoire (rv_vent —
      # configuration normalisée pour l'affichage), et non plus du seul
      # fichier importé.
      vent = rv_vent$affectations,
      config = config_ventilation_etat()
    )
    if (is.null(contenu))
      return()
    # La croix de fermeture est rendue DANS le contenu (helper
    # croix_fermer_modale — .modale-fermer-haut, coin haut droit) ; shiny's
    # modalDialog n'en rend aucune par défaut. Le bouton de pied est
    # COMPACT (btn-sm — décision utilisateur du 26/12/2026).
    showModal(modalDialog(
      # Wrapper .modale-detail : conserve la largeur 90 vw (tables larges)
      # — voir la règle CSS :has() correspondante.
      tags$div(class = "modale-detail", contenu),
      # E5.4 — bouton « Télécharger en PDF » (impression navigateur —
      # cf. pied_modale_depense + imprimer_modale dans tags$head).
      footer = pied_modale_depense(),
      size = "l",
      easyClose = TRUE
    ))
  }, ignoreInit = TRUE)

  # Handlers d'export serveur (csv/xlsx/ods) du tableau des dépenses.
  enregistrer_exports_tableau(
    "depenses", tbl_depenses_rv, output,
    function() champ_meta(metas(), "nom")
  )

  # ==================================================================
  # VENTILATION (E4) — les trois pages
  # ==================================================================
  # État en mémoire (rv_vent, cf. plus haut) ; les boutons STATIQUES des
  # pages ne sont jamais recréés (pas de renderUI autour — les
  # actionButton sont stables). NB : plus AUCUNE table de l'app n'utilise
  # la sélection reactable (input <outputId>__reactable__selected) —
  # l'affectation par lot de la ventilation, unique usager, a été
  # supprimée le 26/12/2026 (édition en place des cellules — cf.
  # reactable_std, paramètre `selection`).

  # --- Page « Rubriques (configuration) » (E4.1) -------------------

  # Table des rubriques : état BRUT (lignes incomplètes comprises —
  # signalées par les alertes), colonnes du contrat uniquement (le
  # surplus hors contrat d'une feuille importée est conservé en mémoire
  # mais pas affiché — la modale n'édite que les 5 colonnes du contrat).
  # Colonne « Action » : boutons MODIFIER / SUPPRIMER PAR LIGNE
  # (décision utilisateur du 26/12/2026 — la sélection par cases est
  # supprimée ; cf. creer_cellule_actions_config). Pas de tri/recherche/
  # pagination : l'indice de ligne du renderer correspond à la ligne de
  # l'état brut rv_vent$config.
  output$vent_cfg_table <- renderReactable({
    cfg <- rv_vent$config
    if (is.null(cfg) || !nrow(cfg))
      cfg <- config_avec_colonnes(NULL)
    cols <- intersect(cols_feuille_configuration, names(cfg))
    tbl <- cfg[, cols, drop = FALSE]
    names(tbl) <- c("Identifiant", "Rubrique", "Groupe", "Prévisionnel",
                    "Notes")
    tbl$Action <- ""
    reactable_std(
      tbl,
      colonnes_euro = "Prévisionnel",
      colonnes_grasses = c("Identifiant", "Rubrique"),
      colonnes_largeur = c(Identifiant = 120, Rubrique = 220,
                           Groupe = 140, `Prévisionnel` = 120,
                           Notes = 200, Action = 100),
      renderers = list(
        Action = creer_cellule_actions_config(tbl)
      ),
      searchable = FALSE,
      pagination = FALSE
    )
  })

  # Alertes de configuration (port v1, A14 — alertes_config_ventilation) :
  # « budget non ventilé » + « sur-ventilation » RESTENT sur cette page
  # (décision utilisateur du 26/12/2026 — révision : c'est ici que les
  # rubriques et leurs prévisionnels sont définis ; l'explicatif du
  # « non ventilé » — budget total HORS frais de gestion moins la somme
  # des prévisionnels — est une AIDE CONTEXTUELLE (bulle « ? ») pour
  # alléger l'alerte) ; « identifiants manquants » + « doublons »
  # (relatifs aux lignes) aussi.
  output$vent_config_alertes <- renderUI({
    al <- alertes_config_ventilation(rv_vent$config, budget_total())
    alertes <- list()
    if (!is.null(al$non_ventile)) {
      alertes[[length(alertes) + 1]] <- tags$p(
        class = "mb-1",
        icon("circle-info"),
        " Budget prévisionnel non ventilé : ",
        tags$strong(label_euro(al$non_ventile)),
        aide_tip(paste0(
          "Budget prévisionnel total, hors frais de gestion, moins la ",
          "somme des prévisionnels des rubriques de ventilation définies ",
          "ici."))
      )
    }
    if (isTRUE(al$sur_ventilation)) {
      alertes[[length(alertes) + 1]] <- tags$p(
        class = "mb-1 text-danger",
        icon("triangle-exclamation"),
        tags$strong(
          paste0(" La somme des prévisionnels des rubriques dépasse le ",
                 "budget prévisionnel total.")
        )
      )
    }
    if (al$ids_manquants > 0) {
      alertes[[length(alertes) + 1]] <- tags$p(
        class = "mb-1 text-danger",
        icon("triangle-exclamation"),
        tags$strong(
          paste0(al$ids_manquants,
                 " ligne(s) sans identifiant (rubrique ou prévisionnel ",
                 "renseigné(s)) — la modale bloque ces lignes à la saisie ",
                 "; un fichier importé peut en contenir.")
        )
      )
    }
    if (length(al$doublons)) {
      alertes[[length(alertes) + 1]] <- tags$p(
        class = "mb-1 text-danger",
        icon("triangle-exclamation"),
        tags$strong(
          paste0("Identifiant(s) en doublon : ",
                 paste(al$doublons, collapse = ", "),
                 " (seule la première ligne est retenue pour l'affichage ",
                 "et les jointures).")
        )
      )
    }
    if (!length(alertes))
      return(NULL)
    # Alerte « neutre » (info) si seul le « non ventilé » s'applique,
    # sinon alerte warning (au moins un point de vigilance).
    klass <- if (al$ids_manquants > 0 || length(al$doublons) ||
                 isTRUE(al$sur_ventilation))
      "alert alert-warning py-2" else "alert alert-info py-2"
    tags$div(class = klass, alertes)
  })

  # État d'édition de la modale rubrique :
  #   - `index` : NULL = ajout ; indice 1-based dans l'état brut = édition ;
  #   - `index_suppression` : indice en attente de CONFIRMATION dans la
  #     modale de suppression (décision du 26/12/2026 — le bouton « Supprimer »
  #     par ligne demande confirmation).
  rv_cfg_edition <- reactiveValues(index = NULL, index_suppression = NULL)

  # Groupes déjà existants (suggestions du champ Groupe de la modale).
  groupes_config <- function(cfg) {
    if (is.null(cfg) || !nrow(cfg) || !"groupe" %in% names(cfg))
      return(character())
    as.character(cfg$groupe)
  }

  observeEvent(input$vent_cfg_ajouter, {
    rv_cfg_edition$index <- NULL
    showModal(modale_rubrique_ui(NULL,
                                 groupes = groupes_config(rv_vent$config)))
  }, ignoreInit = TRUE)

  # MODIFIER PAR LIGNE (lien de la colonne Action — input priorité
  # « event », cf. creer_cellule_actions_config) : indice dans l'état
  # BRUT (table sans tri/recherche/pagination — cf. commentaire de la
  # table). La modale d'édition remplace la sélection par cases +
  # bouton « Modifier » (décision du 26/12/2026).
  observeEvent(input$vent_cfg_modifier_ligne, {
    idx <- suppressWarnings(as.integer(input$vent_cfg_modifier_ligne))
    cfg <- rv_vent$config
    if (is.na(idx) || is.null(cfg) || !nrow(cfg) ||
        idx < 1 || idx > nrow(cfg))
      return()
    rv_cfg_edition$index <- idx
    showModal(modale_rubrique_ui(
      cfg[idx, , drop = FALSE],
      groupes = groupes_config(cfg)))
  }, ignoreInit = TRUE)

  # SUPPRIMER PAR LIGNE — ouvre la modale de CONFIRMATION (l'indice est
  # mémorisé ; la suppression effective a lieu sur
  # input$vent_cfg_supp_confirmer).
  observeEvent(input$vent_cfg_supprimer_ligne, {
    idx <- suppressWarnings(as.integer(input$vent_cfg_supprimer_ligne))
    cfg <- rv_vent$config
    if (is.na(idx) || is.null(cfg) || !nrow(cfg) ||
        idx < 1 || idx > nrow(cfg))
      return()
    aff <- rv_vent$affectations
    id <- if (!is.null(cfg$id_ventilation[idx]))
      trimws(as.character(cfg$id_ventilation[idx])) else NA_character_
    n_aff <- if (!is.na(id) && nzchar(id) &&
                 !is.null(aff) && nrow(aff))
      sum(!is.na(aff$id_ventilation) &
            trimws(as.character(aff$id_ventilation)) == id)
    else 0L
    rv_cfg_edition$index_suppression <- idx
    showModal(modale_confirmation_suppression_rubrique_ui(
      cfg[idx, , drop = FALSE], n_aff = n_aff))
  }, ignoreInit = TRUE)

  # SUPPRESSION EFFECTIVE (confirmation) — décision utilisateur du
  # 26/12/2026 : les affectations qui pointaient sur la rubrique
  # supprimée deviennent « non ventilées » (id_ventilation vidé, NOTES
  # CONSERVÉES — desaffecter_rubriques) ; ce n'est PAS le cas des
  # orphelines importées (E4.5 — jamais supprimées). Garde : si un DOUBLON
  # de l'identifiant subsiste dans la configuration (feuille importée),
  # les affectations ne sont pas détachées (la rubrique existe toujours).
  observeEvent(input$vent_cfg_supp_confirmer, {
    idx <- rv_cfg_edition$index_suppression
    rv_cfg_edition$index_suppression <- NULL
    removeModal()
    cfg <- rv_vent$config
    if (is.null(idx) || is.na(idx) || is.null(cfg) || !nrow(cfg) ||
        idx < 1 || idx > nrow(cfg))
      return()
    id <- if (!is.null(cfg$id_ventilation[idx]))
      trimws(as.character(cfg$id_ventilation[idx])) else NA_character_
    rv_vent$config <- retirer_lignes_config(cfg, idx)
    rv_vent$saisie_locale <- TRUE
    n_aff <- 0L
    if (!is.na(id) && nzchar(id)) {
      aff <- rv_vent$affectations
      if (!is.null(aff) && nrow(aff)) {
        n_aff <- sum(!is.na(aff$id_ventilation) &
                       trimws(as.character(aff$id_ventilation)) == id)
        subsiste <- id %in% trimws(as.character(
          rv_vent$config$id_ventilation %||% character()))
        if (n_aff > 0 && !isTRUE(subsiste)) {
          rv_vent$affectations <- desaffecter_rubriques(aff, id)
        }
      }
    }
    showNotification(
      paste0(
        "Rubrique supprimée.",
        if (n_aff > 0)
          paste0(" ", n_aff, " affectation(s) redeviennent « non ventilée(s) »",
                 " (notes conservées).")
        else ""
      ),
      type = "message", duration = 8)
  }, ignoreInit = TRUE)

  # Enregistrement de la modale rubrique — validation BLOQUANTE
  # (valider_rubrique : identifiant obligatoire et unique, rubrique
  # obligatoire) : en cas d'échec, notification d'erreur et la modale
  # RESTE ouverte.
  observeEvent(input$vent_cfg_sauver, {
    id <- input$vent_cfg_id
    rubrique <- input$vent_cfg_rubrique
    idx_ed <- rv_cfg_edition$index
    cfg <- rv_vent$config
    id_orig <- if (!is.null(idx_ed) && !is.null(cfg) && nrow(cfg) &&
                   idx_ed <= nrow(cfg))
      cfg$id_ventilation[idx_ed] else NULL
    val <- valider_rubrique(
      id, rubrique,
      ids_existants = if (!is.null(cfg)) cfg$id_ventilation else character(),
      id_modifie = id_orig
    )
    if (!val$ok) {
      showNotification(val$raison, type = "error", duration = 10)
      return()   # la modale reste ouverte
    }
    # Prévisionnel (champ TEXTE — point OU virgule décimal, décision du
    # 26/12/2026) : analyse tolérante (lire_montant_saisi) ; champ vide
    # -> NA (colonne optionnelle) ; saisie non vide mais NON analysable
    # -> validation BLOQUANTE (notification, la modale reste ouverte).
    saisie_prev <- input$vent_cfg_previsionnel
    prev <- NA_real_
    if (!is.null(saisie_prev) && nzchar(trimws(as.character(saisie_prev)))) {
      prev <- lire_montant_saisi(saisie_prev)
      if (is.na(prev)) {
        showNotification(
          paste0("Le prévisionnel « ", trimws(as.character(saisie_prev)),
                 " » n'est pas un montant valide (ex. : 1500 ou 1500,50)."),
          type = "error", duration = 10)
        return()   # la modale reste ouverte
      }
    }
    # Normalisation : chaînes vides -> NA.
    vide_na <- function(x) {
      x <- trimws(as.character(x %||% ""))
      if (!nzchar(x)) NA_character_ else x
    }
    ligne <- tibble::tibble(
      id_ventilation = trimws(as.character(id)),
      rubrique = trimws(as.character(rubrique)),
      groupe = vide_na(input$vent_cfg_groupe),
      previsionnel = prev,
      notes = vide_na(input$vent_cfg_notes)
    )
    rv_vent$config <- maj_ligne_config(cfg, ligne,
                                       id_modifie = id_orig,
                                       index = idx_ed)
    # RENOMMAGE — propagation aux affectations (décision utilisateur du
    # 26/12/2026) : les dépenses déjà affectées à la rubrique basculent
    # sur le NOUVEL identifiant (renommer_rubrique) — un renommage ne
    # crée donc PAS d'orphelines. Sans effet hors édition, si l'id est
    # inchangé/vide, ou si aucune affectation ne pointe sur l'ancien id.
    id_avant <- trimws(as.character(id_orig %||% NA_character_))
    id_apres <- trimws(as.character(id %||% NA_character_))
    n_reprop <- 0L
    if (!is.null(idx_ed) && !is.na(id_avant) && nzchar(id_avant) &&
        !is.na(id_apres) && nzchar(id_apres) &&
        !identical(id_avant, id_apres)) {
      aff <- rv_vent$affectations
      if (!is.null(aff) && nrow(aff)) {
        n_reprop <- sum(!is.na(aff$id_ventilation) &
                          trimws(as.character(aff$id_ventilation)) ==
                          id_avant)
        if (n_reprop > 0)
          rv_vent$affectations <- renommer_rubrique(aff, id_avant, id_apres)
      }
    }
    rv_vent$saisie_locale <- TRUE
    removeModal()
    rv_cfg_edition$index <- NULL
    showNotification(
      if (is.null(idx_ed)) "Rubrique ajoutée."
      else if (n_reprop > 0)
        paste0("Rubrique modifiée — ", n_reprop,
               " affectation(s) réaffectée(s) au nouvel identifiant.")
      else "Rubrique modifiée.",
      type = "message")
  }, ignoreInit = TRUE)

  # --- Page « Affectation des dépenses » (E4.2 + E4.5) -------------

  # Table d'affectation COMPLÈTE (dépenses + état en mémoire). La
  # configuration jointe est la version NORMALISÉE (config_ventilation_etat
  # : dédupliquée — une feuille importée avec doublons ne dupliquerait
  # pas les dépenses dans la jointure).
  tbl_aff <- reactive(
    table_affectation(depenses(), rv_vent$affectations,
                      config_ventilation_etat())
  )

  # Table FILTRÉE (filtres de la page — exercice, nature, CFI, eOTP,
  # source, recherche ; révision du 26/12/2026 : le filtre RUBRIQUE est
  # supprimé, CFI/eOTP/source ajoutés — la restriction CFI/eOTP passe
  # par `ids` (ids_cfi_eotp sur le tableau intermédiaire, même
  # mécanisme que la page Dépenses)). Les selects sont rendus dans un
  # output DÉDIÉ (vent_affectation_filtres) — jamais dans le même
  # output que la table (piège du remontage, AGENTS.md).
  tbl_aff_filtree <- reactive({
    filtrer_lignes_affectation(
      tbl_aff(),
      annee = input$filtre_aff_annee,
      nature = input$filtre_aff_nature,
      source = input$filtre_aff_source,
      ids = ids_cfi_eotp(tbl_inter(), input$filtre_aff_cfi,
                         input$filtre_aff_eotp),
      recherche = input$filtre_aff_recherche
    )
  })

  output$vent_affectation_filtres <- renderUI({
    filtres_affectation_ui(tbl_aff(), tbl_inter())
  })

  # Table d'affectation : montants numériques formatés par reactable
  # (colFormat, locale fr — même convention que le détail des dépenses) ;
  # colonne « id_ventilation » MASQUÉE (lue côté serveur par les
  # renderers) ; AUCUNE colonne de sélection (l'affectation par lot est
  # supprimée — révision du 26/12/2026) ; les cellules « Ventilation »
  # et « Notes » sont CLIQUABLES (édition en place —
  # creer_cellule_edition_affectation / creer_cellule_edition_note +
  # script délégué du <head> : le contrôle s'ouvre ancré sur la
  # cellule). « Ventilation » PRÉCÈDE « Notes » (décision utilisateur
  # du 26/12/2026) ; la note vide affiche « — » (cellule restant
  # cliquable).
  output$vent_affectation_table <- renderReactable({
    tbl <- tbl_aff_filtree()
    if (is.null(tbl) || !nrow(tbl)) {
      # Table vide (aucune dépense chargée) — même contrat de colonnes.
      return(reactable_std(
        tibble::tibble(
          id_depense = character(), annee = numeric(),
          nature = character(), description = character(),
          montant = numeric(), id_ventilation = character(),
          Ventilation = character(), notes = character()),
        searchable = FALSE, pagination = FALSE))
    }
    aff <- tbl |>
      dplyr::rename(Identifiant = id_depense, `Année` = annee,
                    Nature = nature, Description = description,
                    Montant = montant, `Notes` = notes)
    reactable_std(
      aff,
      colonnes_euro = "Montant",
      colonnes_largeur = c(Identifiant = 140, `Année` = 70,
                           Nature = 110, Montant = 110,
                           Ventilation = 160, `Notes` = 150),
      colonnes_cachees = "id_ventilation",
      renderers = list(
        Ventilation = creer_cellule_edition_affectation(aff, "Identifiant"),
        `Notes` = creer_cellule_edition_note(aff, "Identifiant", "Notes")
      )
    )
  })

  # ÉDITION EN PLACE d'une cellule (décision utilisateur du 26/12/2026
  # — remplace la modale individuelle et l'affectation par lot) : le
  # select « Ventilation » d'une ligne envoie {id, valeur}
  # (Shiny.setInputValue priorité « event » ; valeur '' = non ventilée).
  # L'état est clée par id_depense (affectations_maj). Feedback : la
  # table se re-rend (valeur à jour) + l'encadré de sauvegarde passe en
  # warning (saisie en mémoire) — pas de notification (édite unitaire).
  observeEvent(input$vent_cellule_affectation, {
    dat <- input$vent_cellule_affectation
    if (is.null(dat) || is.null(dat$id))
      return()
    id <- as.character(dat$id)
    iv <- dat$valeur
    iv <- if (is.null(iv) || !nzchar(trimws(as.character(iv))))
      NA_character_ else trimws(as.character(iv))
    # Garde : la rubrique doit exister (ou '' = non ventilée) — le
    # select ne propose que des rubriques valides, sauf état périmé
    # entre le rendu de la table et le clic (rubrique supprimée entre
    # les deux).
    cfg_ids <- config_ventilation_etat()$id_ventilation
    if (!is.na(iv) && !(iv %in% cfg_ids)) {
      showNotification(
        paste0("La rubrique « ", iv, " » n'existe plus dans la ",
               "configuration."),
        type = "error", duration = 8)
      return()
    }
    rv_vent$affectations <- affectations_maj(
      rv_vent$affectations, id, id_ventilation = iv)
    rv_vent$saisie_locale <- TRUE
  }, ignoreInit = TRUE)

  # Cellule « Note » : le textarea envoie {id, note} (note libre —
  # trim ; vide -> NA). Les notes libres ne sont jamais touchées par
  # une affectation de rubrique (id_ventilation seul — inchangé).
  observeEvent(input$vent_cellule_note, {
    dat <- input$vent_cellule_note
    if (is.null(dat) || is.null(dat$id))
      return()
    id <- as.character(dat$id)
    note <- trimws(as.character(dat$note %||% ""))
    note <- if (!nzchar(note)) NA_character_ else note
    rv_vent$affectations <- affectations_maj(
      rv_vent$affectations, id, notes = note)
    rv_vent$saisie_locale <- TRUE
  }, ignoreInit = TRUE)

  # Choix du select « Ventilation » de l'édition en place — envoyés au
  # client par message personnalisé « vent_rubriques_choix » (le script
  # délégué du <head> les stocke dans window.__ventRubriques ; lus à
  # l'ouverture d'un contrôle). Même mécanisme que « nav_visibilite » :
  # un premier envoi éventuellement perdu (client pas encore prêt) est
  # sans risque — la configuration ne devient non vide qu'après un
  # import, client déjà connecté.
  observe({
    session$sendCustomMessage("vent_rubriques_choix", list(
      choix = choix_rubriques_vent(config_ventilation_etat())))
  })

  # Affectations ORPHELINES (E4.5) : dépense non retrouvée (cas A —
  # fichier de dépenses non chargé) ou rubrique inconnue (cas B —
  # supprimée). JAMAIS supprimées automatiquement : l'état est clée par
  # id_depense, les affectations sont rejouées quand le fichier manquant
  # est chargé. L'alerte n'apparaît que si des dépenses sont chargées
  # (sinon tout serait en cas A — non informatif).
  orph_aff <- reactive({
    dep <- depenses()
    if (is.null(dep) || !nrow(dep))
      return(NULL)
    detecter_affectations_orphelines(
      rv_vent$affectations,
      ids_depenses = as.character(dep$id),
      ids_config = config_ventilation_etat()$id_ventilation
    )
  })

  output$vent_orphelines_alerte <- renderUI({
    alerte_orphelines_ui(orph_aff())
  })

  observeEvent(input$vent_orph_voir, {
    orph <- orph_aff()
    if (is.null(orph) || !nrow(orph))
      return()
    showModal(modale_orphelines_ui(orph, config_ventilation_etat()))
  }, ignoreInit = TRUE)

  observeEvent(input$vent_orph_tout_supprimer, {
    orph <- orph_aff()
    if (is.null(orph) || !nrow(orph))
      return()
    showModal(modale_confirmation_orphelines_ui(nrow(orph)))
  }, ignoreInit = TRUE)

  # Suppression des orphelines — UNIQUEMENT par cette action explicite
  # (décision E4.5), avec confirmation préalable.
  observeEvent(input$vent_orph_confirmer, {
    orph <- orph_aff()
    if (!is.null(orph) && nrow(orph)) {
      n <- nrow(orph)
      rv_vent$affectations <- retirer_orphelines(rv_vent$affectations, orph)
      rv_vent$saisie_locale <- TRUE
      showNotification(
        paste0(n, " affectation(s) orpheline(s) supprimée(s)."),
        type = "message")
    }
    removeModal()
  }, ignoreInit = TRUE)

  # --- Export du fichier de ventilation : encadré de sauvegarde -------
  # (décision E4 — export depuis les pages « Ventilation » ; décision
  # utilisateur du 26/12/2026 : l'ancien bloc « Exporter la ventilation »
  # — select de format + bouton unique — est REMPLACÉ par un encadré de
  # rappel de sauvegarde, présent sur les pages « Rubriques
  # (configuration) » ET « Affectation des dépenses », avec deux
  # boutons de téléchargement DIRECTS XLSX / ODS — PAS de CSV, le
  # contrat du fichier impose DEUX feuilles). L'export porte sur l'ÉTAT
  # en mémoire (rv_vent) : configuration (colonnes du contrat) +
  # affectations — seules les lignes avec rubrique OU note sont
  # exportées ; les ORPHELINES sont conservées (E4.5 — le fichier reste
  # complet pour les sessions suivantes). Nomenclature v1 :
  # ventilation_budgetaire_<slug>.<ext> (pas de date — le fichier
  # d'origine peut être remplacé à la ré-importation).
  # UNE instance PAR PAGE (ids suffixés « cfg » / « aff » — les deux
  # pages coexistent dans le DOM bslib, les ids doivent être uniques).
  enregistrer_encadre_sauvegarde <- function(suffixe) {
    output[[paste0("vent_sauvegarde_", suffixe)]] <- renderUI({
      cfg <- rv_vent$config
      aff <- rv_vent$affectations
      # Affiché une fois la ventilation constituée (fichier importé ou
      # rubriques créées dans l'app) — sinon rien à sauvegarder.
      if ((is.null(cfg) || !nrow(cfg)) && (is.null(aff) || !nrow(aff)))
        return(NULL)
      encadre_sauvegarde_ventilation_ui(
        suffixe, locale = isTRUE(rv_vent$saisie_locale))
    })
    output[[paste0("vent_dl_xlsx_", suffixe)]] <- downloadHandler(
      filename = function()
        nom_export_ventilation(champ_meta(metas(), "nom"), "xlsx"),
      content = function(fichier)
        ecrire_ventilation(
          construire_export_ventilation(rv_vent$config,
                                        rv_vent$affectations),
          fichier, "xlsx")
    )
    output[[paste0("vent_dl_ods_", suffixe)]] <- downloadHandler(
      filename = function()
        nom_export_ventilation(champ_meta(metas(), "nom"), "ods"),
      content = function(fichier)
        ecrire_ventilation(
          construire_export_ventilation(rv_vent$config,
                                        rv_vent$affectations),
          fichier, "ods")
    )
  }
  enregistrer_encadre_sauvegarde("cfg")
  enregistrer_encadre_sauvegarde("aff")

  # --- Page « Consommation par rubrique » (E4) ---------------------

  # Agrégat de consommation (dépenses jointes à l'état — une affectation
  # vers une rubrique absente de la configuration tombe en « Non
  # ventilées », comme la v1).
  conso_vent <- reactive({
    consommation_ventilation(
      depenses_ventilees(depenses(), rv_vent$affectations,
                         config_ventilation_etat()))
  })

  # Budget non ventilé — calculé sur la configuration BRUTE (les
  # prévisionnels des lignes sans identifiant sont compris dans la somme,
  # comme la v1 : previsionnel_non_ventile). NULL si pas de budget.
  non_ventile_vent <- reactive(
    alertes_config_ventilation(rv_vent$config, budget_total())$non_ventile
  )

  output$vent_conso_plot_zone <- renderUI({
    conso <- conso_vent()
    if (is.null(conso)) {
      return(tags$p(
        class = "note-explicative",
        icon("circle-info"),
        " Aucune dépense ventilée à afficher : chargez des dépenses, puis ",
        "affectez-les à des rubriques (page « Affectation des dépenses »)."
      ))
    }
    # Hauteur DYNAMIQUE : une facette par rubrique (configuration +
    # consommation), plus une pour « Non ventilées » si prévisionnel non
    # ventilé — comme la v1 (facet_grid rows = vars(rubrique)). 55 px par
    # facette + 30 px de marge pour la légende (décision utilisateur du
    # 26/12/2026) ; plafond de sécurité 2400 px.
    cfg <- config_ventilation_etat()
    nv <- non_ventile_vent()
    n_rub <- length(union(
      cfg$id_ventilation,
      conso$id_ventilation[!is.na(conso$id_ventilation)]))
    if (!is.null(nv) && nv != 0)
      n_rub <- n_rub + 1
    hauteur <- min(2400, 55 * n_rub + 30)
    plotOutput("vent_conso_plot", height = hauteur)
  })

  # Graphe STATIQUE (décision D5 — ggplot, pas de plotly).
  output$vent_conso_plot <- renderPlot({
    p <- plot_conso_ventilation(conso_vent(), config_ventilation_etat(),
                                non_ventile_vent())
    if (is.null(p))
      return(ggplot2::ggplot() + ggplot2::annotate(
        "text", x = 0.5, y = 0.5, label = "Aucune donnée à afficher") +
        ggplot2::theme_void())
    p
  })

  # --- Tuiles tableaux (S21 — décision utilisateur du 26/12/2026) -----
  # L'ancienne table de synthèse HTML (dans la tuile du graphe) est
  # remplacée par DEUX tableaux, chacun dans sa tuile — même format que
  # les tableaux de référence (Synthèse / Vue annuelle), SEUL le
  # regroupement des lignes change (groupes + rubriques, intitulés en
  # tan — creer_style_ligne_groupe). Pas de pagination ni de recherche :
  # le regroupement doit rester intact (l'ancienne table affichait toutes
  # les lignes ; la recherche écarterait les lignes d'en-tête de groupe).

  # « Consommation du budget » — format de la tuile homonyme de la
  # Synthèse : Prévisionnel / Consommé / Part consommée / Disponible,
  # ligne « Total » en GRAS, négatifs en rouge, part > 100 % en rouge +
  # barre proportionnelle en fond (creer_style_part_consommee).
  output$tuile_conso_budget_vent <- renderUI({
    conso <- conso_vent()
    if (is.null(conso))
      return(NULL)
    tbl <- tableau_conso_budget_rubrique(conso, config_ventilation_etat(),
                                         non_ventile_vent())
    if (is.null(tbl))
      return(NULL)

    col_label <- "GROUPE / rubrique de ventilation"
    cols_montants <- intersect(
      c("Prévisionnel", "Consommé", "Disponible"), names(tbl))

    # Styles COMPOSÉS par colonne (même mécanisme que la tuile «
    # Consommation du budget » de la Synthèse) : « Total » en gras ;
    # lignes de groupe (titre tan / gras) ; négatifs en rouge (montants) ;
    # part > 100 % en rouge + barre (Part consommée).
    styles <- setNames(lapply(names(tbl), function(col) {
      base <- NULL
      if (identical(col, "Part consommée"))
        base <- creer_style_part_consommee()
      else if (col %in% cols_montants)
        base <- style_rouge_negatif()
      st_groupe <- creer_style_ligne_groupe(
        tbl$type_ligne, tan = identical(col, col_label))
      st_total <- function(value, rowIndex)
        if (identical(tbl$type_ligne[rowIndex], "total"))
          list(fontWeight = "bold")
      function(value, rowIndex) {
        out <- st_total(value, rowIndex)
        out <- c(out, st_groupe(value, rowIndex))
        if (!is.null(base)) {
          r <- base(value, rowIndex)
          if (!is.null(r))
            out <- c(out, r)
        }
        out
      }
    }), names(tbl))

    card(
      card_header(icon("percent"), "Consommation du budget"),
      reactable_std(
        tbl,
        colonnes_euro = cols_montants,
        # Largeur des colonnes numériques (demande utilisateur du
        # 26/12/2026) : réduites pour que la colonne des INTITULÉS
        # (groupe / rubrique — largeur flexible) prenne l'espace restant.
        colonnes_largeur = c("Prévisionnel" = 105, "Consommé" = 100,
                             "Part consommée" = 95, "Disponible" = 105),
        # « Part consommée » : pourcentage via le renderer (label_pourcent
        # — « — » pour NA) ; les DONNÉES restent NUMÉRIQUES (tri + barre
        # calculée sur la valeur brute — comme la Synthèse).
        renderers = list(
          `Part consommée` = function(value, rowIndex)
            label_pourcent(value)
        ),
        pagination = FALSE,
        searchable = FALSE,
        styles = styles,
        # Colonne technique de regroupement (stylage des lignes) — jamais
        # affichée (même mécanisme que les colonnes masquées de tbl_depenses).
        colonnes_cachees = "type_ligne"
      )
    )
  })

  # « Consommation annuelle » — format du tableau homonyme de la Vue
  # annuelle : UNE colonne par année + « Total » en GRAS (colonne),
  # négatifs en rouge. Pas de ligne « Total » (comme la référence).
  output$tuile_conso_annuelle_vent <- renderUI({
    conso <- conso_vent()
    if (is.null(conso))
      return(NULL)
    tbl <- tableau_conso_annuelle_rubrique(conso, config_ventilation_etat(),
                                           non_ventile_vent())
    if (is.null(tbl))
      return(NULL)

    col_label <- "GROUPE / rubrique de ventilation"
    cols_montants <- setdiff(names(tbl), col_label)

    card(
      card_header(icon("table"), "Consommation annuelle"),
      reactable_std(
        tbl,
        colonnes_euro = cols_montants,
        colonnes_grasses = "Total",
        pagination = FALSE,
        searchable = FALSE,
        # Lignes de groupe : titre tan (première colonne) + gras ;
        # montants : gras si ligne de groupe + rouge si négatif.
        styles = setNames(lapply(names(tbl), function(col) {
          fragments <- list()
          if (identical(col, col_label))
            fragments <- c(fragments, list(creer_style_ligne_groupe(
              tbl$type_ligne, tan = TRUE)))
          else if (col %in% cols_montants)
            fragments <- c(fragments, list(
              creer_style_ligne_groupe(tbl$type_ligne),
              style_rouge_negatif()))
          function(value, rowIndex) {
            out <- list()
            for (f in fragments) {
              r <- f(value, rowIndex)
              if (!is.null(r))
                out <- c(out, r)
            }
            out
          }
        }), names(tbl)),
        colonnes_cachees = "type_ligne"
      )
    )
  })

  # --- Page Synthèse : panneau métadonnées (E1.6b) ------------------
  output$meta_panel <- renderUI({
    m <- metas()
    if (is.null(m))
      return(NULL)

    lignes <- lister_metas(m, budget_total())

    infos <- card(
      class = "meta-card",
      # Icône « i cerclé » (même icône que la note de la tuile
      # « Consommation du budget » — cohérence visuelle, retour
      # utilisateur du 26/12/2026).
      card_header(icon("circle-info"), "Informations générales"),
      tags$dl(
        class = "meta-dl",
        lapply(lignes, function(l) {
          tags$div(class = "meta-ligne",
                   tags$dt(l$label),
                   tags$dd(l$valeur))
        })
      )
    )

    # La carte « Répartition budgétaire prévisionnelle » a été déplacée
    # vers la page « Vue annuelle » (décision utilisateur du 26/12/2026)
    # — elle y est rendue en reactable sous l'intitulé « Prévisionnel
    # annuel » (une colonne par année, colonne « Total » en gras —
    # orientation non transposée, décision du 26/12/2026).
    tags$div(class = "meta-panel", infos)
  })

  # --- Export PDF — rapport Quarto/Typst (E5) --------------------------
  # Lien « Rapport » dans la NAVBAR (item de droite — décision utilisateur
  # du 26/12/2026 : « une icône PDF avec intitulé rapport dans la navbar
  # sera aussi efficace et plus accessible » — la sidebar est repliable et
  # souvent masquée, la navbar est toujours visible). Rendu via nav_item +
  # renderUI (garde-fou conservé : le lien n'apparaît que dès que des
  # métadonnées OU des dépenses sont chargées — le rapport a alors au
  # moins une section à montrer ; sinon le <li> est vide, donc invisible).
  # Classe « tbb-lien-nav » (PAS « nav-link » — voir css_tbb : le plugin
  # Tab de Bootstrap résout le href des .nav-link comme sélecteur de
  # panneau) + petit espacement icône/texte (.rapport-nav-link).
  output$export_pdf_zone <- renderUI({
    if (is.null(metas()) && is.null(depenses()))
      return(NULL)
    downloadLink(
      "rapport_pdf",
      tagList(icon("file-pdf"), " Rapport"),
      class = "tbb-lien-nav rapport-nav-link",
      title = "Générer le rapport PDF du projet (Quarto/Typst)"
    )
  })

  output$rapport_pdf <- downloadHandler(
    filename = function()
      nom_fichier_rapport(champ_meta(metas(), "nom")),
    content = function(fichier) {
      # Trace DE DÉMARRAGE dans le log Shiny : si cette ligne N'APPARAÎT
      # PAS alors que l'utilisateur a cliqué sur « Rapport », la requête
      # de téléchargement n'atteint PAS le handler (proxy amont, session
      # morte, app pas redémarrée…) — diagnostic à distance du « 500 sans
      # log » (26/12/2026). Aucune donnée utilisateur (chemin technique
      # seulement) — RGPD respecté.
      message("[TBB] Export PDF — début (cwd = ", getwd(),
              ", USER = ", Sys.getenv("USER", "?"), ")")
      # Répertoire de TRAVAIL de session (règle absolue AGENTS.md : rien
      # ne reste sur le serveur — tempdir() est nettoyé par Shiny à la
      # fin de session). Réinitialisé à chaque export (pas de résidu
      # entre deux exports d'une même session).
      dossier <- file.path(tempdir(), "rapport_pdf")
      unlink(dossier, recursive = TRUE)
      dir.create(dossier, recursive = TRUE)

      # 1. Ressources du rapport — constructeurs gt (rapport_tableaux.R)
      #    et polices TTF (Open Sans), copiées depuis le dépôt : le .qmd
      #    les référence par chemins RELATIFS (Quarto résout par rapport
      #    au fichier d'entrée).
      file.copy(file.path(dossier_v2, "rapport_tableaux.R"), dossier)
      dir.create(file.path(dossier, "polices"), recursive = TRUE)
      file.copy(list.files(file.path(dossier_v2, "polices"),
                           full.names = TRUE),
                file.path(dossier, "polices"))
      #    Template Typst personnalisé (bloc titre, en-tête/pied de page,
      #    bordures des tableaux — référencé par `template:` dans le YAML
      #    du .qmd) + logo TBB (surtitre de la page de titre — marque du
      #    bandeau ; image("logo.svg") se résout relatif au dossier du
      #    .qmd).
      file.copy(file.path(dossier_v2, "rapport", "rapport-template.typ"),
                dossier)
      file.copy(file.path(dossier_v2, "www", "brand", "logo.svg"),
                dossier)

      # 2. Graphes PNG 300 dpi — MÊMES fonctions pures que les renderPlot
      #    de l'app (plot_conso_annuelle / plot_conso_ventilation) ;
      #    hauteur DYNAMIQUE comme les zones de l'app (55 px par facette
      #    + 30 px de marge — converti en pouces à 96 dpi).
      graphes <- list()

      conso_an <- conso_annuelle()
      rep_an <- repartition()
      p_annuel <- plot_conso_annuelle(conso_an, rep_an)
      if (!is.null(p_annuel)) {
        annees <- union(
          if (is.null(conso_an)) character(0) else as.character(conso_an$annee),
          if (is.null(rep_an)) character(0) else as.character(rep_an$annee))
        n <- max(1L, length(unique(annees)))
        ggsave(file.path(dossier, "graphe_annuel.png"), p_annuel,
               width = 6.5, height = min(8.5, 0.573 * n + 0.31), dpi = 300)
        graphes$annuel <- list(
          fichier = "graphe_annuel.png",
          legende = "Prévisionnel et consommation par exercice."
        )
      }

      # Graphe de ventilation SEULEMENT si la ventilation est définie
      # (aucune rubrique ni affectation → section 3 omise du rapport —
      # bug du 26/12/2026, cf. ventilation_definie dans v2/rapport.R).
      p_vent <- if (ventilation_definie(config_ventilation_etat(),
                                        rv_vent$affectations))
        plot_conso_ventilation(conso_vent(), config_ventilation_etat(),
                               non_ventile_vent())
      else NULL
      if (!is.null(p_vent)) {
        cfg <- config_ventilation_etat()
        nv <- non_ventile_vent()
        n_rub <- length(union(
          cfg$id_ventilation,
          conso_vent()$id_ventilation[!is.na(conso_vent()$id_ventilation)]))
        if (!is.null(nv) && nv != 0)
          n_rub <- n_rub + 1
        ggsave(file.path(dossier, "graphe_ventilation.png"), p_vent,
               width = 6.5, height = min(8.5, 0.573 * n_rub + 0.31), dpi = 300)
        graphes$ventilation <- list(
          fichier = "graphe_ventilation.png",
          legende = "Consommation par rubrique de ventilation."
        )
      }

      # 3. Données + .qmd — données SÉRIALISÉES en code R (dput) dans le
      #    .qmd (PAS de saveRDS/readRDS, règle absolue).
      donnees <- construire_donnees_rapport(
        metas = metas(),
        repartition = repartition(),
        depenses = depenses(),
        tbl_inter = tbl_inter(),
        affectations = rv_vent$affectations,
        config_vent = config_ventilation_etat(),
        conso_vent = conso_vent(),
        non_ventile = non_ventile_vent(),
        graphes = graphes
      )
      generer_qmd_rapport(donnees, file.path(dossier, "rapport.qmd"), dossier)

      # 4. Compilation (quarto render --to typst — « --to pdf » forcerait
      #    LaTeX, piège AGENTS.md) + copie du PDF vers la destination du
      #    downloadHandler.
      pdf <- compiler_rapport(dossier)
      message("[TBB] Export PDF — compilation OK (", pdf, ")")
      file.copy(pdf, fichier, overwrite = TRUE)
    }
  )
}

shinyApp(ui, server)
