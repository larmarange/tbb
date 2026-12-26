# v2/rapport_tableaux.R — constructeurs de tableaux gt du rapport PDF
# (chantier E5).
#
# Ce fichier est COPIÉ dans le tempdir() de la session par le
# downloadHandler « Exporter en PDF » (v2/app_dev.R) et evalué par le
# .qmd généré (Quarto/Typst) via source(). Il doit être AUTOSUFFISANT :
# aucune dépendance à app_dev.R (il tourne hors Shiny, dans la session
# knitr du rapport).
#
# Tous les constructeurs sont PURS : ils reçoivent des tibble DÉJÀ
# calculés par l'application (tableau_conso_budget, tableau_repartition,
# tableau_consommation_annuelle, tableau_conso_exercice_cfi_eotp,
# tbl_depenses, tableau_conso_budget_rubrique,
# tableau_conso_annuelle_rubrique — cf. app_dev.R) et retournent des
# objets gt. Les mises en forme reproduisent les tableaux de l'app
# (en-tête beige de l'app, « Total » en gras, négatifs en rouge,
# surbrillance des composantes, lignes de groupe tan, feu tricolore de la
# « Part consommée », tags de statut) — PALETTE ET SEUILS À SYNCER AVEC
# app_dev.R (couleurs_depenses, couleurs_conso, teinte_cellule,
# fg_lisible, style_rouge_negatif, creer_style_ligne_groupe,
# creer_style_part_consommee).
#
# gt 1.4.0 — deux pièges connus (cf. AGENTS.md « Pièges connus ») :
#   - pour COMBINER des styles dans un tab_style : style = list(...) —
#     c(cell_fill(), cell_text()) lève une erreur ;
#   - fmt_number() affiche les NA en « NA » : les colonnes de montants
#     sont PRÉ-FORMATÉES en chaînes (formater_euro → « — » pour NA,
#     cohérent avec label_euro de l'app) ; les styles (rouge des
#     négatifs, surbrillance) se calculent depuis le tibble NUMÉRIQUE
#     d'origine (les indices de lignes sont stables).
#
# Typst : la police des tableaux est fixée par
# tab_options(table.font.name = "Open Sans") — les TTF embarqués dans
# v2/rapport/polices/ sont rendus accessibles à Typst par l'option de
# format font-paths (cf. v2/rapport.R).

# --- Palette et constantes du rapport (sync app_dev.R) --------------

rapport_police <- "Open Sans"

# Fond des en-têtes de colonnes : BEIGE du fond de l'app (bg du thème
# theme_tbb — retours utilisateur du 26/12/2026 : le pétrole « c'est
# fort » ; beige + texte noir, comme les cartes de l'app).
rapport_fond_entete <- "#f9f7f3"
rapport_rouge <- "#B24C59"           # rouge danger (couleurs_depenses$bloque)
rapport_gris_zero <- "#9a938c"       # zéros grisés (style_rouge_negatif)
rapport_tan_groupe <- "#8f6f56"      # titre des lignes de groupe (tan assombri)
rapport_tolerance <- 0.005           # demi-centime (tolerance_euros)

# Feu tricolore de la « Part consommée » (couleurs_conso de l'app —
# jauge de sévérité, décision du 26/12/2026).
rapport_couleurs_conso <- list(
  ok        = "#228833",  # vert     (< 50 %)
  vigilance = "#CCBB44",  # moutarde (50 – < 85 %)
  alerte    = "#EE6677",  # rouge    (85 – < 100 %)
  critique  = "#AA3377",  # violet   (>= 100 %)
  inconnu   = "#BBBBBB"   # gris     (budget inconnu)
)

# Nom de la colonne « Engagé (non payé) » — l'espace entre « (non » et
# « payé) » est un espace INSÉCABLE (U+00A0 — contrat figé, cf.
# app_dev.R) : la chaîne est construite par ÉCHAPPEMENT pour éviter une
# coquille silencieuse (un espace ordinaire ne matcherait aucune
# colonne).
rapport_col_engage <- paste0("Engagé (non\u00a0payé)")

# Colonnes de composantes de la dépense (noms français de tbl_depenses /
# tableau_conso_exercice_cfi_eotp) et leur couleur (couleurs_depenses).
rapport_composantes <- c("Réservé", rapport_col_engage, "Payé", "Bloqué")
rapport_couleurs_composantes <- c(
  "#CCBB44",  # Réservé (jaune)
  "#4477AA",  # Engagé (non payé) (bleu)
  "#228833",  # Payé (vert)
  "#B24C59"   # Bloqué (rouge foncé)
)
names(rapport_couleurs_composantes) <- rapport_composantes

