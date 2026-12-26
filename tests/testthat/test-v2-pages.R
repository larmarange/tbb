# Tests v2 — pages E1 : consommation annuelle + détail des dépenses.
#
# Vérifie le portage depuis la v1 en FONCTIONS PURES (tableau de synthèse,
# alerte D9, grapge ggplot, table du détail, mécanisme d'export) —
# obtenues via tbb_v2_charger() (évaluation de v2/app_dev.R hors session
# Shiny). Les rendus Shiny (plot/tableau/alerte) sont vérifiés au
# navigateur ; ici on teste la logique.

# Jeu de dépenses synthétique (formes attendues par consommation_annuelle)
dep_syn <- function() {
  tibble::tibble(
    annee       = c(2025, 2025, 2026),
    nature      = c("Fonctionnement", "Fonctionnement", "Missions"),
    reserve     = c(1000, 0, 500),
    engage      = c(200, 0, 0),
    paye        = c(100, 0, 0),
    bloque      = c(0, 0, 0),
    montant     = c(1300, 0, 500),
    id          = c("dep_1", "dep_2", "dep_3"),
    description = c("d1", "d2", "d3"),
    notes       = c("note dep 1", NA_character_, "note dep 3")
  )
}

rep_syn <- function() {
  tibble::tibble(
    annee  = c(2025, 2025),
    type   = c("Fonctionnement", "Missions"),
    montant = c(2000, 400)
  )
}

test_that("v2 consommation_annuelle : agrégation par (année, nature)", {
  env <- tbb_v2_charger()
  conso <- env$consommation_annuelle(dep_syn())
  expect_null(env$consommation_annuelle(NULL))
  expect_equal(nrow(conso), 2)
  expect_equal(
    conso |> dplyr::arrange(annee, nature) |> dplyr::pull(consomme),
    c(1300, 500)
  )
})

test_that("v2 tableau_consommation_annuelle : transposé (natures en colonnes)", {
  env <- tbb_v2_charger()
  conso <- env$consommation_annuelle(dep_syn())

  # Sans prévisionnel : natures en en-têtes de colonnes (coin = espace,
  # pas de nom vide — cf. commentaire de la fonction), lignes = années
  # + Total consommé
  tbl <- env$tableau_consommation_annuelle(conso, NULL)
  expect_equal(names(tbl), c(" ", "Fonctionnement", "Missions", "TOTAL"))
  expect_equal(nrow(tbl), 3)
  expect_equal(tbl[[1]], c("2025", "2026", "Total consommé"))
  # Montants formatés en euros (chaînes)
  expect_type(tbl$`Fonctionnement`, "character")
  # Fonctionnement en 2025 = 1300 ; colonne TOTAL = somme des natures
  expect_equal(tbl$`Fonctionnement`[1], env$label_euro(1300))
  expect_equal(tbl$TOTAL[3], env$label_euro(1800))
  expect_null(env$tableau_consommation_annuelle(NULL, rep_syn()))

  # Avec prévisionnel : + lignes d'indicateurs (Prévisionnel, Part
  # consommée, Disponible) sous les années
  tbl2 <- env$tableau_consommation_annuelle(conso, rep_syn())
  expect_equal(names(tbl2), c(" ", "Fonctionnement", "Missions", "TOTAL"))
  expect_equal(nrow(tbl2), 6)
  expect_equal(
    tbl2[[1]],
    c("2025", "2026", "Total consommé",
      "Prévisionnel", "Part consommée", "Disponible")
  )
  # Ligne « Part consommée », colonne Fonctionnement (1300 / 2000)
  idx <- which(tbl2[[1]] == "Part consommée")
  expect_equal(
    tbl2$`Fonctionnement`[idx],
    env$label_pourcent(env$div_protegee(1300, 2000))
  )
})