# --- Helpers de couleur ---------------------------------------------

# Teinte CLAIRE d'une couleur de composante (mélange à du blanc) —
# copie de teinte_cellule() de app_dev.R (fonds de cellules pastel).
rapport_teinte_cellule <- function(couleur, part_couleur = 0.2) {
  rgb <- grDevices::col2rgb(couleur)[, 1]
  melange <- round(rgb * part_couleur + 255 * (1 - part_couleur))
  grDevices::rgb(melange[1], melange[2], melange[3], maxColorValue = 255)
}

# Couleur de texte lisible (noir ou blanc) selon la luminance d'un fond —
# copie de fg_lisible() de app_dev.R (même exception : les couleurs
# saturées payé / bloqué / teal portent du texte blanc).
rapport_fg_lisible <- function(bg) {
  blanc_force <- c("#228833", "#B24C59", "#3b9e95")
  if (tolower(bg) %in% tolower(blanc_force))
    return("#ffffff")
  v <- grDevices::col2rgb(bg)[, 1] / 255
  lin <- ifelse(v <= 0.03928, v / 12.92, ((v + 0.055) / 1.055)^2.4)
  lum <- 0.2126 * lin[1] + 0.7152 * lin[2] + 0.0722 * lin[3]
  if (lum > 0.179) "#000000" else "#ffffff"
}

# Luminance relative WCAG d'une couleur hex (pour la rule d'assombrissement).
rapport_luminance <- function(couleur) {
  v <- grDevices::col2rgb(couleur)[, 1] / 255
  lin <- ifelse(v <= 0.03928, v / 12.92, ((v + 0.055) / 1.055)^2.4)
  0.2126 * lin[1] + 0.7152 * lin[2] + 0.0722 * lin[3]
}

# Couleur de TEXTE d'une couleur de sévérité sur fond blanc : les
# couleurs claires du feu tricolore (moutarde #CCBB44, ~1,9:1) seraient
# illisibles en 9 pt — elles sont ASSOMBRIES (RGB × 0,62) dès que la
# luminance dépasse 0,25. Règle déterministe, documentée ici (pas de
# nouvelle couleur « inventée » à la main).
rapport_couleur_texte_severite <- function(couleur) {
  if (rapport_luminance(couleur) > 0.25) {
    rgb <- grDevices::col2rgb(couleur)[, 1]
    sombre <- round(rgb * 0.62)
    return(grDevices::rgb(sombre[1], sombre[2], sombre[3],
                          maxColorValue = 255))
  }
  couleur
}

# Couleur du texte de la « Part consommée » (décision utilisateur du
# 26/12/2026 : la BARRE de l'app est remplacée par du texte coloré) :
# rouge hors [0 ; 100 %] (règle de l'app — creer_style_part_consommee),
# sinon couleur de sévérité (assombrie pour la lisibilité). NA → pas de
# couleur (cellule « — »).
rapport_couleur_part <- function(v) {
  if (is.na(v))
    return(NA_character_)
  if (v > 1 || v < 0)
    return(rapport_rouge)
  rapport_couleur_texte_severite(rapport_couleur_conso(v))
}

# Couleur de sévérité selon la proportion consommée — copie de
# couleur_conso() de app_dev.R (seuils de la v1).
rapport_couleur_conso <- function(prop) {
  if (is.null(prop))
    return(rapport_couleurs_conso$inconnu)
  if (prop < 0.5)  return(rapport_couleurs_conso$ok)
  if (prop < 0.85) return(rapport_couleurs_conso$vigilance)
  if (prop < 1)    return(rapport_couleurs_conso$alerte)
  rapport_couleurs_conso$critique
}

# --- Helpers de formatage (cohérents avec label_euro / label_pourcent) --

# « 1 234,56 € » (séparateur de milliers espace — pas d'espace insécable,
# couverture des glyphes garantie) ; « — » pour NA (comme label_euro).
formater_euro <- function(x) {
  out <- rep("—", length(x))
  ok <- !is.na(x)
  if (any(ok))
    out[ok] <- paste0(
      formatC(x[ok], format = "f", digits = 2, big.mark = " ",
              decimal.mark = ","),
      " €"
    )
  out
}