test_that("v2 tableau_consommation_annuelle : « — » sans prévisionnel (A10)", {
  env <- tbb_v2_charger()
  conso <- env$consommation_annuelle(dep_syn())
  # Feuille repartition ne couvrant que Fonctionnement : Missions a un
  # prévisionnel nul → Part consommée = « — » (div_protegee, A10)
  rep_part <- tibble::tibble(annee = 2025, type = "Fonctionnement", montant = 2000)
  tbl <- env$tableau_consommation_annuelle(conso, rep_part)
  # Missions est une colonne ; repérer les lignes d'indicateurs
  idx_prev <- which(tbl[[1]] == "Prévisionnel")
  idx_part <- which(tbl[[1]] == "Part consommée")
  expect_equal(tbl$`Missions`[idx_prev], env$label_euro(0))
  expect_equal(tbl$`Missions`[idx_part], "—")
})

test_that("v2 alertes_natures_sans_previsionnel : D9", {
  env <- tbb_v2_charger()
  conso <- env$consommation_annuelle(dep_syn())
  expect_equal(env$alertes_natures_sans_previsionnel(conso, rep_syn()), character(0))
  # Missions consommée mais absente de repartition → alerte
  rep_part <- tibble::tibble(annee = 2025, type = "Fonctionnement", montant = 2000)
  expect_equal(env$alertes_natures_sans_previsionnel(conso, rep_part), "Missions")
  # Pas de repartition → pas d'alerte (rien à comparer)
  expect_equal(env$alertes_natures_sans_previsionnel(conso, NULL), character(0))
  expect_equal(env$alertes_natures_sans_previsionnel(NULL, rep_syn()), character(0))
})

test_that("v2 plot_conso_annuelle : ggplot statique (D5), sans TOTAL", {
  env <- tbb_v2_charger()
  conso <- env$consommation_annuelle(dep_syn())
  p <- env$plot_conso_annuelle(conso, rep_syn())
  expect_true(ggplot2::is_ggplot(p))
  # Pas de colonne « TOTAL » dans le graphe (décision du 26/12/2026) :
  # seules les années réelles sont facettées (la ligne TOTAL reste dans
  # le tableau de synthèse).
  expect_false("TOTAL" %in% p$data$annee)
  # Sans repartition : le graphe se construit aussi (prévisionnel absent)
  p2 <- env$plot_conso_annuelle(conso, NULL)
  expect_true(ggplot2::is_ggplot(p2))
  expect_false("TOTAL" %in% p2$data$annee)
  expect_false("prévisionnel" %in% p2$data$groupe)
})

test_that("v2 plot_conso_annuelle : prévisionnel seul sans dépense", {
  env <- tbb_v2_charger()
  # Aucune dépense mais métadonnées (feuille repartition) : le graphe
  # affiche SEULEMENT le prévisionnel (décision du 26/12/2026).
  p <- env$plot_conso_annuelle(NULL, rep_syn())
  expect_true(ggplot2::is_ggplot(p))
  expect_equal(as.character(unique(p$data$groupe)), "prévisionnel")
  expect_equal(as.character(unique(p$data$type)), "prévisionnel")
  # Ni NULL des deux côtés
  expect_null(env$plot_conso_annuelle(NULL, NULL))
})