# « 45,2 % » — même rendu que label_pourcent (scales::percent, accuracy
# 0,1, décimale « , » — PAS d'espace avant le %, cohérent avec l'app) ;
# « — » pour NA.
formater_pourcent <- function(x) {
  out <- rep("—", length(x))
  ok <- !is.na(x)
  if (any(ok))
    out[ok] <- paste0(
      formatC(x[ok] * 100, format = "f", digits = 1, decimal.mark = ","),
      "%"
    )
  out
}

# --- Bases gt et styles réutilisables --------------------------------

# Base commune : en-têtes de colonnes fond BEIGE de l'app + texte noir
# gras (retours utilisateur du 26/12/2026 — ex-pétrole + blanc), police
# Open Sans (embarquée), tableau pleine largeur, padding resserré.
# `taille` en PIXELS (gt n'exporte pas de helper pt — 1 px = 0,75 pt :
# px(12) = 9 pt, px(10,5) ≈ 8 pt).
rapport_gt_base <- function(tbl, taille = gt::px(12)) {
  gt::gt(tbl) |>
    gt::tab_style(
      style = list(
        gt::cell_fill(color = rapport_fond_entete),
        gt::cell_text(weight = "bold", color = "#000000")
      ),
      locations = gt::cells_column_labels(gt::everything())
    ) |>
    gt::tab_options(
      table.font.name = rapport_police,
      table.font.size = taille,
      table.width = gt::pct(100),
      data_row.padding = gt::px(3),
      row_group.padding = gt::px(5)
    )
}

# Mise en GRAS de cellules (toutes colonnes) de lignes données (indices).
rapport_gras_lignes <- function(g, lignes) {
  lignes <- lignes[!is.na(lignes)]
  if (!length(lignes))
    return(g)
  gt::tab_style(
    g,
    style = gt::cell_text(weight = "bold"),
    locations = gt::cells_body(rows = lignes)
  )
}

# Mise en GRAS d'une colonne entière — équivalent de colonnes_grasses de
# reactable_std. `tbl` = tibble SOURCE (numérique) : l'intersection y est
# faite (colonnes absentes ignorées — ex. « Total » absent d'un tableau).
rapport_gras_colonne <- function(g, colonnes, tbl) {
  colonnes <- intersect(colonnes, names(tbl))
  if (!length(colonnes))
    return(g)
  gt::tab_style(
    g,
    style = gt::cell_text(weight = "bold"),
    locations = gt::cells_body(columns = unname(colonnes))
  )
}

# Négatifs en ROUGE et (optionnellement) zéros GRISÉS, colonne par
# colonne — équivalent de style_rouge_negatif() de app_dev.R (tolérance
# demi-centime ; les indices sont calculés depuis le tibble NUMÉRIQUE).
rapport_style_montants <- function(g, tbl, colonnes, gris_si_nul = FALSE) {
  for (col in intersect(colonnes, names(tbl))) {
    v <- suppressWarnings(as.numeric(tbl[[col]]))
    neg <- !is.na(v) & v < -rapport_tolerance
    if (any(neg))
      g <- gt::tab_style(
        g,
        style = gt::cell_text(color = rapport_rouge),
        locations = gt::cells_body(columns = col, rows = which(neg))
      )
    if (isTRUE(gris_si_nul)) {
      nuls <- !is.na(v) & abs(v) < rapport_tolerance
      if (any(nuls))
        g <- gt::tab_style(
          g,
          style = gt::cell_text(color = rapport_gris_zero),
          locations = gt::cells_body(columns = col, rows = which(nuls))
        )
    }
  }
  g
}

# SURBRILLANCE des composantes non nulles : fond clair de la couleur de
# la composante + gras (équivalent de surbrillance_non_nul de
# reactable_std — « Total » hors surbrillance).
rapport_style_surbrillance <- function(g, tbl,
                                       colonnes = rapport_composantes) {
  for (col in intersect(colonnes, names(tbl))) {
    v <- suppressWarnings(as.numeric(tbl[[col]]))
    nz <- !is.na(v) & abs(v) >= rapport_tolerance
    if (!any(nz))
      next
    couleur <- unname(rapport_couleurs_composantes[[col]])
    g <- gt::tab_style(
      g,
      style = list(
        gt::cell_fill(color = rapport_teinte_cellule(couleur)),
        gt::cell_text(weight = "bold")
      ),
      locations = gt::cells_body(columns = col, rows = which(nz))
    )
  }
  g
}

# TAGS DE STATUT de la colonne « Total » (équivalent du renderer
# creer_cellule_statut de l'app : fond plein de la couleur du statut,
# texte lisible (fg_lisible), gras). `statuts` = liste (label, couleur)
# produite par statuts_colonne_total() (app_dev.R) — NA/vide = pas de
# tag. `tbl` = tibble source (garde défensive : colonne « Total »
# absente → pas de tag). Les lignes sont regroupées par couleur (peu
# d'appels tab_style).
rapport_style_tags_statut <- function(g, statuts, tbl) {
  if (is.null(statuts) || !("Total" %in% names(tbl)))
    return(g)
  lbl <- statuts$label
  cou <- statuts$couleur
  avec <- !is.na(lbl) & nzchar(lbl) & !is.na(cou)
  if (!any(avec))
    return(g)
  for (couleur in unique(cou[avec])) {
    idx <- which(avec & cou == couleur)
    g <- gt::tab_style(
      g,
      style = list(
        gt::cell_fill(color = couleur),
        gt::cell_text(color = rapport_fg_lisible(couleur), weight = "bold")
      ),
      locations = gt::cells_body(columns = "Total", rows = idx)
    )
  }
  g
}

# Texte COLORÉ de la « Part consommée » (une couleur par ligne, regroupées).
rapport_style_part <- function(g, valeurs) {
  couleurs <- vapply(valeurs, rapport_couleur_part, character(1))
  avec <- !is.na(couleurs)
  if (!any(avec))
    return(g)
  for (couleur in unique(couleurs[avec])) {
    idx <- which(avec & couleurs == couleur)
    g <- gt::tab_style(
      g,
      style = gt::cell_text(color = couleur),
      locations = gt::cells_body(columns = "Part consommée", rows = idx)
    )
  }
  g
}

# LIGNES DE GROUPE des tableaux de ventilation (équivalent de
# creer_style_ligne_groupe) : titre TAN + gras (première colonne), reste
# de la ligne en gras. `type_ligne` = colonne technique du tibble
# ("groupe" | "rubrique" | "total") — jamais affichée.
rapport_style_groupes <- function(g, type_ligne, col_label) {
  lignes <- which(type_ligne == "groupe")
  if (!length(lignes))
    return(g)
  g <- gt::tab_style(
    g,
    style = gt::cell_text(color = rapport_tan_groupe, weight = "bold"),
    locations = gt::cells_body(columns = col_label, rows = lignes)
  )
  rapport_gras_lignes(g, lignes)
}

# Formatage PRÉALABLE des colonnes de montants (chaînes « 1 234,56 € » /
# « — ») : retourne une copie du tibble formatée. Les styles se calculent
# depuis le tibble NUMÉRIQUE d'origine (indices stables).
rapport_formater_montants <- function(tbl, colonnes) {
  cols <- intersect(colonnes, names(tbl))
  tbl[cols] <- lapply(tbl[cols], formater_euro)
  tbl
}

# Insertion de POINTS DE RUPTURE invisibles (U+200B — espace de largeur
# nulle, point de rupture légal en Unicode) dans une chaîne : après
# chaque souligné et toutes les 12 caractères non-espace. Typst ne casse
# PAS de sa propre initiative les jetons SANS ESPACE trop longs dans les
# cellules de tableau — il les fait DÉBORDER par-dessus la colonne
# suivante (vérifié, typst 0.15.1) ; les identifiants (« map_cmde_… »)
# sont précisément de tels jetons. U+200B étant invisible, un texte qui
# tient s'affiche à l'IDENTIQUE — le point de rupture ne se matérialise
# que quand le jeton doit passer à la ligne. NB : gt échappe les
# soulignés en « \_ » (markup Typst — sinon « _…_ » = ITALIQUE) ;
# l'insertion se fait côté DONNÉES (avant gt), l'échappement gt protège
# le souligné.
rapport_points_rupture <- function(x) {
  vapply(x, function(s) {
    if (is.na(s) || !nzchar(s))
      return(s)
    chars <- strsplit(s, "")[[1]]
    out <- character(0)
    n <- 0L
    for (ch in chars) {
      out <- c(out, ch)
      if (ch == " ") {
        n <- 0L
      } else if (ch == "_") {
        out <- c(out, "\u200b")
        n <- 0L
      } else {
        n <- n + 1L
        if (n >= 12L) {
          out <- c(out, "\u200b")
          n <- 0L
        }
      }
    }
    paste(out, collapse = "")
  }, character(1), USE.NAMES = FALSE)
}