test_that("v2 tbl_depenses : sans ventilation ni avec", {
  env <- tbb_v2_charger()
  dep <- dep_syn()

  expect_null(env$tbl_depenses(NULL))

  # Sans ventilation : Identifiant, pas de Ventilation
  tbl <- env$tbl_depenses(dep)
  expect_true("Identifiant" %in% names(tbl))
  expect_false("Ventilation" %in% names(tbl))
  expect_equal(tbl$Identifiant[1], "dep_1")

  # Avec ventilation : colonnes Ventilation + notes concaténées.
  # dep_1 : note dépense + note ventilation ; dep_2 : note dépense NA →
  # note de ventilation seule (correctif « NA | note ») ; dep_3 non
  # ventillée : Notes d'origine conservées (correctif NA effacé).
  vent <- tibble::tibble(
    id_depense     = c("dep_1", "dep_2"),
    id_ventilation = c("v1", "v2"),
    notes          = c("note vent", "note vent 2")
  )
  config <- tibble::tibble(
    id_ventilation = c("v1", "v2"),
    rubrique       = c("Rubrique A", "Rubrique B"),
    groupe         = c("g1", "g1"),
    previsionnel   = c(1, 2),
    notes          = c(NA, NA)
  )
  tbl2 <- env$tbl_depenses(dep, vent, config)
  expect_true("Ventilation" %in% names(tbl2))
  expect_equal(tbl2$Ventilation[1], "Rubrique A")
  expect_equal(tbl2$`Notes`[1], "note dep 1  |  note vent")
  expect_equal(tbl2$`Notes`[2], "note vent 2")
  expect_equal(tbl2$`Notes`[3], "note dep 3")
})

test_that("v2 tbl_depenses : colonnes auxiliaires ae/cp/bf/sr exclues (mémoire seule)", {
  env <- tbb_v2_charger()
  dep <- dep_syn()
  # Colonnes auxiliaires de depenses() (ae/cp/bf/sr des MAP — sommes
  # brutes des AE/CP/blocages/réservations, décision du 26/12/2026) :
  # conservées en mémoire mais JAMAIS affichées ni exportées (cf.
  # cols_tbl_depenses).
  dep$ae <- c(1000, NA, 500)
  dep$cp <- c(100, NA, 0)
  dep$bf <- c(0, NA, 50)
  dep$sr <- c(1200, NA, 500)

  # Sans ventilation : contrat figé, ni ae ni cp ni bf ni sr.
  tbl <- env$tbl_depenses(dep)
  expect_false("ae" %in% names(tbl))
  expect_false("cp" %in% names(tbl))
  expect_false("bf" %in% names(tbl))
  expect_false("sr" %in% names(tbl))
  expect_equal(
    names(tbl),
    c("Année", "Description", "Total", "Réservé", "Engagé (non payé)",
      "Payé", "Bloqué", "Nature de la dépense", "Identifiant", "Notes")
  )

  # Avec ventilation : même exclusion + « Ventilation » en suffixe.
  vent <- tibble::tibble(id_depense = "dep_1", id_ventilation = "v1",
                         notes = "note")
  config <- tibble::tibble(id_ventilation = "v1", rubrique = "Rubrique A",
                           groupe = "g1", previsionnel = 1, notes = NA)
  tbl2 <- env$tbl_depenses(dep, vent, config)
  expect_false("ae" %in% names(tbl2))
  expect_false("cp" %in% names(tbl2))
  expect_false("bf" %in% names(tbl2))
  expect_false("sr" %in% names(tbl2))
  expect_equal(names(tbl2), c(names(tbl), "Ventilation"))
})

test_that("v2 slug_projet + nom_export_tableau", {
  env <- tbb_v2_charger()
  expect_equal(env$slug_projet("ANRS 12381 PRINCESSE"), "ANRS_12381_PRINCESSE")
  expect_equal(
    env$slug_projet("Dotations UPC, IRD & INSERM 2026"),
    "Dotations_UPC__IRD___INSERM_2026"
  )
  expect_equal(env$slug_projet("Étudeôle-test"), "Etudeole_test")

  nom <- env$nom_export_tableau("depenses", "csv")
  expect_match(nom, "^tbb_depenses_[0-9]{4}-[0-9]{2}-[0-9]{2}\\.csv$")
  nom2 <- env$nom_export_tableau("depenses", "xlsx", "ANRS 12381 PRINCESSE")
  expect_match(
    nom2,
    "^tbb_depenses_ANRS_12381_PRINCESSE_[0-9]{4}-[0-9]{2}-[0-9]{2}\\.xlsx$"
  )
})