# Formatage PRÉALABLE des colonnes TEXTE : NA / vide → « — » (l'app masque
# Nature / Identifiant / Notes — le « NA » n'y sort jamais ; le rapport les
# rend visibles, décision E5) + points de rupture invisibles (cf.
# rapport_points_rupture). Retourne une copie du tibble.
rapport_formater_textes <- function(tbl) {
  cols <- names(tbl)[vapply(tbl, is.character, logical(1))]
  for (col in cols) {
    v <- tbl[[col]]
    v[is.na(v) | !nzchar(trimws(v))] <- "—"
    tbl[[col]] <- rapport_points_rupture(v)
  }
  tbl
}

# Largeurs de colonnes en POURCENTAGES (cols_width de gt prend des
# FORMULES `col ~ pct(x)` — construites ici dynamiquement : noms de
# colonnes avec espaces / accents / U+00A0 entre backticks). Colonnes
# absentes du tableau ignorées.
rapport_cols_width <- function(g, tbl, largeurs) {
  cols <- intersect(names(largeurs), names(tbl))
  if (!length(cols))
    return(g)
  formules <- lapply(cols, function(col)
    stats::as.formula(paste0("`", col, "` ~ gt::pct(", largeurs[[col]], ")")))
  do.call(gt::cols_width, c(list(g), formules))
}

# Largeurs PAR DÉFAUT (total 100 %) : première colonne (libellé) + reste
# réparti à parts égales. Sans cols_width, Typst rend `columns: n` — des
# colonnes AUTOMATIQUES calées sur le contenu, donc des tableaux qui ne
# remplissent pas la page (constat + retours utilisateur du 26/12/2026 :
# « forcer tous les tableaux en 100 % de largeur ») ; des colonnes en %
# occupent toute la largeur du texte.
rapport_largeurs_defaut <- function(g, tbl, part_label) {
  n <- ncol(tbl)
  if (n < 2)
    return(g)
  reste <- (100 - part_label) / (n - 1)
  largeurs <- c(part_label, rep(reste, n - 1))
  names(largeurs) <- names(tbl)
  rapport_cols_width(g, tbl, largeurs)
}

# --- Constructeurs de tableaux ---------------------------------------

# Table 2 colonnes (label / valeur) — « Informations générales » de la
# Synthèse. `tbl` : tibble à 2 colonnes (la 2e — les VALEURS — est alignée
# à droite). `labels` : renommage interne des colonnes (character(2)) — les
# noms techniques des tibbles (indicateur/valeur, label/valeur) ne doivent
# pas fuir dans le rapport ; la LIGNE D'EN-TÊTE DES COLONNES N'EST PAS
# AFFICHÉE (tab_options(column_labels.hidden) — retour utilisateur du
# 26/12/2026 : le couple label/valeur se suffit) et la PREMIÈRE colonne
# (les libellés) est en GRAS. `taux` : proportion numérique (0–1) de la
# « Taux de consommation » — la VALEUR de cette ligne est rendue en couleur
# feu tricolore (même sémantique que la « Part consommée » des autres
# tableaux ; la ligne est repérée par son libellé en colonne 1).
rapport_gt_2col <- function(tbl, labels = NULL, taux = NULL) {
  if (is.null(tbl))
    return(NULL)
  if (!is.null(labels) && length(labels) == ncol(tbl))
    names(tbl) <- labels
  cols <- names(tbl)
  g <- rapport_gt_base(tbl) |>
    gt::cols_align(align = "right", columns = unname(utils::tail(cols, 1))) |>
    gt::tab_options(column_labels.hidden = TRUE) |>
    gt::tab_style(
      style = gt::cell_text(weight = "bold"),
      locations = gt::cells_body(columns = unname(cols[1]))
    )
  g <- rapport_largeurs_defaut(g, tbl, 68)

  if (!is.null(taux) && !is.na(taux)) {
    lbl <- tbl[[1]]
    idx <- which(!is.na(lbl) & trimws(lbl) == "Taux de consommation")
    if (length(idx) == 1) {
      g <- gt::tab_style(
        g,
        style = gt::cell_text(color = rapport_couleur_part(taux)),
        locations = gt::cells_body(
          columns = unname(utils::tail(cols, 1)), rows = idx)
      )
    }
  }
  g
}