test_that("v2 ecrire_export_tableau : csv2 / xlsx / ods, facteurs en texte", {
  env <- tbb_v2_charger()
  dir <- tempfile("export_test"); dir.create(dir)
  tbl <- tibble::tibble(
    a = c(1.5, 2),
    b = factor(c("x", "y")),
    c = c(NA_real_, 3)
  )

  f_csv <- file.path(dir, "t.csv")
  env$ecrire_export_tableau(tbl, f_csv, "csv")
  lu <- read.csv2(f_csv, stringsAsFactors = FALSE)
  expect_equal(lu$a[1], 1.5)          # décimale « , » relue correctement
  expect_equal(lu$b, c("x", "y"))     # facteur exporté en texte
  expect_true(is.na(lu$c[1]))

  f_x <- file.path(dir, "t.xlsx")
  env$ecrire_export_tableau(tbl, f_x, "xlsx")
  expect_equal(readxl::read_excel(f_x)$b[1], "x")

  f_o <- file.path(dir, "t.ods")
  env$ecrire_export_tableau(tbl, f_o, "ods")
  expect_equal(readODS::read_ods(f_o)$b[1], "x")

  # Table NULL → fichier vide (pas d'erreur) ; format inconnu → erreur
  f_vide <- file.path(dir, "vide.csv")
  env$ecrire_export_tableau(NULL, f_vide, "csv")
  expect_true(file.exists(f_vide))
  expect_error(env$ecrire_export_tableau(tbl, file.path(dir, "t.pdf"), "pdf"))
})

test_that("v2 reactable_std + boutons_export_std : widgets et boutons", {
  env <- tbb_v2_charger()
  rt <- env$reactable_std(tibble::tibble(a = 1:3), colonnes_euro = "a")
  expect_true(inherits(rt, "htmlwidget"))
  expect_true("reactable" %in% class(rt))

  # colonnes_largeur : les largeurs passent dans les définitions de colonnes
  # (colDef width) ; les noms absents du tableau sont filtrés par
  # reactable_std (reactable erroit sur un nom inconnu — cf. colonne
  # « Ventilation » conditionnelle du tableau des dépenses)
  rt2 <- env$reactable_std(
    tibble::tibble(a = 1:3),
    colonnes_largeur = c(a = 80, absente = 50)
  )
  expect_true(inherits(rt2, "htmlwidget"))

  btns <- env$boutons_export_std("depenses")
  html <- as.character(btns)
  expect_match(html, "export_depenses_csv", fixed = TRUE)
  expect_match(html, "export_depenses_xlsx", fixed = TRUE)
  expect_match(html, "export_depenses_ods", fixed = TRUE)
  expect_match(html, "window.print", fixed = TRUE)   # sans cible : page entière

  # Avec cible : « Imprimer » n'imprime que le tableau (imprimer_tableau).
  # Les quotes du sélecteur sont échappées par htmltools dans l'attribut
  # onclick (&#39; / &quot;) — le navigateur les décode ; on vérifie donc la
  # présence de l'appel et de la cible, pas le style de quote.
  html2 <- as.character(env$boutons_export_std("depenses", cible = "#depenses_table"))
  expect_true(grepl("imprimer_tableau(", html2, fixed = TRUE))
  expect_true(grepl("#depenses_table", html2, fixed = TRUE))
  expect_false(grepl("window.print", html2, fixed = TRUE))
})