# « Consommation du budget » — tuile homonyme de la Synthèse et page
# « Consommation par rubrique ». `tbl` : tableau_conso_budget() ou
# tableau_conso_budget_rubrique() (colonnes Prévisionnel / Consommé /
# Part consommée / Disponible + ligne « Total »). `type_ligne` : colonne
# technique (tableaux de ventilation — lignes de groupe tan) ou NULL.
rapport_gt_conso_budget <- function(tbl, type_ligne = NULL) {
  if (is.null(tbl))
    return(NULL)

  # Colonne technique de regroupement — JAMAIS affichée (comme
  # colonnes_cachees de l'app).
  if ("type_ligne" %in% names(tbl))
    tbl <- tbl[, setdiff(names(tbl), "type_ligne"), drop = FALSE]

  col_label <- names(tbl)[1]
  cols_montants <- intersect(
    c("Prévisionnel", "Consommé", "Disponible"), names(tbl))
  cols_align <- c(cols_montants,
                  if ("Part consommée" %in% names(tbl)) "Part consommée")

  tbl_fmt <- rapport_formater_montants(tbl, cols_montants)
  if ("Part consommée" %in% names(tbl))
    tbl_fmt[["Part consommée"]] <- formater_pourcent(tbl[["Part consommée"]])

  g <- rapport_gt_base(tbl_fmt) |>
    gt::cols_align(align = "right", columns = unname(cols_align))
  g <- rapport_largeurs_defaut(g, tbl_fmt, 28)

  if (!is.null(type_ligne)) {
    # Ventilation : ligne « Total » (type_ligne == "total") en gras +
    # lignes de groupe (tan / gras).
    g <- rapport_gras_lignes(g, which(type_ligne == "total"))
    g <- rapport_style_groupes(g, type_ligne, col_label)
  } else {
    # Synthèse : la ligne « Total » est celle dont le libellé vaut « Total ».
    g <- rapport_gras_lignes(g, which(tbl[[col_label]] == "Total"))
  }

  g <- rapport_style_montants(g, tbl, cols_montants)
  if ("Part consommée" %in% names(tbl))
    g <- rapport_style_part(g, tbl[["Part consommée"]])
  g
}

# Tables « UNE colonne par année + Total » — « Prévisionnel annuel »
# (tableau_repartition), « Consommation annuelle »
# (tableau_consommation_annuelle) et « Consommation annuelle » de la
# ventilation (tableau_conso_annuelle_rubrique — avec `type_ligne`).
# La colonne « Total » est en GRAS (colonnes_grasses de l'app) ; négatifs
# en rouge ; lignes de groupe tan si `type_ligne`. POLICE RÉDUITE
# (px(10) au lieu de px(12)) si >= 5 années (colonnes) — les tableaux
# se densifient en portrait A4 (retours utilisateur du 26/12/2026).
rapport_gt_annees <- function(tbl, type_ligne = NULL) {
  if (is.null(tbl))
    return(NULL)

  # Colonne technique de regroupement — JAMAIS affichée.
  if ("type_ligne" %in% names(tbl))
    tbl <- tbl[, setdiff(names(tbl), "type_ligne"), drop = FALSE]

  col_label <- names(tbl)[1]
  cols_nums <- setdiff(names(tbl), col_label)

  n_annees <- length(setdiff(cols_nums, "Total"))
  taille <- if (n_annees >= 5) gt::px(10) else gt::px(12)

  tbl_fmt <- rapport_formater_montants(tbl, cols_nums)
  g <- rapport_gt_base(tbl_fmt, taille = taille) |>
    gt::cols_align(align = "right", columns = unname(cols_nums))
  g <- rapport_largeurs_defaut(g, tbl_fmt, 24)

  if ("Total" %in% cols_nums)
    g <- rapport_gras_colonne(g, "Total", tbl)
  if (!is.null(type_ligne))
    g <- rapport_style_groupes(g, type_ligne, col_label)
  g <- rapport_style_montants(g, tbl, cols_nums)
  g
}

# « Consommation par exercice, CFI et eOTP » — tableau agrégé par compte
# (tableau_conso_exercice_cfi_eotp). Les colonnes auxiliaires AE/CP
# (S1 — jamais affichées) sont ÉCARTÉES ici. Mises en forme identiques
# au détail des dépenses : Exercice + Total en gras, surbrillance des
# composantes non nulles, négatifs rouges / zéros grisés
# (gris_si_nul = TRUE — reports d'engagement), tags de statut « Total ».
rapport_gt_conso_exercice <- function(tbl, statuts = NULL) {
  if (is.null(tbl))
    return(NULL)

  tbl <- tbl[, setdiff(names(tbl), c("AE consommés", "CP consommés")),
             drop = FALSE]
  cols_euro <- intersect(c("Total", rapport_composantes), names(tbl))

  tbl_fmt <- rapport_formater_montants(tbl, cols_euro)
  # Police REDUITE (8,25 pt — table dense de 9 colonnes en portrait A4 ;
  # le détail des dépenses, en paysage, est passé à 7,5 pt — retours
  # utilisateur du 26/12/2026).
  g <- rapport_gt_base(tbl_fmt, taille = gt::px(11)) |>
    gt::cols_align(align = "right", columns = unname(cols_euro))

  g <- rapport_gras_colonne(g, c("Exercice", "Total"), tbl)
  g <- rapport_style_surbrillance(g, tbl)
  g <- rapport_style_montants(g, tbl, cols_euro, gris_si_nul = TRUE)
  g <- rapport_style_tags_statut(g, statuts, tbl)

  # Largeurs de colonnes (portraits A4, marge 1 in — cf. v2/rapport.R) :
  # MESUREES en 8,25 pt (typst measure + pdftotext -bbox, déc. 2026) —
  # « 2 101,94 € » ≈ 48 pt, « H02R196 » ≈ 43 pt, « 196R02 » ≈ 37 pt,
  # en-tête « Exercice » ≈ 40 pt, « Fonctionnement » ≈ 72 pt (hyphène sur
  # 2 lignes). cols_width prend des FORMULES (col ~ pct) — construites
  # dynamiquement (noms avec espaces et U+00A0 entre backticks).
  largeurs <- c(Exercice = 9, `Nature de la dépense` = 15, CFI = 8.5,
                eOTP = 10, Total = 11.5, `Réservé` = 11.5,
                setNames(11.5, rapport_col_engage), Payé = 11.5,
                Bloqué = 11.5)
  g <- rapport_cols_width(g, tbl, largeurs)
  g
}

# « Détail des dépenses » (tbl_depenses). CONTRAIREMENT à la table
# affichée dans l'app (où Nature / Identifiant / Notes sont masquées),
# le rapport les REND VISIBLES (décision utilisateur du 26/12/2026 —
# E5). Toutes les lignes (pas de filtres — décision E5). Mises en forme
# comme l'app : Année + Total en gras, surbrillance des composantes non
# nulles, négatifs en rouge (pas de grisage des zéros — comme
# depenses), tags de statut « Total ». La colonne « Ventilation »
# n'existe que si un fichier de ventilation valide est chargé.
rapport_gt_depenses <- function(tbl, statuts = NULL) {
  if (is.null(tbl))
    return(NULL)

  cols_euro <- intersect(c("Total", rapport_composantes), names(tbl))

  tbl_fmt <- rapport_formater_montants(tbl, cols_euro)
  # Colonnes TEXTE : NA / vide → « — » (l'app masque ces colonnes — le
  # « NA » n'y sort jamais ; le rapport les rend visibles, décision E5).
  tbl_fmt <- rapport_formater_textes(tbl_fmt)

  # Police ENCORE PLUS RÉDUITE (7,5 pt — retours utilisateur du
  # 26/12/2026 : « peut-on encore réduire le font-size »).
  g <- rapport_gt_base(tbl_fmt, taille = gt::px(10)) |>
    gt::cols_align(align = "right", columns = unname(cols_euro))

  g <- rapport_gras_colonne(g, c("Année", "Total"), tbl)
  g <- rapport_style_surbrillance(g, tbl)
  g <- rapport_style_montants(g, tbl, cols_euro)
  g <- rapport_style_tags_statut(g, statuts, tbl)

  # Largeurs de colonnes (section PAYSAGE — cf. v2/rapport.R) : la
  # description ABSORBE l'espace (retours utilisateur du 26/12/2026 :
  # « plus de largeur pour description ») ; les colonnes numériques sont
  # réduites au minimum lisible en 7,5 pt (« 1 162,25 € » ≈ 44 pt tient
  # sur une ligne). Total = 100 %.
  largeurs <- c(`Année` = 5, Description = 23, Total = 8.5, `Réservé` = 7,
                setNames(8, rapport_col_engage), Payé = 7, Bloqué = 7,
                `Nature de la dépense` = 9, Identifiant = 9, Notes = 9,
                Ventilation = 7.5)
  g <- rapport_cols_width(g, tbl, largeurs)
  g
}

# --- Tuiles de l'onglet « Synthèse » (raw Typst) -----------------------

# Les tuiles de la Synthèse de l'app (value boxes bslib — vb_budget /
# vb_composantes) sont rendues dans le rapport en RAW Typst (un #grid de
# blocs colorés) et non en tableau gt (retours utilisateur du
# 26/12/2026 : « reprendre les tuiles de l'onglet Synthèse au lieu d'un
# tableau »). Le .qmd émet le bloc via un chunk R `knitr::asis_output`
# (OBLIGATOIRE — un cat() normal ferait échapper les lignes `#` et
# envelopperait les clôtures ; cf. v2/rapport.R) — les clôtures
# ```{=typst} font partie du retour, pandoc en fait un bloc brut.