test_that("v2 : slug_projet fonctionne avec uniquement les paquets de l'app", {
  # Régression (exports) : `fixed` (stringr) était appelé SANS espace de
  # noms dans slug_projet. Dans la session de test, stringr est attaché
  # (chunks v1 du harnais → tidyverse) ; dans l'app, stringr n'est PAS
  # attaché (seuls shiny/bslib/readxl/readODS/dplyr/tidyr/ggplot2/reactable
  # le sont) → erreur 500 « impossible de trouver la fonction fixed » au
  # clic sur un export. On évalue donc l'app dans un sous-processus R frais
  # (--vanilla : aucun .Rprofile) — seuls les library() de l'app y sont
  # attachés, comme dans l'application réelle.
  f <- getOption("tbb_v2_fichier")
  skip_if(is.null(f))
  script <- paste0(
    "env <- new.env(parent = globalenv()); ",
    # suppressPackageStartupMessages : les messages library() (« Attachement
    # du package », conflits masqués) pollueraient la sortie capturée
    "for (e in parse(", shQuote(f), ")) suppressPackageStartupMessages(eval(e, env)); ",
    'cat(env$slug_projet("ANRS 12381 PRINCESSE"))'
  )
  # Via un fichier temporaire (pas de -e : évite tout problème de citation
  # shell du script, qui contient des quotes).
  sf <- tempfile("tbb_slug_")
  on.exit(unlink(sf), add = TRUE)
  writeLines(script, sf)
  out <- suppressWarnings(system2("Rscript", c("--vanilla", sf),
                                  stdout = TRUE, stderr = TRUE))
  expect_equal(attr(out, "status") %||% 0L, 0L,
               info = paste(out, collapse = "\n"))
  expect_equal(paste(out, collapse = ""), "ANRS_12381_PRINCESSE")
})

# --- Statut de dépense + tags de la colonne « Total » (E1, décision du
# --- 26/12/2026) ------------------------------------------------------------
# statut_depense() : règles métier CALCULÉES APRÈS SIMPLIFICATION (les
# composantes reçues sont celles affichées). Les statuts v1 « exercice
# précédent » / « remboursement » sont écartés (états compensés par la
# simplification). Les rendus (tags colorés, info-bulles) sont vérifiés au
# navigateur ; ici la logique pure + le renderer de cellule.

test_that("v2 est_virtuellement_nul : tolérance demi-centime, NA ≠ nul", {
  env <- tbb_v2_charger()
  expect_equal(env$tolerance_euros, 0.005)
  expect_true(env$est_virtuellement_nul(0.004))
  expect_true(env$est_virtuellement_nul(0))
  expect_false(env$est_virtuellement_nul(0.006))
  expect_false(env$est_virtuellement_nul(NA_real_))
})

test_that("v2 statut_depense : les règles métier (+ pas de statut)", {
  env <- tbb_v2_charger()
  sd <- env$statut_depense
  cd <- env$couleurs_depenses

  # Dépense nulle (gris) — remplace le « totalement payé » accidentel de
  # la v1 (0 == 0)
  s <- sd(0, 0, 0, 0)
  expect_equal(s$label, "Dépense nulle")
  expect_equal(s$couleur, cd$inconnu)

  # Totalement payée (vert — fin du processus)
  s <- sd(0, 0, 100, 0)
  expect_equal(s$label, "Totalement payée")
  expect_equal(s$couleur, cd$paye)

  # Fonds bloqués (rouge) — priorité sur réservé et engagé
  s <- sd(30, 20, 50, 10)
  expect_equal(s$label, "Fonds bloqués")
  expect_equal(s$couleur, cd$bloque)

  # En attente (réservation non soldée) (jaune — vigilance)
  s <- sd(30, 0, 70, 0)
  expect_equal(s$label, "En attente (réservation non soldée)")
  expect_equal(s$couleur, cd$reserve)

  # Engagée, non payée (bleu — point de départ)
  s <- sd(0, 100, 0, 0)
  expect_equal(s$label, "Engagée, non payée")
  expect_equal(s$couleur, cd$engage)

  # Engagée, partiellement payée (MÊME bleu — état intermédiaire)
  s <- sd(0, 100, 40, 0)
  expect_equal(s$label, "Engagée, partiellement payée")
  expect_equal(s$couleur, cd$engage)

  # Solde négatif (gris) — engagement négatif non compensable par la
  # simplification (plus grand que bloque + payé)
  s <- sd(0, -50, 0, 0)
  expect_equal(s$label, "Solde négatif")
  expect_equal(s$couleur, cd$inconnu)

  # Pas de statut (label "" + couleur NA) : total NA (défensif)
  s <- sd(NA_real_, 0, 0, 0)
  expect_equal(s$label, "")
  expect_true(is.na(s$couleur))
  # Pas de statut : réserve négative (total < payé, répartition atypique)
  s <- sd(-10, 0, 100, 0)
  expect_equal(s$label, "")
  expect_true(is.na(s$couleur))
})

test_that("v2 statut_depense : tolérance d'un demi-centime", {
  env <- tbb_v2_charger()
  sd <- env$statut_depense
  # Résidu de 0,4 centime entre total et payé → toujours « Totalement payée »
  expect_equal(sd(0.004, 0, 99.996, 0)$label, "Totalement payée")
  # Résidu de 1 centime → PAS « Totalement payée » → réservé (jaune)
  expect_equal(sd(0.01, 0, 99.99, 0)$label,
               "En attente (réservation non soldée)")
  # Bloqué de 0,4 centime → virtuellement nul → pas « Fonds bloqués »
  expect_equal(sd(0, 49.99, 50, 0.004)$label,
               "Engagée, partiellement payée")
  # Payé de 0,4 centime sur une dépense engagée → « non payée »
  expect_equal(sd(0, 100, 0.004, 0)$label, "Engagée, non payée")
})

test_that("v2 statut_depense : vectorisée (une ligne par dépense)", {
  env <- tbb_v2_charger()
  s <- env$statut_depense(c(0, 30, 0, 0),    # réserve
                          c(0, 0, 100, -5),  # engagé
                          c(100, 70, 0, 0),  # payé
                          c(0, 0, 0, 0))     # bloqué
  expect_equal(s$label,
               c("Totalement payée",
                 "En attente (réservation non soldée)",
                 "Engagée, non payée",
                 "Solde négatif"))
})

test_that("v2 creer_cellule_statut : tag coloré + info-bulle, ou valeur brute", {
  env <- tbb_v2_charger()
  statuts <- list(
    label = c("Totalement payée", ""),
    couleur = c("#228833", NA_character_)
  )
  cellule <- env$creer_cellule_statut(statuts)

  # Avec statut : tag .badge-statut, fond = couleur du statut, texte lisible
  # (fg_lisible — vert payé → blanc, décision du 26/12/2026), libellé en
  # info-bulle native (title), montant NUMÉRIQUE formaté en label_euro
  tag <- cellule(1234.5, 1)
  expect_s3_class(tag, "shiny.tag")
  expect_equal(tag$attribs$class, "badge-statut")
  expect_equal(tag$attribs$title, "Totalement payée")
  expect_match(tag$attribs$style, "background-color: #228833")
  expect_match(tag$attribs$style, "color: #ffffff")
  expect_equal(as.character(tag$children[[1]]), "1 234,50 €")

  # Sans statut : valeur numérique formatée en label_euro (pas de tag)
  expect_equal(cellule(99.9, 2), "99,90 €")

  # Cellule DÉJÀ formatée pour l'affichage (chaîne label_euro — décision
  # du 26/12/2026) : reprise telle quelle, avec ou sans statut
  tag2 <- cellule("1 234,50 €", 1)
  expect_equal(as.character(tag2$children[[1]]), "1 234,50 €")
  expect_equal(cellule("99,90 €", 2), "99,90 €")
})

test_that("v2 creer_style_surbrillance : non-nuls détectés en numérique ET en chaînes label_euro", {
  env <- tbb_v2_charger()
  style <- env$creer_style_surbrillance("#eeeeee")

  # numérique (comportement historique) : 0 et NA non surbrillés
  expect_null(style(0, 1))
  expect_null(style(NA_real_, 1))
  expect_equal(style(12.5, 1), list(background = "#eeeeee",
                                    fontWeight = "bold"))

  # chaînes label_euro (décision du 26/12/2026) : « 0,00 € » et « — »
  # (marqueurs du vide et du zéro) non surbrillés ; montants non nuls
  # (y compris négatifs) surbrillés
  expect_null(style("0,00 €", 1))
  expect_null(style("—", 1))
  expect_equal(style("1 234,50 €", 1), list(background = "#eeeeee",
                                            fontWeight = "bold"))
  expect_equal(style("-20,51 €", 1), list(background = "#eeeeee",
                                          fontWeight = "bold"))
})