# Couleurs de marque (sync app_dev.R — couleurs_depenses) : pétrole pour
# « Budget total (hors frais de gestion) », teal de la marque pour
# « Disponible ».
rapport_couleurs_marque <- c(
  "Budget total (hors frais de gestion)" = "#003d4c",
  "Disponible" = "#3b9e95"
)

# Échappe une chaîne pour du contenu Typst (dans [...]) : antislash,
# crochets, # et @ (sinon interpretés comme markup / expression).
rapport_echapper_typst <- function(x) {
  x <- gsub("\\", "\\\\", x, fixed = TRUE)
  x <- gsub("[", "\\[", x, fixed = TRUE)
  x <- gsub("]", "\\]", x, fixed = TRUE)
  x <- gsub("#", "\\#", x, fixed = TRUE)
  x <- gsub("@", "\\@", x, fixed = TRUE)
  x
}

# Fond d'une tuile selon son libellé — même palette que les value boxes
# de l'app : couleurs de marque, TEINTE CLAIRE du feu tricolore pour la
# consommation, couleurs PLEINES des composantes (fg_lisible pour le
# texte — cf. value_box_depense de app_dev.R).
rapport_fond_tuile <- function(label, taux = NULL) {
  if (label %in% names(rapport_couleurs_marque))
    return(unname(rapport_couleurs_marque[label]))
  if (label %in% names(rapport_couleurs_composantes))
    return(unname(rapport_couleurs_composantes[label]))
  if (identical(label, "Consommation du budget"))
    return(rapport_teinte_cellule(rapport_couleur_conso(taux)))
  rapport_couleurs_conso$inconnu
}

# UNE tuile : bloc coloré (label 7,5 pt gras + valeur 12 pt gras, saut de
# ligne forcé entre les deux). `label` / `valeur` échappés.
rapport_tuile_typst <- function(label, valeur, fond) {
  fg <- rapport_fg_lisible(fond)
  paste(
    paste0("  block(fill: rgb(\"", fond, "\"), radius: 4pt, width: 100%,",
           " inset: (top: 7pt, bottom: 8pt, left: 10pt, right: 10pt))["),
    paste0("    #set text(fill: rgb(\"", fg, "\"))"),
    paste0("    #text(size: 7.5pt, weight: \"bold\")[",
           rapport_echapper_typst(label), "] \\"),
    "    #v(2pt)",
    paste0("    #text(size: 12pt, weight: \"bold\")[",
           rapport_echapper_typst(valeur), "]"),
    "  ],",
    sep = "\n"
  )
}

# Groupe de tuiles du rapport : tibble `synthese` (groupe / label / valeur
# — construire_donnees_rapport) → une grille Typst par groupe, précédée
# du titre de groupe (même libellé que les h5 de l'app). Retour COMPLET
# (clôtures ```{=typst} incluses) pour un chunk R `knitr::asis_output` ;
# character(0) si rien à rendre. `taux` : proportion numérique (0–1) pour
# la couleur feu tricolore de la tuile « Consommation du budget ».
# Un `#v` d'air est émis EN TÊTE du bloc : le bloc suit immédiatement le
# titre de niveau 1 de la section (« Synthèse ») et sans lui le titre de
# groupe collait au titre de section (retour utilisateur du 26/12/2026).
rapport_typst_tuiles <- function(synthese, taux = NULL) {
  if (is.null(synthese) || nrow(synthese) == 0)
    return(character(0))
  blocs <- c("#v(0.9em)")
  for (grp in unique(synthese$groupe)) {
    rows <- synthese[synthese$groupe == grp, , drop = FALSE]
    n <- nrow(rows)
    tuiles <- vapply(seq_len(n), function(i)
      rapport_tuile_typst(rows$label[i], rows$valeur[i],
                          rapport_fond_tuile(rows$label[i], taux)),
      character(1))
    blocs <- c(blocs,
      paste0("#text(size: 9.5pt, weight: \"bold\", fill: rgb(\"#3d3935\"))[",
             rapport_echapper_typst(grp), "]"),
      "#v(4pt)",
      "#grid(",
      paste0("  columns: (", paste(rep("1fr", n), collapse = ", "), "),"),
      "  column-gutter: 8pt,",
      "  row-gutter: 8pt,",
      tuiles,
      ")",
      "#v(10pt)")
  }
  c("```{=typst}", blocs, "```")
}