test_that("v2 style_rouge_negatif : rouge du thème sur les négatifs (chaînes label_euro et numériques)", {
  env <- tbb_v2_charger()
  style <- env$style_rouge_negatif()
  rouge <- list(color = unname(env$couleurs_depenses$bloque))

  # chaînes label_euro : le signe moins préfixe la chaîne -> rouge
  expect_equal(style("-3 374,00 €", 1), rouge)
  expect_equal(style("-0,50 €", 1), rouge)
  # positifs / zéro / vide : pas de style
  expect_null(style("150,00 €", 1))
  expect_null(style("0,00 €", 1))
  expect_null(style("—", 1))
  expect_null(style(NA_character_, 1))

  # numériques : value < 0 -> rouge
  expect_equal(style(-3374, 1), rouge)
  expect_null(style(150, 1))
  expect_null(style(0, 1))
  expect_null(style(NA_real_, 1))
})

test_that("v2 style_rouge_negatif(gris_si_nul = TRUE) : zéros grisés, négatifs toujours rouges", {
  env <- tbb_v2_charger()
  style <- env$style_rouge_negatif(gris_si_nul = TRUE)
  rouge <- list(color = unname(env$couleurs_depenses$bloque))
  gris  <- list(color = "#9a938c")

  # chaînes label_euro : négatif -> rouge (priorité) ; « 0,00 € » -> gris ;
  # positif / vide -> pas de style
  expect_equal(style("-3 374,00 €", 1), rouge)
  expect_equal(style("0,00 €", 1), gris)
  expect_null(style("150,00 €", 1))
  expect_null(style("—", 1))
  expect_null(style(NA_character_, 1))

  # numériques : value < 0 -> rouge ; value == 0 -> gris ; positif -> NULL
  expect_equal(style(-3374, 1), rouge)
  expect_equal(style(0, 1), gris)
  expect_null(style(150, 1))
  expect_null(style(NA_real_, 1))
})

test_that("v2 reactable_std : paramètre styles (composition gras + rouge si négatif)", {
  env <- tbb_v2_charger()
  tbl <- tibble::tibble(
    Exercice = c(2025L, 2026L),
    Total = c(70, -3374),
    `Réservé` = c(0, 100),
    `Engagé (non payé)` = c(0, -3374)
  )
  # « Total » cumule gras (colonnes_grasses) et rouge si négatif (styles) ;
  # « Réservé » cumule surbrillance des non-nuls et rouge ; « Engagé » :
  # rouge seul.
  rt <- env$reactable_std(
    tbl,
    colonnes_grasses = c("Exercice", "Total"),
    surbrillance_non_nul = c(`Réservé` = "#DDCC77"),
    styles = list(
      Total = env$style_rouge_negatif(),
      `Réservé` = env$style_rouge_negatif(),
      `Engagé (non payé)` = env$style_rouge_negatif()
    )
  )
  expect_s3_class(rt, "reactable")
  # RÉGRESSION (closure en boucle + évaluation PARESSEUSE des arguments —
  # bug du 26/12/2026 : `fragments` réaffecté à chaque itération de la
  # boucle, la closure composée lisait sa DERNIÈRE valeur au rendu —
  # styles vides ou uniformes). Chaque colonne doit recevoir SES fragments
  # à elle. On inspecte les styles ÉVALUÉS stockés dans le widget
  # (att$columns[[i]]$style = liste de listes CSS, une par ligne).
  att <- rt$x$tag$attribs
  styles_col <- function(id)
    att$columns[[which(vapply(att$columns,
                              function(c) c$id == id, logical(1)))]]$style
  # Exercice (fragment unique : gras)
  expect_equal(styles_col("Exercice")[[1]]$fontWeight, "bold")
  # Total (2 fragments : gras + rouge) : gras SUR TOUTES les lignes,
  # rouge SEULEMENT sur la ligne négative ; PAS de background (la
  # surbrillance n'est pas demandée sur « Total » — un background
  # trahirait les fragments d'une AUTRE colonne)
  st <- styles_col("Total")
  expect_equal(st[[1]]$fontWeight, "bold")
  expect_null(st[[1]]$color)
  expect_null(st[[1]]$background)
  expect_equal(st[[2]]$fontWeight, "bold")
  expect_equal(st[[2]]$color, unname(env$couleurs_depenses$bloque))
  # Réservé (2 fragments : surbrillance + rouge) : zéro → pas de style
  # (gris_si_nul FALSE) ; non nul → fond pastel + gras
  st_r <- styles_col("Réservé")
  expect_length(st_r[[1]], 0)
  expect_equal(st_r[[2]]$background, env$teinte_cellule("#DDCC77"))
  expect_equal(st_r[[2]]$fontWeight, "bold")
  # Engagé (1 fragment : rouge) — DERNIÈRE colonne de la boucle ici :
  # avec le bug, les colonnes précédentes hériteraient de SES fragments
  st_e <- styles_col("Engagé (non payé)")
  expect_length(st_e[[1]], 0)
  expect_equal(st_e[[2]]$color, unname(env$couleurs_depenses$bloque))
})

test_that("v2 creer_cellule_description : info-bulle sur le descriptif", {
  env <- tbb_v2_charger()
  tbl <- tibble::tibble(
    Description = c("Mission Dakar", "Formation"),
    `Nature de la dépense` = c("Missions", "Fonctionnement"),
    `Identifiant` = c("map_dplt_251241", "dep_2"),
    `Notes` = c("note A", NA_character_)
  )
  colonnes <- c(`Nature de la dépense` = "Nature",
                `Identifiant` = "Identifiant",
                `Notes` = "Notes")
  cellule <- env$creer_cellule_description(tbl, colonnes)

  # Tag avec info-bulle native : une ligne par information, libellés courts
  tag <- cellule("Mission Dakar", 1)
  expect_s3_class(tag, "shiny.tag")
  expect_equal(tag$attribs$class, "description-survol")
  expect_equal(tag$attribs$title,
               "Nature : Missions\nIdentifiant : map_dplt_251241\nNotes : note A")
  expect_equal(as.character(tag$children[[1]]), "Mission Dakar")

  # Note NA ignorée (pas de ligne « Notes : NA »)
  tag2 <- cellule("Formation", 2)
  expect_equal(tag2$attribs$title,
               "Nature : Fonctionnement\nIdentifiant : dep_2")

  # Aucune information disponible (colonne absente / NA) → valeur brute
  tbl2 <- tibble::tibble(Description = "x", Notes = NA_character_)
  c2 <- env$creer_cellule_description(tbl2, c(Notes = "Notes"))
  expect_equal(c2("x", 1), "x")
})

test_that("v2 statuts_colonne_total : aligné sur les colonnes de tbl_depenses", {
  env <- tbb_v2_charger()
  tbl <- tibble::tibble(
    `Total` = c(200, 100),
    `Réservé` = c(0, 30),
    `Engagé (non payé)` = c(0, 0),
    `Payé` = c(200, 70),
    `Bloqué` = c(0, 0)
  )
  ts <- env$statuts_colonne_total(tbl)
  expect_equal(ts$colonne, "Total")
  expect_equal(ts$label,
               c("Totalement payée", "En attente (réservation non soldée)"))
  expect_equal(ts$couleur,
               c(env$couleurs_depenses$paye, env$couleurs_depenses$reserve))
})