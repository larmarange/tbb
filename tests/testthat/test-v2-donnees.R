# Tests v2 — données E1.1 : dates + import métadonnées (+ ODS).
#
# Vérifie que le PORTAGE À L'IDENTIQUE depuis la v1 est fidèle (mêmes
# résultats que les tests de caractérisation v1 : test-dates.R,
# test-metadonnees.R) et que l'import ODS des métadonnées fonctionne
# (structure identique à l'Excel, seul le conteneur change — note ODS du
# PLAN). Les fonctions v2 sont obtenues via tbb_v2_charger() (évaluation
# de v2/app.R hors session Shiny).

test_that("v2 dates : recoder_dates_excel (série Excel + POSIX, identique v1)", {
  env <- tbb_v2_charger()
  # numéros de série Excel (époque 1900)
  expect_equal(env$recoder_dates_excel(43709), as.Date("2019-09-01"))
  # timestamps POSIX (époque 1970)
  x <- as.numeric(as.POSIXct("2020-01-01 12:00", tz = "UTC"))
  expect_equal(env$recoder_dates_excel(x), as.Date("2020-01-01"))
  # Date intacte + NA géré (A15 : limite documentée)
  d <- as.Date("2020-01-01")
  expect_equal(env$recoder_dates_excel(d), d)
  expect_true(is.na(env$recoder_dates_excel(NA_real_)))
})

test_that("v2 dates : recoder_dates_excel — chaînes de dates formatées (ODS)", {
  env <- tbb_v2_charger()
  # readODS renvoie les cellules datées FORMATÉES en français
  # (« 01/09/2019 », jj/mm/aaaa) au lieu des nums de série readxl :
  # le repli ODS doit les reconvertir (correctif découvert lors de la
  # conversion LibreOffice du modèle / du jeu PRINCESSE).
  expect_equal(env$recoder_dates_excel("01/09/2019"), as.Date("2019-09-01"))
  expect_equal(
    env$recoder_dates_excel(c("01/09/2019", "20/06/2024")),
    as.Date(c("2019-09-01", "2024-06-20"))
  )
  # année courte + repli ISO (cellules non reconnues par dmy)
  expect_equal(env$recoder_dates_excel("01/09/19"), as.Date("2019-09-01"))
  expect_equal(env$recoder_dates_excel("2019-09-01"), as.Date("2019-09-01"))
  # NA préservés ; chaîne non-date -> NA (sans erreur)
  expect_equal(
    env$recoder_dates_excel(c("01/09/2019", NA)),
    as.Date(c("2019-09-01", NA))
  )
  expect_true(is.na(env$recoder_dates_excel("pas une date")))
  # chemin xlsx inchangé : nums de série mélangés à des NA (comportement v1)
  expect_equal(
    env$recoder_dates_excel(c("43709", NA)),
    as.Date(c("2019-09-01", NA))
  )
})

test_that("v2 dates : format_date_fr (français indépendant de la locale, A5)", {
  env <- tbb_v2_charger()
  expect_equal(env$format_date_fr(as.Date("2019-09-01")), "1er septembre 2019")
  expect_equal(env$format_date_fr(as.Date("2019-09-15")), "15 septembre 2019")
  expect_equal(env$format_date_fr(as.Date("2019-09-15"), abbrevie = TRUE),
               "15 sept. 2019")
  expect_equal(env$format_date_fr(as.Date("2020-03-01"), abbrevie = TRUE),
               "1er mars 2020")
  expect_equal(env$format_date_fr(NA), NA_character_)
})

test_that("v2 transformer_metas : pivot large + conversions (identique v1)", {
  env <- tbb_v2_charger()
  metas_long <- tibble::tibble(
    id = c("nom", "budget", "frais_gestion", "debut", "fin"),
    valeur = c("X", "54500", "2180", "43709", "45463")
  )
  m <- env$transformer_metas(metas_long)
  expect_equal(m$nom, "X")
  expect_true(is.numeric(m$budget))
  expect_equal(m$budget, 54500)
  expect_equal(m$frais_gestion, 2180)
  expect_equal(m$debut, as.Date(43709, origin = "1899-12-30"))
  expect_equal(m$fin, as.Date(45463, origin = "1899-12-30"))
  # NULL -> NULL ; colonnes absentes tolérées (A2)
  expect_null(env$transformer_metas(NULL))
  m2 <- env$transformer_metas(
    tibble::tibble(id = c("nom", "porteur"), valeur = c("X", "Y"))
  )
  expect_equal(names(m2), c("nom", "porteur"))
})

test_that("v2 lecture_metadonnees : Excel réel (portage v1, A2)", {
  env <- tbb_v2_charger()
  f <- file.path(d_exemples(),
                 "dotation_ceped/metadonnees_dotations_IRD-INSERM-UPC_2026.xlsx")
  skip_if_not(file.exists(f), "jeu d'exemple dotation_ceped absent")
  m <- env$transformer_metas(env$lecture_metadonnees(list(datapath = f)))
  expect_true("cfi" %in% names(m))
  expect_true(is.numeric(m$budget))
  expect_s3_class(m$debut, "Date")
  expect_s3_class(m$fin, "Date")
  expect_true(m$debut < m$fin)
})

test_that("v2 lecture_metadonnees : import ODS (structure identique à l'Excel)", {
  env <- tbb_v2_charger()
  skip_if_not_installed("readODS")
  # Feuille « metadonnees » synthétique : 2 lignes d'en-tête (skip = 2),
  # puis id/description/valeur, puis données — même structure que le
  # gabarit Excel. write_ods pose les noms de colonnes en ligne 1.
  ods_df <- tibble::tibble(
    c1 = c("skip", "id",          "nom",    "budget"),
    c2 = c("skip", "description", "Projet X", "Budget"),
    c3 = c("skip", "valeur",      "X",      "54500")
  )
  tf <- tempfile(fileext = ".ods")
  readODS::write_ods(ods_df, tf, sheet = "metadonnees")

  # Lecture longue : détection .ods par extension, mêmes colonnes validées
  long <- env$lecture_metadonnees(list(datapath = tf, name = "metadonnees.ods"))
  expect_false(is.null(long))
  expect_true(all(c("id", "description", "valeur") %in% names(long)))
  expect_equal(nrow(long), 2L)

  # Transformation : même résultat que via Excel
  m <- env$transformer_metas(long)
  expect_equal(m$nom, "X")
  expect_equal(m$budget, 54500)

  # Fichier invalide (mauvaise extension + feuille absente) -> NULL
  expect_null(env$lecture_metadonnees(list(datapath = tf, name = "x.xlsx")))
})

test_that("v2 lecture_metadonnees : ODS PRINCESSE ≡ XLSX (équivalence complète)", {
  env <- tbb_v2_charger()
  skip_if_not_installed("readODS")
  f_ods <- file.path(d_exemples(), "metadonnees_PRINCESSE.ods")
  f_xlsx <- file.path(d_exemples(), "metadonnees_PRINCESSE.xlsx")
  skip_if_not(file.exists(f_ods) && file.exists(f_xlsx),
              "jeu d'exemple PRINCESSE (ods + xlsx) absent")
  # ODS converti via LibreOffice : les cellules datées y arrivent formatées
  # (« 01/09/2019 ») au lieu des nums de série Excel — le repli ODS de
  # recoder_dates_excel doit rétablir l'équivalence STRICTE avec l'Excel
  # (tous champs confondus : dates debut/fin incluses).
  m_ods <- env$transformer_metas(
    env$lecture_metadonnees(list(datapath = f_ods, name = basename(f_ods)))
  )
  m_xlsx <- env$transformer_metas(
    env$lecture_metadonnees(list(datapath = f_xlsx, name = basename(f_xlsx)))
  )
  expect_true(isTRUE(all.equal(m_ods, m_xlsx)))
})

# --- E1.2 : répartition, personnel, autres dépenses -------------------------
# Les trois chargeurs lisent des feuilles du MÊME fichier métadonnées ;
# l'import ODS est assuré par le lecteur partagé lire_feuille_donnees()
# (déjà éprouvé en E1.1 pour la feuille « metadonnees ») — pas de test ODS
# dupliqué ici. Les colonnes numériques (montant, reserve, paye…) sont
# testées sur données réelles ; les fichiers synthétiques ci-dessous
# utilisent des colonnes caractère SANS NA dans les colonnes numériques
# (replace_na y est alors un no-op — il échouerait en numeric vs character).

test_that("v2 lecture_repartition : données réelles (dotation_ceped)", {
  env <- tbb_v2_charger()
  f <- file.path(d_exemples(),
                 "dotation_ceped/metadonnees_dotations_IRD-INSERM-UPC_2026.xlsx")
  skip_if_not(file.exists(f), "jeu d'exemple dotation_ceped absent")
  r <- env$lecture_repartition(list(datapath = f))
  expect_false(is.null(r))
  expect_true(all(c("annee", "type", "montant") %in% names(r)))
  expect_equal(nrow(r), 8L)
  expect_false(anyNA(r$montant))                    # replace_na appliquée
  expect_setequal(unique(r$type), "Fonctionnement")
})

test_that("v2 lecture_autres_depenses : données réelles (dotation_ceped)", {
  env <- tbb_v2_charger()
  f <- file.path(d_exemples(),
                 "dotation_ceped/metadonnees_dotations_IRD-INSERM-UPC_2026.xlsx")
  skip_if_not(file.exists(f), "jeu d'exemple dotation_ceped absent")
  a <- env$lecture_autres_depenses(list(datapath = f))
  expect_false(is.null(a))
  cols <- c("id", "nature", "annee", "description",
            "reserve", "engage", "paye", "bloque")
  expect_true(all(cols %in% names(a)))
  expect_false("total" %in% names(a))               # colonne total écartée
  expect_true("notes" %in% names(a))                # notes présent (ou ajoutée)
  expect_equal(nrow(a), 17L)                        # lignes à id non NA
  expect_false(anyNA(a$id))
})

test_that("v2 lecture_personnel : données réelles → tibble vide (ids tous NA)", {
  env <- tbb_v2_charger()
  f <- file.path(d_exemples(),
                 "dotation_ceped/metadonnees_dotations_IRD-INSERM-UPC_2026.xlsx")
  skip_if_not(file.exists(f), "jeu d'exemple dotation_ceped absent")
  p <- env$lecture_personnel(list(datapath = f))
  # Les deux jeux d'exemple ont un personnel vide (tous ids NA) : le
  # chargeur doit retourner un tibble vide (et non NULL).
  expect_s3_class(p, "data.frame")
  expect_equal(nrow(p), 0L)
})

test_that("v2 lecture_personnel : fichier synthétique — notes, total, filtrage", {
  env <- tbb_v2_charger()
  skip_if_not_installed("writexl")
  # Feuille « personnel » : 6 lignes de remplissage (skip = 6), en-tête en
  # ligne 7, puis données. Une ligne à id NA teste le filtrage ; la colonne
  # « total » (absente des jeux réels après sélection) doit être écartée et
  # « notes » (absente du fichier) ajoutée. reserve/paye sans NA → replace_na
  # est un no-op (pas d'erreur numeric/character).
  synth <- tibble::tibble(
    a = c(rep("", 6), "id",          "p1", "p2",  NA),
    b = c(rep("", 6), "annee",       "2026", "2026", "2026"),
    c = c(rep("", 6), "description", "Chercheur A", "Chercheur B", "Orphelin"),
    d = c(rep("", 6), "reserve",     "1000", "1500", "2000"),
    e = c(rep("", 6), "paye",        "500",  "600",  "700"),
    f = c(rep("", 6), "total",       "1500", "2100", "2700")
  )
  tf <- tempfile(fileext = ".xlsx")
  writexl::write_xlsx(list(personnel = synth), tf)
  p <- env$lecture_personnel(list(datapath = tf, name = "personnel.xlsx"))
  expect_false(is.null(p))
  expect_equal(nrow(p), 2L)                     # ligne id NA filtrée
  expect_true("notes" %in% names(p))            # notes ajoutée (absente du fichier)
  expect_false("total" %in% names(p))           # total écarté
  expect_false(anyNA(p$id))
})

test_that("v2 lecture_* : fichier NULL -> NULL", {
  env <- tbb_v2_charger()
  expect_null(env$lecture_repartition(NULL))
  expect_null(env$lecture_personnel(NULL))
  expect_null(env$lecture_autres_depenses(NULL))
})

test_that("v2 lecture_* : feuille absente -> NULL", {
  env <- tbb_v2_charger()
  skip_if_not_installed("writexl")
  # Fichier ne contenant qu'une feuille « metadonnees » : les trois
  # chargeurs (feuille absente) doivent retourner NULL (lecture en erreur
  # captée par lire_feuille_donnees, puis contrôle de colonnes).
  met <- tibble::tibble(id = "nom", description = "X", valeur = "Y")
  tf <- tempfile(fileext = ".xlsx")
  writexl::write_xlsx(list(metadonnees = met), tf)
  fich <- list(datapath = tf, name = "metadonnees.xlsx")
  expect_null(env$lecture_repartition(fich))
  expect_null(env$lecture_personnel(fich))
  expect_null(env$lecture_autres_depenses(fich))
})

# --- E1.3 : simplification, assemblage du fichier des dépenses, doublons ----
# Portage des tests de caractérisation v1 (test-simplification.R, cas 1-5
# synthétiques). Le cas 6 (« dotation réelle », qui passe par lecture_map /
# calcul_depenses_map) sera porté en E2, quand l'import MAP sera disponible.

test_that("v2 simplifier_depenses : engagement négatif couvert par les blocages", {
  env <- tbb_v2_charger()
  # |engage| <= bloque : totalité reportée sur les blocages ; engage nul
  dep <- tibble::tibble(reserve = 100, engage = -50, paye = 150, bloque = 80)
  d <- env$simplifier_depenses(dep)
  expect_equal(d$engage, 0)
  expect_equal(d$bloque, 30)
  expect_equal(d$paye, 150)
  expect_equal(d$reserve, 100)
})

test_that("v2 simplifier_depenses : blocages insuffisants, report sur paiements", {
  env <- tbb_v2_charger()
  # |engage| > bloque : blocages épuisés d'abord, puis paiements
  dep <- tibble::tibble(reserve = 0, engage = -100, paye = 60, bloque = 40)
  d <- env$simplifier_depenses(dep)
  expect_equal(d$engage, 0)
  expect_equal(d$bloque, 0)
  expect_equal(d$paye, 0)
})

test_that("v2 simplifier_depenses : paiements insuffisants, solde résiduel", {
  env <- tbb_v2_charger()
  # |engage| > bloque ET |engage corrigé| > paye : simplification partielle
  dep <- tibble::tibble(reserve = 0, engage = -100, paye = 30, bloque = 10)
  d <- env$simplifier_depenses(dep)
  # correction_bloque = 10 -> engage = -90 ; correction_paye = 30 -> engage = -60
  expect_equal(d$engage, -60)
  expect_equal(d$bloque, 0)
  expect_equal(d$paye, 0)
})

test_that("v2 simplifier_depenses : engagement positif ou nul, aucune correction", {
  env <- tbb_v2_charger()
  dep <- tibble::tibble(reserve = 10, engage = 20, paye = 5, bloque = 0)
  d <- env$simplifier_depenses(dep)
  expect_equal(d$engage, 20)
  expect_equal(d$paye, 5)
  expect_equal(d$bloque, 0)
  dep0 <- tibble::tibble(reserve = 0, engage = 0, paye = 0, bloque = 0)
  expect_equal(env$simplifier_depenses(dep0)$engage, 0)
})

test_that("v2 simplifier_depenses : invariant — montant total préservé, par ligne", {
  env <- tbb_v2_charger()
  dep <- tibble::tibble(
    reserve = c(100, 0, 0, 10),
    engage = c(-50, -100, -100, 20),
    paye = c(150, 60, 30, 5),
    bloque = c(80, 40, 10, 0)
  )
  d <- env$simplifier_depenses(dep)
  expect_equal(
    d$reserve + d$engage + d$paye + d$bloque,
    dep$reserve + dep$engage + dep$paye + dep$bloque
  )
  # les colonnes intermédiaires de correction sont retirées
  expect_false(any(c("correction_bloque", "correction_paye") %in% names(d)))
})

test_that("v2 simplifier_depenses : colonnes auxiliaires ae/cp/bf/sr préservées (brutes)", {
  env <- tbb_v2_charger()
  # Dépense MAP à engagement négatif (commande N-1 payée en N) avec un
  # blocage de fond : ae = 20, cp = 50, bf = 30 → engage brut =
  # 20 - 50 - 30 = -60 ; solde réservations = 15. La simplification
  # consomme d'abord le blocage (30), puis reporte le solde (-30) sur
  # les paiements.
  dep <- tibble::tibble(
    nature = "Achat", annee = 2026L, id = "map_x", description = "d",
    reserve = 15, engage = -60, paye = 50, bloque = 30,
    ae = 20, cp = 50, bf = 30, sr = 15, notes = ""
  )
  d <- env$simplifier_depenses(dep)
  # Les colonnes auxiliaires transitent intactes (aucune correction)…
  expect_true(all(c("ae", "cp", "bf", "sr") %in% names(d)))
  expect_equal(d$ae, 20)
  expect_equal(d$cp, 50)           # CP BRUT — conservé telle quelle
  expect_equal(d$bf, 30)           # BLOCAGE BRUT — conservé tel quel
  expect_equal(d$sr, 15)           # RÉSERVATION BRUTE — conservée telle quelle
  # …tandis que `bloque` (30 → 0, intégralement consommé par la
  # correction) et `paye` (50 → 20) sont modifiées : c'est tout l'intérêt
  # de `cp`/`bf` — retrouver les sommes brutes après simplification (la
  # valeur brute du blocage n'est PAS recalculable depuis les composantes
  # affichées). `reserve` n'est pas modifiée — `sr` redondante par
  # sécurité/symétrie (décision du 26/12/2026).
  expect_equal(d$bloque, 0)
  expect_equal(d$paye, 20)
  expect_equal(d$engage, 0)
  expect_equal(d$reserve, 15)
  expect_equal(d$sr, d$reserve)
  # Montant total de la dépense invariant.
  expect_equal(sum(d$reserve + d$engage + d$paye + d$bloque), 35)
})

test_that("v2 assembler_depenses : fusion personnel + autres dépenses", {
  env <- tbb_v2_charger()
  dep_p <- tibble::tibble(id = "p1", annee = 2026, description = "Chercheur",
                          reserve = 1000, paye = 500, notes = "")
  dep_ad <- tibble::tibble(id = "a1", nature = "Fonct.", annee = 2026,
                           description = "Autre", reserve = 0, engage = 200,
                           paye = 100, bloque = 0, notes = "")
  d <- env$assembler_depenses(dep_p, dep_ad, NULL, NULL)
  expect_false(is.null(d))
  expect_equal(nrow(d), 2)
  # préfixes des ids
  expect_true("rh_p1" %in% d$id)
  expect_true("dep_a1" %in% d$id)
  # nature du personnel = « Personnel » ; engage/bloqué mis à 0
  expect_equal(d$nature[d$id == "rh_p1"], "Personnel")
  # montant = reserve + engage + paye + bloque
  expect_equal(d$montant[d$id == "rh_p1"], 1000 + 0 + 500 + 0)
  expect_equal(d$montant[d$id == "dep_a1"], 0 + 200 + 100 + 0)
})

test_that("v2 assembler_depenses : MAP préfixée map_, SIFAC inchangée", {
  env <- tbb_v2_charger()
  dep_map <- tibble::tibble(id = "m1", nature = "Fonct.", annee = 2026,
                            description = "MAP", reserve = 0, engage = 300,
                            paye = 100, bloque = 0, notes = "")
  dep_sifac <- tibble::tibble(id = "sifac_x", nature = "Fonctionnement",
                              annee = 2026, description = "SIFAC",
                              reserve = 0, engage = 50, paye = 50, bloque = 0,
                              notes = "")
  d <- env$assembler_depenses(NULL, NULL, dep_map, dep_sifac)
  expect_equal(nrow(d), 2)
  expect_true("map_m1" %in% d$id)         # MAP préfixée map_
  expect_true("sifac_x" %in% d$id)        # SIFAC déjà préfixée (inchangée)
})

test_that("v2 assembler_depenses : colonnes auxiliaires ae/cp/bf/sr (MAP) conservées", {
  env <- tbb_v2_charger()
  # Dépenses MAP avec les colonnes auxiliaires fournies par
  # calcul_depenses_map() (ae/cp/bf/sr — décision du 26/12/2026 ; à ce
  # stade bf == bloque et sr == reserve, la simplification n'est pas
  # encore appliquée ; engage = ae - cp - bf = 160 - 50 - 10 = 100).
  dep_p <- tibble::tibble(id = "p1", annee = 2026, description = "RH",
                          reserve = 1000, paye = 500, notes = "")
  dep_map <- tibble::tibble(id = "m1", nature = "Achat", annee = 2026,
                            description = "MAP", reserve = 25, engage = 100,
                            paye = 50, bloque = 10, ae = 160, cp = 50, bf = 10,
                            sr = 25, notes = "")
  d <- env$assembler_depenses(dep_p, NULL, dep_map, NULL)
  expect_true(all(c("ae", "cp", "bf", "sr") %in% names(d)))
  # Ligne MAP : valeurs brutes transitées telles quelles.
  m <- d |> dplyr::filter(id == "map_m1")
  expect_equal(m$ae, 160)
  expect_equal(m$cp, 50)
  expect_equal(m$bf, 10)
  expect_equal(m$sr, 25)
  expect_equal(m$montant, 25 + 100 + 50 + 10)
  # Ligne RH : colonnes absentes en amont → NA (AE/CP/blocages/réservations
  # MAP sont une notion propre aux MAP ; ni 0 ni inventé).
  rh <- d |> dplyr::filter(id == "rh_p1")
  expect_true(is.na(rh$ae))
  expect_true(is.na(rh$cp))
  expect_true(is.na(rh$bf))
  expect_true(is.na(rh$sr))
})

test_that("v2 assembler_depenses : sources vides -> NULL", {
  env <- tbb_v2_charger()
  expect_null(env$assembler_depenses(NULL, NULL, NULL, NULL))
  expect_null(env$assembler_depenses(tibble::tibble(), tibble::tibble(),
                                     NULL, NULL))
})

test_that("v2 assembler_depenses : option exclure_nulles filtre (tolérance demi-centime)", {
  env <- tbb_v2_charger()
  dep_p <- tibble::tibble(id = "p1", annee = 2026, description = "A",
                          reserve = 0, paye = 0, notes = "")    # montant 0
  dep_ad <- tibble::tibble(id = "a1", nature = "F", annee = 2026,
                           description = "B", reserve = 100, engage = 0,
                           paye = 0, bloque = 0, notes = "")
  d_tout <- env$assembler_depenses(dep_p, dep_ad, NULL, NULL,
                                   exclure_nulles = FALSE)
  expect_equal(nrow(d_tout), 2)
  d_filtre <- env$assembler_depenses(dep_p, dep_ad, NULL, NULL,
                                     exclure_nulles = TRUE)
  expect_equal(nrow(d_filtre), 1)          # la dépense nulle disparaît
  expect_false(0 %in% d_filtre$montant)

  # Tolérance (décision utilisateur du 26/12/2026) : un résidu flottant
  # < 0,005 € (affiché « 0,00 ») est également masqué — cohérence avec le
  # statut « Dépense nulle » ; au-delà de la tolérance, la ligne reste.
  dep_res <- tibble::tibble(
    id = c("r1", "r2", "r3"), nature = "F", annee = 2026,
    description = c("résidu 0,004", "résidu 0,006", "exact"),
    reserve = c(0.004, 0.006, 0), engage = 0, paye = 0, bloque = 0,
    notes = ""
  )
  d_res <- env$assembler_depenses(NULL, dep_res, NULL, NULL,
                                  exclure_nulles = TRUE)
  expect_equal(d_res$id, "dep_r2")         # seul le résidu > tolérance reste
})

test_that("v2 assembler_depenses : option simplifier applique simplifier_depenses", {
  env <- tbb_v2_charger()
  dep_ad <- tibble::tibble(id = "a1", nature = "F", annee = 2026,
                           description = "Engagement négatif", reserve = 0,
                           engage = -50, paye = 150, bloque = 80, notes = "")
  d <- env$assembler_depenses(NULL, dep_ad, NULL, NULL, simplifier = TRUE)
  # engage -50 couvert par bloque 80 -> engage 0, bloque 30
  expect_equal(d$engage, 0)
  expect_equal(d$bloque, 30)
})

test_that("v2 ids_depenses_dupliques : détecte les id en double (A12)", {
  env <- tbb_v2_charger()
  dep <- tibble::tibble(id = c("a", "b", "a", "c", "b", "a"))
  expect_setequal(env$ids_depenses_dupliques(dep), c("a", "b"))
  # aucun double -> character(0) ; NULL -> character(0)
  expect_equal(env$ids_depenses_dupliques(tibble::tibble(id = c("a", "b"))),
               character(0))
  expect_equal(env$ids_depenses_dupliques(NULL), character(0))
})

# --- E1.4 : totaux budgétaire et des dépenses -------------------------------

test_that("v2 budget_total_hors_fg : somme des 3 types, frais de gestion exclu", {
  env <- tbb_v2_charger()
  rep <- tibble::tibble(
    annee = 2026,
    type = c("Personnel", "Investissement", "Fonctionnement", "Frais de gestion"),
    montant = c(100, 200, 300, 400)
  )
  # 100 + 200 + 300 = 600 ; « Frais de gestion » (400) exclu
  expect_equal(env$budget_total_hors_fg(rep), 600)
  expect_null(env$budget_total_hors_fg(NULL))
})

test_that("v2 total_consomme : somme des quatre composantes", {
  env <- tbb_v2_charger()
  dep <- tibble::tibble(reserve = 100, engage = 50, paye = 30, bloque = 20)
  expect_equal(env$total_consomme(dep), 200)
  expect_null(env$total_consomme(NULL))
})

test_that("v2 total_disponible : budget − consommé (gardes NULL)", {
  env <- tbb_v2_charger()
  rep <- tibble::tibble(annee = 2026, type = "Fonctionnement", montant = 1000)
  dep <- tibble::tibble(reserve = 100, engage = 50, paye = 30, bloque = 20)
  expect_equal(env$total_disponible(dep, rep), 800)   # 1000 − 200
  expect_null(env$total_disponible(dep, NULL))        # pas de budget
  expect_null(env$total_disponible(NULL, rep))        # pas de dépenses
})

test_that("v2 proportion_consomme : ratio + garde division par zéro (A10)", {
  env <- tbb_v2_charger()
  rep <- tibble::tibble(annee = 2026, type = "Fonctionnement", montant = 1000)
  dep <- tibble::tibble(reserve = 100, engage = 50, paye = 30, bloque = 20)
  expect_equal(env$proportion_consomme(dep, rep), 0.2)   # 200 / 1000
  # budget nul -> NULL (A10 : la valueBox n'affiche que le consommé)
  rep0 <- tibble::tibble(annee = 2026, type = "Fonctionnement", montant = 0)
  expect_null(env$proportion_consomme(dep, rep0))
  expect_null(env$proportion_consomme(dep, NULL))
})

test_that("v2 totaux : données réelles — budget_total_hors_fg (dotation_ceped)", {
  env <- tbb_v2_charger()
  f <- file.path(d_exemples(),
                 "dotation_ceped/metadonnees_dotations_IRD-INSERM-UPC_2026.xlsx")
  skip_if_not(file.exists(f), "jeu d'exemple dotation_ceped absent")
  rep <- env$lecture_repartition(list(datapath = f))
  # La répartition dotation_ceped est 100 % « Fonctionnement » : le budget
  # hors frais de gestion = somme de tous les montants.
  expect_equal(env$budget_total_hors_fg(rep),
               sum(rep$montant, na.rm = TRUE))
})

# --- E1.5 : palette couleurs (sens métier), formatage, conso annuelle -------

test_that("v2 palette dépenses : sens métier (décision utilisateur 26/12/2026)", {
  env <- tbb_v2_charger()
  cd <- env$couleurs_depenses
  # Chaque couleur porte le sens métier de l'état : engagé (bleu, départ),
  # réservé (jaune, en attente), payé (vert, fin du processus), bloqué
  # (rouge, problématique) ; prévisionnel (pétrole de marque — cohérent
  # avec le badge « Budget total ») ; disponible = teal de la marque
  # (solde, pas une composante).
  expect_equal(cd$disponible, "#3b9e95")   # teal marque (solde)
  expect_equal(cd$reserve, "#CCBB44")      # jaune (en attente)
  expect_equal(cd$engage, "#4477AA")       # bleu (point de départ)
  expect_equal(cd$paye, "#228833")         # vert (fin du processus)
  expect_equal(cd$bloque, "#B24C59")       # rouge foncé (problématique)
  expect_equal(cd$previsionnel, "#003d4c") # pétrole de marque (graphes)
  expect_equal(cd$inconnu, "#BBBBBB")
  # échelle conso : 5 niveaux, ordre (prévisionnel, bloqué, réservé, engagé,
  # payé) — dérivée de couleurs_depenses, avec DEUX ÉCARTS pour la
  # lisibilité des barres empilées (décision du 26/12/2026) : engagé
  # (non payé) → cyan (le bleu reste la couleur d'Engagé dans
  # tuiles/tableaux) et prévisionnel → pétrole de marque.
  expect_equal(env$echelle_conso,
               c("#003d4c", "#B24C59", "#CCBB44", "#66CCEE", "#228833"))
  # feu tricolore : DÉCOUPLÉ des composantes — séquence propre (vert →
  # moutarde → rouge → violet), hex littéraux
  cc <- env$couleurs_conso
  expect_equal(cc$ok, "#228833")
  expect_equal(cc$vigilance, "#CCBB44")
  expect_equal(cc$alerte, "#EE6677")
  expect_equal(cc$critique, "#AA3377")
  expect_equal(cc$inconnu, "#BBBBBB")
})

test_that("v2 label_euro : format français NA-safe (A1)", {
  env <- tbb_v2_charger()
  expect_equal(env$label_euro(NA), "—")
  expect_equal(env$label_euro(numeric(0)), character(0))   # length 0 conservé
  d <- env$label_euro(1234.5)
  expect_match(d, "234,50")     # décimale « , » + groupe de 3
  expect_match(d, "€")          # suffixe euro
  lv <- env$label_euro(c(1, NA))  # vecteur : formaté + « — »
  expect_match(lv[1], "1,00")
  expect_equal(lv[2], "—")
})

test_that("v2 label_pourcent : décimale « , » NA-safe (A6)", {
  env <- tbb_v2_charger()
  expect_equal(env$label_pourcent(NA), "—")
  expect_match(env$label_pourcent(0.25), "25,0")
})

test_that("v2 div_protegee : division protégée (A10)", {
  env <- tbb_v2_charger()
  expect_equal(env$div_protegee(10, 2), 5)
  expect_true(is.na(env$div_protegee(10, 0)))    # dénominateur nul -> NA
  expect_true(is.na(env$div_protegee(10, NA)))   # dénominateur absent -> NA
})

test_that("v2 label_euro_gras : <strong> si non nul", {
  env <- tbb_v2_charger()
  g <- env$label_euro_gras(50)
  expect_true(grepl("<strong>", g, fixed = TRUE))
  expect_match(g, "50,00")
  g0 <- env$label_euro_gras(0)
  expect_false(grepl("<strong>", g0, fixed = TRUE))
})

test_that("v2 consommation_annuelle : agrégation par (année, nature)", {
  env <- tbb_v2_charger()
  dep <- tibble::tibble(
    annee = c(2025, 2025, 2026),
    nature = c("Fonct.", "Fonct.", "Personnel"),
    reserve = c(100, 200, 50),
    engage = c(10, 20, 5),
    paye = c(5, 5, 5),
    bloque = c(1, 1, 1),
    montant = c(116, 226, 61)
  )
  conso <- env$consommation_annuelle(dep)
  expect_equal(nrow(conso), 2)                    # 2025/Fonct. + 2026/Pers.
  expect_true(all(c("annee", "nature", "reserve", "engage", "paye", "bloque",
                    "consomme") %in% names(conso)))
  l25 <- conso |> dplyr::filter(annee == 2025)
  expect_equal(l25$reserve, 300)                  # 100 + 200
  expect_equal(l25$consomme, 342)                 # 116 + 226
  expect_null(env$consommation_annuelle(NULL))
})

# --- E1.6 : helpers d'affichage (value boxes) + intégration serveur -------

# Lecture d'un output rendu dans un testServer : `$.shinyoutput` et
# `[[.shinyoutput` exigent l'option `shiny.allowoutputreads` ; on l'active
# le temps de la lecture puis on la rétablit.
out_html <- function(output, nom) {
  old <- getOption("shiny.allowoutputreads")
  options(shiny.allowoutputreads = TRUE)
  on.exit(options(shiny.allowoutputreads = old), add = TRUE)
  output[[nom]]$html
}

test_that("v2 fg_lisible : noir/blanc selon la luminance, exceptions en blanc", {
  env <- tbb_v2_charger()
  # Exceptions (décision utilisateur du 26/12/2026) : les couleurs saturées
  # du cycle de la dépense — vert (payé) et rouge foncé (bloqué) — et le
  # teal de la marque (disponible) portent du texte BLANC même si WCAG
  # préférerait le noir (fg_blanc_force).
  expect_equal(env$fg_lisible("#228833"), "#ffffff")  # vert (payé)
  expect_equal(env$fg_lisible("#B24C59"), "#ffffff")  # rouge foncé (bloqué)
  expect_equal(env$fg_lisible("#3b9e95"), "#ffffff")  # teal (disponible)
  # Fonds clairs (luminance > seuil WCAG 0,179) -> texte noir
  expect_equal(env$fg_lisible("#CCBB44"), "#000000")  # jaune (réservé)
  expect_equal(env$fg_lisible("#66CCEE"), "#000000")  # cyan (engagé — graphes)
  expect_equal(env$fg_lisible("#BBBBBB"), "#000000")  # gris (inconnu)
  # Fonds sombres -> texte blanc
  expect_equal(env$fg_lisible("#003d4c"), "#ffffff")  # pétrole (budget)
  expect_equal(env$fg_lisible("#AA3377"), "#ffffff")  # violet (jauge conso)
  expect_equal(env$fg_lisible("#4477AA"), "#ffffff")  # bleu (engagé)
  # Toute la palette reçoit une réponse (noir ou blanc).
  pal <- unlist(env$couleurs_depenses)
  expect_setequal(unique(vapply(pal, env$fg_lisible, character(1))),
                c("#000000", "#ffffff"))
})

test_that("v2 couleur_conso : feu tricolore (seuils 50 / 85 / 100 %)", {
  env <- tbb_v2_charger()
  expect_equal(env$couleur_conso(NULL), "#BBBBBB")     # pas de budget : gris
  expect_equal(env$couleur_conso(0), "#228833")        # < 50 % : vert
  expect_equal(env$couleur_conso(0.4999), "#228833")
  expect_equal(env$couleur_conso(0.5), "#CCBB44")      # 50 – < 85 % : moutarde
  expect_equal(env$couleur_conso(0.8499), "#CCBB44")
  expect_equal(env$couleur_conso(0.85), "#EE6677")     # 85 – < 100 % : rouge
  expect_equal(env$couleur_conso(1), "#AA3377")        # >= 100 % : violet
  expect_equal(env$couleur_conso(1.5), "#AA3377")
})

test_that("v2 nav_dispo_calc : onglets de la navbar selon les sources chargées", {
  env <- tbb_v2_charger()
  f <- env$nav_dispo_calc
  # Rien chargé : aucun onglet additionnel (Synthèse et Aide non concernés —
  # toujours visibles, gérés côté JS). NB : les pages « Détails MAP » /
  # « Détails SIFAC » ont été supprimées (absorbées par la modale de détail
  # — décision du 26/12/2026) ; les clés map/sifac n'existent plus.
  # « affectation » (clé DISTINCTE, révision du 26/12/2026) : masquée
  # quand aucune rubrique n'est définie (rubriques_ok = FALSE par défaut).
  # « detail » (Dépenses) : masqué sans dépense (depenses_ok = FALSE par
  # défaut — décision du 26/12/2026).
  expect_equal(f(FALSE, FALSE, FALSE, FALSE),
               c(conso = FALSE, detail = FALSE, ventilation = FALSE,
                 affectation = FALSE))
  # Métadonnées seules : consommation, ventilation (pas de dépense →
  # « Dépenses » masquée par défaut)
  expect_equal(f(TRUE, FALSE, FALSE, FALSE),
               c(conso = TRUE, detail = FALSE, ventilation = TRUE,
                 affectation = FALSE))
  # Métadonnées avec au moins une dépense (depenses_ok) : « Dépenses »
  expect_equal(f(TRUE, FALSE, FALSE, FALSE, FALSE, TRUE),
               c(conso = TRUE, detail = TRUE, ventilation = TRUE,
                 affectation = FALSE))
  # MAP seule : consommation, ventilation (pas de dépense par défaut)
  expect_equal(f(FALSE, TRUE, FALSE, FALSE),
               c(conso = TRUE, detail = FALSE, ventilation = TRUE,
                 affectation = FALSE))
  # SIFAC seul : consommation, ventilation
  expect_equal(f(FALSE, FALSE, TRUE, FALSE),
               c(conso = TRUE, detail = FALSE, ventilation = TRUE,
                 affectation = FALSE))
  # Ventilation seule : onglet ventilation (configuration des rubriques),
  # pas de dépenses à afficher ailleurs
  expect_equal(f(FALSE, FALSE, FALSE, TRUE),
               c(conso = FALSE, detail = FALSE, ventilation = TRUE,
                 affectation = FALSE))
  # Tout chargé + dépense présente
  expect_equal(f(TRUE, TRUE, TRUE, TRUE, FALSE, TRUE),
               c(conso = TRUE, detail = TRUE, ventilation = TRUE,
                 affectation = FALSE))
  # « Affectation des dépenses » : visible UNIQUEMENT si au moins une
  # rubrique EST définie (rubriques_ok) ET au moins une dépense existe
  # (depenses_ok) — décisions du 26/12/2026
  expect_equal(f(TRUE, TRUE, TRUE, TRUE, TRUE, TRUE),
               c(conso = TRUE, detail = TRUE, ventilation = TRUE,
                 affectation = TRUE))
  expect_equal(f(FALSE, FALSE, FALSE, TRUE, TRUE, TRUE),
               c(conso = FALSE, detail = TRUE, ventilation = TRUE,
                 affectation = TRUE))
  # Sans rubrique définie, même avec toutes les sources : masquée
  expect_false(f(TRUE, TRUE, TRUE, TRUE, FALSE, TRUE)[["affectation"]])
  # Sans dépense, même avec rubriques + toutes les sources : masquée
  # (rien à affecter — décision du 26/12/2026)
  expect_false(f(TRUE, TRUE, TRUE, TRUE, TRUE, FALSE)[["affectation"]])
  # Sans dépense, même avec toutes les sources : « Dépenses » masquée
  # (décision du 26/12/2026)
  expect_false(f(TRUE, TRUE, TRUE, TRUE, TRUE, FALSE)[["detail"]])
})

test_that("v2 valeur_box_conso : « — », montant seul, ou « montant (proportion) »", {
  env <- tbb_v2_charger()
  expect_equal(env$valeur_box_conso(NULL, NULL), "—")
  v <- env$valeur_box_conso(1234.5, NULL)   # pas de budget : montant seul
  expect_match(v, "234,50")
  expect_match(v, "€")
  v2 <- env$valeur_box_conso(1234.5, 0.25)
  expect_match(v2, "234,50")
  expect_match(v2, "25,0%")
})

test_that("v2 serveur : état initial sans fichier — sections masquées", {
  env <- tbb_v2_charger()
  shiny::testServer(env$server, {
    # Aucun fichier chargé : statut en attente. La note « mode partiel »
    # (réservée au cas « dépenses MAP/SIFAC sans métadonnées ») et la
    # section Budget/Composantes de la dépense sont MASQUÉES — rien à
    # afficher (v2 : les métadonnées sont facultatives, cf. PLAN.md) ;
    # titre et marque retombent sur l'identité de l'application.
    expect_match(out_html(output, "statut_metas"), "En attente")
    expect_null(out_html(output, "accueil_note"))
    expect_null(out_html(output, "vb_budget"))
    expect_null(out_html(output, "vb_composantes"))
    expect_match(out_html(output, "titre_projet"),
                 "Tableau de Bord Budgétaire", fixed = TRUE)
    expect_match(out_html(output, "sous_titre_projet"),
                 "Outil de suivi budgétaire", fixed = TRUE)
    expect_match(out_html(output, "marque_nom"),
                 "Tableau de Bord Budgétaire", fixed = TRUE)
  })
})

test_that("v2 serveur : métadonnées dotation_ceped — totaux, statut, identité projet", {
  env <- tbb_v2_charger()
  f <- file.path(d_exemples(),
                 "dotation_ceped/metadonnees_dotations_IRD-INSERM-UPC_2026.xlsx")
  skip_if_not(file.exists(f), "jeu d'exemple dotation_ceped absent")

  # Valeurs attendues recalculées depuis les données (pas de codage en
  # dur — leçon E1.4 : l'affichage R arrondit à 7 chiffres significatifs,
  # 284814.36 s'affiche « 284814.4 »).
  fil <- list(name = basename(f), datapath = f)
  # input des chips : structure fileInput (data.frame name/size/type/datapath)
  fil_df <- data.frame(
    name = basename(f),
    size = file.info(f)$size,
    type = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
    datapath = f,
    stringsAsFactors = FALSE
  )
  rep <- env$lecture_repartition(fil)
  budget <- env$budget_total_hors_fg(rep)
  dep <- env$assembler_depenses(
    env$lecture_personnel(fil), env$lecture_autres_depenses(fil),
    NULL, NULL, FALSE, TRUE
  )
  cons <- env$total_consomme(dep)
  prop <- env$proportion_consomme(dep, rep)

  shiny::testServer(env$server, {
    session$flushReact()   # échauffement : course « init » des observeEvent
    session$setInputs(
      metas_ajouter = fil_df,
      simplification_ae = TRUE,     # défaut de l'UI v2
      exclure_dep_nulles = FALSE
    )

    # Budget total + consommation (montant et proportion)
    vb <- out_html(output, "vb_budget")
    expect_match(vb, env$label_euro(budget), fixed = TRUE)
    expect_match(vb, env$valeur_box_conso(cons, prop), fixed = TRUE)
    # Proportion < 50 % -> tuile « Consommation » en TEINTE CLAIRE du feu
    # vert (décision utilisateur du 26/12/2026 : les couleurs PLEINES du
    # feu tricolore restent réservées aux composantes — la tuile se
    # distingue visuellement des composantes de la dépense)
    expect_match(vb,
                 paste0("background-color:",
                        env$teinte_cellule(env$couleur_conso(prop))),
                 fixed = TRUE)

    # Composantes : la tuile « Payé » porte la totalité (autres dépenses)
    comp <- out_html(output, "vb_composantes")
    expect_match(comp, env$label_euro(sum(dep$paye, na.rm = TRUE)),
                 fixed = TRUE)

    # Statut : succès + nombre de dépenses fusionnées
    statut <- out_html(output, "statut_metas")
    expect_match(statut, "✔")
    expect_match(statut, paste0(nrow(dep), " dépense"), fixed = TRUE)

    # Identité du projet : le nom (champ « nom ») tient le titre (h1) et
    # la marque de la navbar — « & » échappé ; le porteur (champ
    # « porteur ») tient le sous-titre ; la note « mode partiel »
    # disparaît (métadonnées chargées).
    titre <- out_html(output, "titre_projet")
    expect_match(titre, "Dotations UPC", fixed = TRUE)
    expect_match(titre, "&amp;", fixed = TRUE)
    expect_match(out_html(output, "marque_nom"), "Dotations UPC",
                 fixed = TRUE)
    m <- env$transformer_metas(env$lecture_metadonnees(fil))
    expect_match(out_html(output, "sous_titre_projet"),
                 env$champ_meta(m, "porteur"), fixed = TRUE)
    expect_null(out_html(output, "accueil_note"))
  })
})

# --- E1.6b : panneau métadonnées (lister_metas, tableau_repartition) ------

test_that("v2 tableau_repartition : une colonne par année, Total (non transposé)", {
  env <- tbb_v2_charger()
  rep <- tibble::tibble(
    annee = c(2025, 2025, 2026),
    type = c("Fonctionnement", "Fonctionnement", "Personnel"),
    montant = c(100, 200, 300)
  )
  tbl <- env$tableau_repartition(rep)
  # Orientation NON transposée (décision utilisateur du 26/12/2026) :
  # une ligne par nature, UNE colonne par année + « Total » ; montants
  # NUMÉRIQUES (décision du 26/12/2026 — tri numérique ; formatage
  # colFormat côté rendu, colonne « Total » en gras).
  expect_equal(names(tbl),
               c("Nature des dépenses", "2025", "2026", "Total"))
  expect_equal(tbl$`Nature des dépenses`, c("Fonctionnement", "Personnel"))
  expect_type(tbl$`2025`, "double")
  # Fonctionnement : 2025 = 300 (100 + 200), 2026 = 0, Total = 300
  expect_equal(tbl$`2025`[1], 300)
  expect_equal(tbl$`2026`[1], 0)
  expect_equal(tbl$Total[1], 300)
  # Personnel : 2025 = 0, 2026 = 300, Total = 300
  expect_equal(tbl$`2025`[2], 0)
  expect_equal(tbl$`2026`[2], 300)
  expect_equal(tbl$Total[2], 300)

  expect_null(env$tableau_repartition(NULL))
})

test_that("v2 lister_metas : lignes label/valeur formatées, NA/absents ignorés", {
  env <- tbb_v2_charger()
  metas <- tibble::tibble(
    nom = "Projet X",
    porteur = "IRD",
    charge_projet = "M. Dupont",
    debut = as.Date("2025-01-15"),
    fin = as.Date("2026-12-31"),
    frais_gestion = 5000
  )
  lignes <- env$lister_metas(metas, 100000)
  labels <- vapply(lignes, function(l) l$label, character(1))
  expect_true(all(c("Porteur", "Chargé·e de projet", "Début", "Fin",
                    "Budget total", "Frais de gestion") %in% labels))
  # « nom » n'est pas une ligne d'infos (utilisé comme sous-titre)
  expect_false("nom" %in% labels)

  porteur <- lignes[[which(labels == "Porteur")]]
  expect_equal(porteur$valeur, "IRD")
  debut <- lignes[[which(labels == "Début")]]
  expect_match(debut$valeur, "15 janvier 2025")             # date en français
  budget <- lignes[[which(labels == "Budget total")]]
  expect_equal(budget$valeur, env$label_euro(105000))       # 100000 + 5000

  # Pas de budget hors FG → ni « Budget total » ni « Frais de gestion »
  lignes2 <- env$lister_metas(metas, NULL)
  labels2 <- vapply(lignes2, function(l) l$label, character(1))
  expect_false("Budget total" %in% labels2)
  expect_false("Frais de gestion" %in% labels2)

  # Colonnes NA ou absentes ignorées (plus robuste que la v1)
  metas2 <- tibble::tibble(porteur = "IRD", charge_projet = NA_character_)
  lignes3 <- env$lister_metas(metas2, NULL)
  labels3 <- vapply(lignes3, function(l) l$label, character(1))
  expect_true("Porteur" %in% labels3)
  expect_false("Chargé·e de projet" %in% labels3)           # NA ignoré
  expect_false("Bailleur / Financeur" %in% labels3)         # absente ignorée

  expect_null(env$lister_metas(NULL, 100))
})

test_that("v2 champ_meta : valeur trimée si non vide, NULL sinon", {
  env <- tbb_v2_charger()
  metas <- tibble::tibble(
    nom = "Projet X",
    porteur = " IRD ",            # espaces à trimer
    vide = "",
    blANC = "   ",                # que des espaces
    NA_ = NA_character_
  )
  expect_equal(env$champ_meta(metas, "nom"), "Projet X")
  expect_equal(env$champ_meta(metas, "porteur"), "IRD")   # trimé
  expect_null(env$champ_meta(metas, "vide"))              # vide
  expect_null(env$champ_meta(metas, "blANC"))             # espaces seuls
  expect_null(env$champ_meta(metas, "NA_"))               # NA
  expect_null(env$champ_meta(metas, "absent"))            # colonne absente
  expect_null(env$champ_meta(NULL, "nom"))                # pas de métadonnées
})

# --- E2 : dépenses MAP (nettoyage, calcul, descriptions) ------------------

# Jeu MAP synthétique minimal (une ligne de totaux A8 + un déplacement, une
# commande, une facture, une dépense non identifiée) — colonnes requises
# seules ; les optionnelles sont peuplées par nettoyer_map.
map_synthese <- function() {
  tibble::tibble(
    Exercice = c(NA, 2025L, 2025L, 2025L, 2025L),
    `Nature de dépenses` = c(NA, "Frais de mission", "Achat", "Facture", "Divers"),
    `AE consommés` = c(0, 100, 200, 300, 50),
    `CP consommés` = c(0, 80, 150, 250, 50),
    `Solde réservations` = c(0, 10, 20, 30, 5),
    # la facture porte un blocage non nul — teste la colonne auxiliaire bf
    `Blocage de fond` = c(0, 0, 0, 10, 0),
    `Dépl. : N° déplacement` = c("-", "D1", "-", "-", "-"),
    `Cde achat : Num pièce` = c("-", "-", "C1", "-", "-"),
    `Fact : Num pièce FI` = c("-", "-", "-", "F1", "-"),
    `Résa : Texte` = rep("-", 5)
  )
}

test_that("v2 nettoyer_map : ligne de totaux retirée, optionnelles peuplées, type/id", {
  env <- tbb_v2_charger()
  m <- env$nettoyer_map(map_synthese())

  # A8 : la ligne de totaux (Exercice vide) est retirée -> 4 lignes
  expect_equal(nrow(m), 4L)
  expect_false(any(is.na(m$Exercice)))

  # colonnes optionnelles absentes peuplées par « - »
  expect_true(all(c("Dépl :  Nom", "Fournisseur : Nom 1") %in% names(m)))
  expect_true(all(m$`Dépl :  Nom` == "-"))

  # type_depense + id (préfixes dplt_/cmde_/fact_/autr_)
  expect_equal(m$type_depense, c("deplacement", "commande", "facture", "autre"))
  expect_equal(m$id, c("dplt_D1", "cmde_C1", "fact_F1", "autr_Divers_2025"))

  # cas limites
  expect_null(env$nettoyer_map(NULL))
  expect_null(env$nettoyer_map(tibble::tibble(a = 1)))   # requises manquantes
})

test_that("v2 calcul_depenses_map : regroupement, engage, colonnes du contrat", {
  env <- tbb_v2_charger()
  d <- env$calcul_depenses_map(env$nettoyer_map(map_synthese()))

  # contrat de colonnes (identique aux 4 sources de dépenses) + QUATRE
  # colonnes auxiliaires ae/cp/bf/sr (sommes brutes des AE/CP/blocages/
  # réservations des MAP — conservées en mémoire, jamais affichées ;
  # décision du 26/12/2026)
  expect_equal(
    names(d),
    c("nature", "annee", "id", "description", "reserve", "engage",
      "paye", "bloque", "ae", "cp", "bf", "sr", "notes")
  )
  expect_equal(nrow(d), 4L)                       # une ligne par n° identifié
  expect_true(all(d$annee == 2025L))              # annee en entier

  # engage = round(ae - paye - bloque, 2)
  dplt <- d |> dplyr::filter(id == "dplt_D1")
  expect_equal(dplt$reserve, 10)
  expect_equal(dplt$engage, round(100 - 80 - 0, 2))   # 20
  cmde <- d |> dplyr::filter(id == "cmde_C1")
  expect_equal(cmde$engage, round(200 - 150 - 0, 2))  # 50
  autr <- d |> dplyr::filter(id == "autr_Divers_2025")
  expect_equal(autr$engage, round(50 - 50 - 0, 2))    # 0

  # colonnes auxiliaires : ae/cp/bf/sr = sommes BRUTES des AE/CP/
  # blocages/réservations (à ce stade, avant simplification,
  # cp == paye, bf == bloque et sr == reserve)
  expect_equal(d$cp, d$paye)
  expect_equal(d$bf, d$bloque)
  expect_equal(d$sr, d$reserve)
  expect_equal(dplt$ae, 100)
  expect_equal(dplt$cp, 80)
  expect_equal(dplt$bf, 0)
  expect_equal(dplt$sr, 10)
  expect_equal(cmde$ae, 200)
  expect_equal(cmde$cp, 150)
  expect_equal(cmde$bf, 0)
  expect_equal(cmde$sr, 20)
  fact <- d |> dplyr::filter(id == "fact_F1")
  expect_equal(fact$ae, 300)
  expect_equal(fact$cp, 250)
  expect_equal(fact$bf, 10)                        # blocage non nul (fixture)
  expect_equal(fact$engage, round(300 - 250 - 10, 2))   # 40
  expect_equal(fact$sr, 30)
  expect_equal(autr$ae, 50)
  expect_equal(autr$cp, 50)
  expect_equal(autr$bf, 0)
  expect_equal(autr$sr, 5)

  expect_null(env$calcul_depenses_map(NULL))
})

test_that("v2 descriptions MAP : mission, commande, notes", {
  env <- tbb_v2_charger()
  # mission : nom + prénom + date abrégée + pays + motif
  desc <- env$description_dplt("DAGENAIS", "CHRISTIAN", "Formation", "France",
                               as.Date("2019-04-09"), as.Date("2019-04-09"))
  expect_match(desc, "^Mission DAGENAIS CHRISTIAN")
  expect_match(desc, "9 avr. 2019 à 9 avr. 2019")
  expect_match(desc, "@ France")
  expect_match(desc, "Formation")

  # commande : date / fournisseur / en-tête (les « - » sont ignorés)
  desc2 <- env$description_cmde(as.Date("2020-01-15"), "Fournisseur X", "-",
                                "-", "Entête", "-")
  expect_equal(desc2, "15 janv. 2020 / Fournisseur X / Entête")

  # notes : CFI + eOTP (uniques, séparés par des virgules)
  expect_equal(env$notes_map(c("CFI1", "CFI2"), c("E1")),
               "CFI : CFI1,CFI2, eOTP : E1")
})

test_that("v2 MAP : équivalence avec la v1 sur données réelles (196R02)", {
  env <- tbb_v2_charger()
  f <- file.path(d_exemples(),
                 "dotation_ceped/depenses_MAP_196R02_v2026-12-11.xlsx")
  skip_if_not(file.exists(f), "jeu d'exemple dotation_ceped absent")

  # v1 = environnement attaché « tbb_app » par le harnais ; v2 = env.
  v1 <- as.environment("tbb_app")
  m1 <- suppressWarnings(v1$lecture_map(f))
  m2 <- suppressWarnings(env$lecture_map(f))
  expect_true(isTRUE(all.equal(m1, m2)))          # nettoyage brut identique

  d1 <- suppressWarnings(v1$calcul_depenses_map(m1))
  d2 <- suppressWarnings(env$calcul_depenses_map(m2))
  # Divergence VOLONTAIRE (décision du 26/12/2026) : la v2 conserve quatre
  # colonnes auxiliaires en plus du contrat commun — ae (somme des AE
  # consommés), cp (somme des CP consommés, brute), bf (somme des
  # blocages de fond, brute) et sr (solde réservations, brute) —
  # conservées en mémoire mais jamais affichées. L'équivalence est
  # vérifiée sur les colonnes du contrat commun.
  # NB typographie : la v2 applique la typographie française (espaces
  # insécables avant : ; ! ? — conversion du 26/12/2026) tandis que la v1
  # est GELÉE avec des espaces ordinaires ; on normalise les U+00A0 en
  # espaces ordinaires avant comparaison — le test vérifie la LOGIQUE,
  # pas la typographie (cf. « notes » : « CFI : … » vs « CFI\u00A0: … »).
  normaliser_typo <- function(x)
    if (is.character(x)) gsub("\u00A0", " ", x) else x
  d1n <- as.data.frame(lapply(d1, normaliser_typo))
  d2n <- as.data.frame(lapply(d2[, names(d1)], normaliser_typo))
  expect_true(isTRUE(all.equal(d1n, d2n)))
  expect_setequal(setdiff(names(d2), names(d1)), c("ae", "cp", "bf", "sr"))
})

# --- Chips d'import (E2) : fonctions pures --------------------------
# La logique d'état des puces (ajout/retrait/dédoublonnage, fusion en
# excluant seulement les fichiers invalides) est testable HORS session
# (stratégie E1 : fonctions pures + observateurs Shiny minces).

test_that("v2 chips : chip_ajouter — ids stables f1/f2/…, dédoublonnage nom+size", {
  env <- tbb_v2_charger()
  type_x <- "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
  fil <- data.frame(
    name = c("a.xlsx", "b.xlsx"),
    size = c(100, 200),
    type = rep(type_x, 2),
    datapath = c("/tmp/a.xlsx", "/tmp/b.xlsx"),
    stringsAsFactors = FALSE
  )

  # état vide : deux puces créées (f1, f2), compteur incrémenté
  r <- env$chip_ajouter(list(), 0L, fil)
  expect_equal(r$compteur, 2L)
  expect_named(r$fichiers, c("f1", "f2"))
  expect_equal(r$fichiers$f1$name, "a.xlsx")
  expect_equal(r$fichiers$f2$datapath, "/tmp/b.xlsx")

  # même fichier via un SECOND chemin (nom+size identiques) → doublon ignoré
  fil2 <- fil[1, , drop = FALSE]
  fil2$datapath <- "/tmp/copie_a.xlsx"
  r2 <- env$chip_ajouter(r$fichiers, r$compteur, fil2)
  expect_equal(r2$compteur, 2L)
  expect_length(r2$fichiers, 2)

  # fichier différent → ajoutée normalement (f3)
  fil3 <- data.frame(name = "c.xlsx", size = 300, type = type_x,
                     datapath = "/tmp/c.xlsx", stringsAsFactors = FALSE)
  r3 <- env$chip_ajouter(r2$fichiers, r2$compteur, fil3)
  expect_equal(r3$compteur, 3L)
  expect_named(r3$fichiers, c("f1", "f2", "f3"))

  # même nom mais taille différente → PAS un doublon (fichier distinct, f4)
  fil4 <- data.frame(name = "a.xlsx", size = 999, type = type_x,
                     datapath = "/tmp/a2.xlsx", stringsAsFactors = FALSE)
  r4 <- env$chip_ajouter(r3$fichiers, r3$compteur, fil4)
  expect_equal(r4$compteur, 4L)

  # taille entier vs double (100L vs 100) → all.equal tolère → doublon ignoré
  fil5 <- data.frame(name = "a.xlsx", size = 100L, type = type_x,
                     datapath = "/tmp/a3.xlsx", stringsAsFactors = FALSE)
  r5 <- env$chip_ajouter(r4$fichiers, r4$compteur, fil5)
  expect_equal(r5$compteur, 4L)
})

test_that("v2 chips : chip_retirer — suppression par id (no-op si id inconnu)", {
  env <- tbb_v2_charger()
  fich <- list(
    f1 = list(id = "f1", name = "a.xlsx"),
    f2 = list(id = "f2", name = "b.xlsx")
  )
  r <- env$chip_retirer(fich, "f1")
  expect_named(r, "f2")
  # id inconnu : no-op (la puce existante est conservée)
  expect_named(env$chip_retirer(r, "f9"), "f2")
  # liste vide : no-op sans erreur (état normalisé en liste vide —
  # names(list()) vaut NULL, d'où expect_length plutôt que expect_named)
  r_empty <- env$chip_retirer(list(), "f1")
  expect_type(r_empty, "list")
  expect_length(r_empty, 0)
})

test_that("v2 chips : fusionner_map — un fichier invalide ne s'exclut que lui-même", {
  env <- tbb_v2_charger()
  t1 <- tibble::tibble(x = 1, y = "a")
  t2 <- tibble::tibble(x = 2, y = "b")

  # NULL (illisible) et tibble vide sont écartés ; les valides sont fusionnés
  # (assouplit C4 : la v1 invalidait TOUT l'import si un fichier échouait)
  r <- env$fusionner_map(list(a = t1, b = NULL,
                              c = tibble::tibble(), d = t2))
  expect_equal(nrow(r), 2)
  expect_equal(r$x, c(1, 2))

  # tous invalides (ou liste vide) → NULL (aucune dépense MAP)
  expect_null(env$fusionner_map(list(a = NULL, b = tibble::tibble())))
  expect_null(env$fusionner_map(list()))
})

test_that("v2 chips : fusionner_map — types d'Exercice mixtes (character + numeric)", {
  env <- tbb_v2_charger()
  # Régression : bind_rows() échoue sur character + double (« Can't combine »
  # — bug constaté en fusion PRINCESSE [Exercice character] + dotations
  # [Exercice numeric]). Harmonisation en character dans fusionner_map.
  t_char <- tibble::tibble(Exercice = c("2025", "2025"), x = 1:2)
  t_num <- tibble::tibble(Exercice = c(2026, 2026), x = 3:4)
  r <- env$fusionner_map(list(a = t_char, b = t_num))
  expect_equal(nrow(r), 4)
  expect_type(r$Exercice, "character")
  expect_equal(r$Exercice, c("2025", "2025", "2026", "2026"))

  # seuls des numeric : harmonisés aussi en character (as.integer aval)
  r2 <- env$fusionner_map(list(a = t_num, b = t_num))
  expect_type(r2$Exercice, "character")

  # tibble SANS colonne Exercice : laissé tel quel (pas d'erreur)
  r3 <- env$fusionner_map(list(a = tibble::tibble(x = 1),
                               b = tibble::tibble(x = 2)))
  expect_equal(r3$x, c(1, 2))
})

test_that("v2 MAP : fusion multi-fichiers RÉELS — PRINCESSE (character) + dotations (numeric)", {
  env <- tbb_v2_charger()
  f_p <- file.path(d_exemples(),
                   "depenses_MAP_PRINCESSE_septembre_2025.xlsx")
  f_d <- file.path(d_exemples(),
                   "dotation_ceped/depenses_MAP_196R02_v2026-12-11.xlsx")
  skip_if_not(file.exists(f_p) && file.exists(f_d),
              "jeux d'exemple MAP absents")

  v_p <- suppressWarnings(
    env$valider_map(list(name = basename(f_p), datapath = f_p)))
  v_d <- suppressWarnings(
    env$valider_map(list(name = basename(f_d), datapath = f_d)))
  skip_if(!v_p$ok || !v_d$ok, "validation des jeux d'exemple échouée")

  r <- tryCatch(env$fusionner_map(list(a = v_p$donnees, b = v_d$donnees)),
                error = function(e) NULL)
  expect_false(is.null(r))                    # la fusion ne lève plus d'erreur
  expect_type(r$Exercice, "character")        # harmonisé
  d <- env$calcul_depenses_map(r)             # pipeline aval intact
  expect_type(d$annee, "integer")
})

# --- Validation par fichier (valider_*, onboarding) --------------------
# Chaque source expose valider(fichier) → list(ok, raison, donnees) :
# les puces affichent le statut + la raison ; les pipelines consomment
# `donnees`. Tests sur jeux locaux + fixtures temporaires.

test_that("v2 valider_map : valide / colonnes manquantes / illisible", {
  env <- tbb_v2_charger()
  f <- file.path(d_exemples(), "depenses_MAP_PRINCESSE_septembre_2025.xlsx")
  skip_if_not(file.exists(f), "jeu d'exemple PRINCESSE absent")

  # valide : ok + données nettoyées non vides
  v <- env$valider_map(list(name = basename(f), datapath = f))
  expect_true(v$ok)
  expect_null(v$raison)
  expect_false(is.null(v$donnees))
  expect_gt(nrow(v$donnees), 0)

  # lisible mais colonnes requises absentes → raison détaillée
  f_inval <- file.path(tempdir(), "map_colonnes_invalides.xlsx")
  writexl::write_xlsx(data.frame(a = 1, b = 2), f_inval)
  v2 <- env$valider_map(list(name = basename(f_inval), datapath = f_inval))
  expect_false(v2$ok)
  expect_match(v2$raison, "colonnes requises manquantes")
  expect_null(v2$donnees)

  # illisible (texte brut renommé .xlsx) → « illisible »
  f_txt <- file.path(tempdir(), "map_texte.xlsx")
  writeLines("ceci n'est pas un fichier Excel", f_txt)
  v3 <- env$valider_map(list(name = basename(f_txt), datapath = f_txt))
  expect_false(v3$ok)
  expect_match(v3$raison, "illisible")
  expect_null(v3$donnees)
})

test_that("v2 valider_sifac : valide / colonnes manquantes", {
  env <- tbb_v2_charger()
  f <- file.path(d_exemples(), "dotation_ceped",
                 "depenses_sifac_H02R196_v2026-12-07.xlsx")
  skip_if_not(file.exists(f), "jeu d'exemple dotation_ceped absent")

  v <- env$valider_sifac(list(name = basename(f), datapath = f))
  expect_true(v$ok)
  expect_null(v$raison)
  expect_false(is.null(v$donnees))

  f_inval <- file.path(tempdir(), "sifac_colonnes_invalides.xlsx")
  writexl::write_xlsx(data.frame(a = 1, b = 2), f_inval)
  v2 <- env$valider_sifac(list(name = basename(f_inval),
                               datapath = f_inval))
  expect_false(v2$ok)
  expect_match(v2$raison, "colonnes requises manquantes")
  expect_null(v2$donnees)
})

test_that("v2 valider_metas : valide / feuilles invalides", {
  env <- tbb_v2_charger()
  f <- file.path(d_exemples(), "metadonnees_PRINCESSE.xlsx")
  skip_if_not(file.exists(f), "jeu d'exemple PRINCESSE absent")

  v <- env$valider_metas(list(name = basename(f), datapath = f))
  expect_true(v$ok)
  expect_null(v$raison)
  expect_false(is.null(v$donnees))   # métadonnées pivotées (liste)

  # fichier Excel sans les feuilles attendues → KO + raison
  f_inval <- file.path(tempdir(), "metas_invalides.xlsx")
  writexl::write_xlsx(list(autre = data.frame(a = 1)), f_inval)
  v2 <- env$valider_metas(list(name = basename(f_inval),
                               datapath = f_inval))
  expect_false(v2$ok)
  expect_match(v2$raison, "feuilles manquantes ou illisibles")
  expect_null(v2$donnees)
})

test_that("v2 valider_ventilation : structure des feuilles (contrat AGENTS.md)", {
  env <- tbb_v2_charger()
  f <- file.path(d_exemples(), "ventilation_budgetaire_PRINCESSE.xlsx")
  skip_if_not(file.exists(f), "jeu d'exemple PRINCESSE absent")

  # Fichier valide : les DEUX feuilles + colonnes requises → donnees
  # versées au pipeline (E4).
  v <- env$valider_ventilation(list(name = basename(f), datapath = f))
  expect_true(v$ok)
  expect_true(all(c("configuration", "ventilation") %in% names(v$donnees)))
  expect_true(all(env$cols_feuille_configuration %in%
                    names(v$donnees$configuration)))
  expect_true(all(env$cols_feuille_ventilation %in%
                    names(v$donnees$ventilation)))

  # Fichier non-Excel (texte renommé .xlsx) → invalide
  f_txt <- file.path(tempdir(), "ventilation_texte.xlsx")
  writeLines("pas un Excel", f_txt)
  v_txt <- env$valider_ventilation(list(name = basename(f_txt),
                                        datapath = f_txt))
  expect_false(v_txt$ok)
  expect_match(v_txt$raison, "illisible")

  # Feuille « configuration » manquante (seule la ventilation existe)
  f_sans_cfg <- file.path(tempdir(), "vent_sans_configuration.xlsx")
  writexl::write_xlsx(list(ventilation = data.frame(id_depense = "d1")),
                      f_sans_cfg)
  v_sans_cfg <- env$valider_ventilation(list(name = basename(f_sans_cfg),
                                             datapath = f_sans_cfg))
  expect_false(v_sans_cfg$ok)
  expect_match(v_sans_cfg$raison, "configuration", fixed = TRUE)

  # Feuille « configuration » avec colonne manquante
  f_cfg_incomplete <- file.path(tempdir(), "vent_cfg_incomplete.xlsx")
  writexl::write_xlsx(list(
    configuration = data.frame(id_ventilation = "r1", rubrique = "Rub",
                               previsionnel = 1, notes = ""),
    ventilation = data.frame(id_ventilation = "r1", id_depense = "d1",
                             notes = "")
  ), f_cfg_incomplete)
  v_cfg_inc <- env$valider_ventilation(list(name = basename(f_cfg_incomplete),
                                            datapath = f_cfg_incomplete))
  expect_false(v_cfg_inc$ok)
  expect_match(v_cfg_inc$raison, "groupe", fixed = TRUE)

  # Feuille « ventilation » manquante
  f_sans_vent <- file.path(tempdir(), "vent_sans_ventilation.xlsx")
  writexl::write_xlsx(list(
    configuration = data.frame(id_ventilation = "r1", rubrique = "Rub",
                               groupe = "G", previsionnel = 1, notes = "")
  ), f_sans_vent)
  v_sans_vent <- env$valider_ventilation(list(name = basename(f_sans_vent),
                                              datapath = f_sans_vent))
  expect_false(v_sans_vent$ok)
  expect_match(v_sans_vent$raison, "ventilation", fixed = TRUE)

  # Feuille « ventilation » avec colonne manquante (id_depense)
  f_vent_incomplete <- file.path(tempdir(), "vent_vent_incomplete.xlsx")
  writexl::write_xlsx(list(
    configuration = data.frame(id_ventilation = "r1", rubrique = "Rub",
                               groupe = "G", previsionnel = 1, notes = ""),
    ventilation = data.frame(id_ventilation = "r1", notes = "")
  ), f_vent_incomplete)
  v_vent_inc <- env$valider_ventilation(list(name = basename(f_vent_incomplete),
                                             datapath = f_vent_incomplete))
  expect_false(v_vent_inc$ok)
  expect_match(v_vent_inc$raison, "id_depense", fixed = TRUE)
})

test_that("v2 serveur : chip ventilation — statut ✔ avec comptages / ✖ si invalide", {
  env <- tbb_v2_charger()
  f <- file.path(d_exemples(), "ventilation_budgetaire_PRINCESSE.xlsx")
  skip_if_not(file.exists(f), "jeu d'exemple PRINCESSE absent")
  fil <- data.frame(
    name = basename(f),
    size = file.info(f)$size,
    type = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
    datapath = f,
    stringsAsFactors = FALSE
  )

  shiny::testServer(env$server, {
    session$flushReact()   # échauffement : consume la course « init »
    session$setInputs(ventilation_ajouter = fil)

    # Fichier valide → statut ✔ avec comptages (recalculés depuis les
    # données — pas de codage en dur).
    cfg <- readxl::read_excel(f, sheet = "configuration")
    vent <- readxl::read_excel(f, sheet = "ventilation")
    attendu <- paste0(
      "Fichier de ventilation chargé — ",
      sum(!is.na(cfg$id_ventilation)), " rubrique(s), ",
      sum(!is.na(vent$id_depense)), " affectation(s)."
    )
    statut <- out_html(output, "statut_ventilation")
    expect_match(statut, "✔")
    expect_match(statut, attendu, fixed = TRUE)

    # Fichier invalide (texte renommé .xlsx) → REMPLACEMENT (source
    # mono-fichier) : puce ✖ + raison lisible + statut ko.
    f_txt <- file.path(tempdir(), "vent_texte.xlsx")
    writeLines("pas un Excel", f_txt)
    session$setInputs(ventilation_ajouter = data.frame(
      name = basename(f_txt),
      size = file.info(f_txt)$size,
      type = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
      datapath = f_txt,
      stringsAsFactors = FALSE
    ))
    chips <- out_html(output, "ventilation_zone_chips")
    expect_match(chips, "chip-ko")
    expect_match(chips, "configuration", fixed = TRUE)
    expect_match(out_html(output, "statut_ventilation"), "✖")
  })
})

# --- Onboarding (O2) : carte « Premiers pas » + modale ---------------

test_that("v2 onboarding : premiers_pas_carte — statuts vivants ✔/numéros", {
  env <- tbb_v2_charger()
  to_html <- function(statuts)
    paste(as.character(env$premiers_pas_carte(statuts)), collapse = " ")

  # aucune étape faite : les 4 titres, classes « en attente », aucun ✔
  h0 <- to_html(c(metas = FALSE, map = FALSE, sifac = FALSE,
                  ventilation = FALSE))
  expect_match(h0, "Premiers pas", fixed = TRUE)
  expect_match(h0, "Métadonnées", fixed = TRUE)
  expect_match(h0, "Dépenses MAP IRD", fixed = TRUE)
  expect_match(h0, "Dépenses SIFAC", fixed = TRUE)
  expect_match(h0, "Ventilation budgétaire", fixed = TRUE)
  expect_match(h0, "etape-attente", fixed = TRUE)
  expect_false(grepl("✔", h0, fixed = TRUE))
  # bouton de fermeture manuelle présent dans l'en-tête (onboarding)
  expect_match(h0, "premiers_pas_fermer", fixed = TRUE)
  expect_match(h0, "Fermer", fixed = TRUE)
  # encart confidentialité INTEGRÉ à la tuile (D.5 — ex-bannière Synthèse)
  expect_match(h0, "confid-app", fixed = TRUE)
  expect_match(h0, "Aucune donnée n'est conservée sur le serveur",
               fixed = TRUE)
  # référence à l'onglet « Aide » : lien cliquable (navigation par clic sur
  # l'onglet role="tab" — les ids bslib étant aléatoires, la clé est le titre)
  expect_match(h0, "Consulter l'onglet « Aide »", fixed = TRUE)
  expect_match(h0, "lien-onglet-aide", fixed = TRUE)
  # le lien porte un gestionnaire JS de navigation (preventDefault). La
  # chaîne JS elle-même n'est pas testée littéralement : htmltools échappe
  # les apostrophes des attributs (' → &#39;), et la navigation par clic sur
  # l'onglet « Aide » est vérifiée au navigateur.
  expect_match(h0, "preventDefault", fixed = TRUE)
  # l'ancienne mention du bouton « ? » (aide contextuelle) a été retirée
  expect_false(grepl("Le bouton « ? »", h0, fixed = TRUE))
  # item Métadonnées : la mention « mode partiel » a été retirée de la
  # tuile (le mode partiel est expliqué par l'encadré dédié de la
  # Synthèse, quand des dépenses MAP/SIFAC sont chargées sans métadonnées).
  expect_false(grepl("Sans ce fichier", h0, fixed = TRUE))

  # métadonnées + MAP faites : deux ✔ (une par étape faite), deux en attente
  h1 <- to_html(c(metas = TRUE, map = TRUE, sifac = FALSE,
                  ventilation = FALSE))
  expect_equal(lengths(regmatches(h1, gregexpr("✔", h1, fixed = TRUE))), 2)
  expect_match(h1, "etape-faite")
  expect_match(h1, "etape-attente")
})

test_that("v2 sidebar : chip-texte — mono/multi-fichiers uniquement", {
  env <- tbb_v2_charger()
  h <- paste(as.character(env$sidebar_tbb), collapse = " ")
  # Micro-texte de chaque puce d'import : uniquement le nombre de fichiers
  # attendus — métadonnées et ventilation = fichier unique ; MAP et SIFAC
  # = un ou plusieurs fichiers (le détail des formats vit dans l'infobulle
  # « ? » et la page Aide).
  expect_equal(lengths(regmatches(h, gregexpr("Un fichier unique.", h,
                                              fixed = TRUE))), 2)
  expect_equal(lengths(regmatches(h, gregexpr("Un ou plusieurs fichiers.", h,
                                              fixed = TRUE))), 2)
  # L'infobulle de la ventilation décrit le cycle de vie du fichier :
  # défini dans l'application (menu « Ventilation » — E4), exporté puis
  # réimporté d'une session à l'autre ; renvoi vers l'onglet Aide
  # (chantier H : infobulles COURTES, le détail des formats vit dans la
  # page Aide).
  expect_match(h, "se définit dans l'application", fixed = TRUE)
  expect_match(h, "réimporte d'une session à l'autre", fixed = TRUE)
  expect_match(h, "Affectation des dépenses", fixed = TRUE)
  expect_match(h, "Détails : onglet Aide", fixed = TRUE)
})

test_that("v2 serveur : « Premiers pas » — masquée si 4 sources, fermable, réouverte si vide", {
  env <- tbb_v2_charger()
  # lecture tolérante : un output rendu NULL (carte masquée) peut ne pas
  # exister comme clé dans le banc de test — on normalise en NULL.
  # `output` est passé en argument (résolution lexicale dans testServer).
  lit_output <- function(output, nom) {
    old <- getOption("shiny.allowoutputreads")
    options(shiny.allowoutputreads = TRUE)
    on.exit(options(shiny.allowoutputreads = old), add = TRUE)
    tryCatch(output[[nom]]$html, error = function(e) NULL)
  }
  # simulation d'un fileInput : data.frame d'une ligne (name, size, type,
  # datapath) — le format attendu par chip_ajouter.
  fil <- function(f) data.frame(
    name = basename(f),
    size = file.info(f)$size,
    type = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
    datapath = f,
    stringsAsFactors = FALSE
  )
  # nombre d'étapes faites (✔ rendu par premiers_pas_carte). gregexpr
  # renvoie -1 (longueur 1) quand aucune correspondance — garde explicite
  # pour ne pas compter 1 à tort.
  nb_ok <- function(html) {
    m <- gregexpr("✔", html, fixed = TRUE)[[1]]
    if (length(m) == 1 && m[1] == -1) 0L else length(m)
  }

  shiny::testServer(env$server, {
    session$flushReact()   # échauffement (course « init » des observeEvent)

    f_meta <- file.path(d_exemples(), "metadonnees_PRINCESSE.xlsx")
    f_map  <- file.path(d_exemples(),
                        "dotation_ceped/depenses_MAP_196R02_v2026-12-11.xlsx")
    skip_if_not(file.exists(f_meta), "jeu d'exemple PRINCESSE absent")
    skip_if_not(file.exists(f_map), "jeu d'exemple dotation_ceped absent")

    # état initial : carte présente, 4 étapes en attente, aucun ✔,
    # bouton « Fermer » présent
    carte <- lit_output(output, "premiers_pas")
    expect_match(carte, "Premiers pas")
    expect_match(carte, "etape-attente")
    expect_equal(nb_ok(carte), 0)
    expect_match(carte, "premiers_pas_fermer")

    # métadonnées chargées : carte TOUJOURS présente (non masquée),
    # 1 étape faite
    session$setInputs(metas_ajouter = fil(f_meta))
    session$flushReact()
    carte <- lit_output(output, "premiers_pas")
    expect_match(carte, "etape-faite")
    expect_equal(nb_ok(carte), 1)

    # MAP chargée : carte TOUJOURS présente (métadonnées + MAP ≠ les
    # 4 sources), 2 étapes faites. (L'ancien comportement masquait la
    # carte dès l'existence de dépenses ; elle ne se masque plus que
    # quand les 4 sources sont chargées.)
    session$setInputs(map_ajouter = fil(f_map))
    session$flushReact()
    carte <- lit_output(output, "premiers_pas")
    expect_match(carte, "etape-faite")
    expect_equal(nb_ok(carte), 2)

    # fermeture manuelle (« Fermer ») : carte masquée
    session$setInputs(premiers_pas_fermer = 0.5)
    session$flushReact()
    expect_null(lit_output(output, "premiers_pas"))

    # réouverture : suppression de TOUS les fichiers (ni dépenses ni
    # métadonnées) → la fermeture manuelle est remise à zéro et la carte
    # réapparaît. Les puces portent l'id « f1 » (1er fichier de chaque
    # groupe — schéma chip_ajouter).
    session$setInputs(metas_retirer = list(id = "f1", nonce = 0.5))
    session$setInputs(map_retirer = list(id = "f1", nonce = 0.5))
    session$flushReact()
    carte <- lit_output(output, "premiers_pas")
    expect_match(carte, "Premiers pas")
  })
})

test_that("v2 serveur : « Fermer » en session neuve reste masqué (non réouvert)", {
  # Régression : dans une session où AUCUN fichier n'a jamais été chargé,
  # un clic sur « Fermer » ne doit PAS être annulé par la logique de
  # réouverture (l'état est déjà « vide »). La réouverture ne se déclenche
  # que sur suppression de fichiers après en avoir chargé.
  env <- tbb_v2_charger()
  lit_output <- function(output, nom) {
    old <- getOption("shiny.allowoutputreads")
    options(shiny.allowoutputreads = TRUE)
    on.exit(options(shiny.allowoutputreads = old), add = TRUE)
    tryCatch(output[[nom]]$html, error = function(e) NULL)
  }

  shiny::testServer(env$server, {
    session$flushReact()   # échauffement

    # session neuve : carte présente (aucun fichier chargé)
    carte <- lit_output(output, "premiers_pas")
    expect_match(carte, "Premiers pas")

    # clic « Fermer » : la carte doit DISPARAÎTRE et RESTER masquée
    # (le bug consistait à la rouvrir immédiatement car l'état était vide).
    session$setInputs(premiers_pas_fermer = 0.5)
    session$flushReact()
    expect_null(lit_output(output, "premiers_pas"))

    # un second flush ne doit rien changer (pas de réouverture fantôme)
    session$flushReact()
    expect_null(lit_output(output, "premiers_pas"))
  })
})

test_that("v2 onboarding : aide_contextuelle_page — aide par onglet (chantier H)", {
  env <- tbb_v2_charger()
  to_html <- function(onglet)
    paste(as.character(env$aide_contextuelle_page(onglet)), collapse = " ")

  pages <- c("Synthèse", "Vue annuelle", "Dépenses",
             "Rubriques (configuration)", "Affectation des dépenses",
             "Consommation par rubrique", "Aide")

  # Chaque page réelle a sa propre aide (titre « Page « X » »)
  for (onglet in pages)
    expect_match(to_html(onglet), paste0("Page « ", onglet, " »"),
                 fixed = TRUE)

  # Gabarit du chantier H : renvois vers les ancres de l'onglet Aide
  # (helper JS tbb_aller_aide) sur toutes les pages SAUF « Aide » (déjà
  # la référence — aucun renvoi utile).
  for (onglet in setdiff(pages, "Aide"))
    expect_match(to_html(onglet), "tbb_aller_aide", fixed = TRUE,
                 label = paste("renvoi vers l'onglet Aide —", onglet))

  # Synthèse : onboarding (Premiers pas, mode partiel, confidentialité)
  h_synthese <- to_html("Synthèse")
  expect_match(h_synthese, "Premiers pas", fixed = TRUE)
  expect_match(h_synthese, "Mode partiel", fixed = TRUE)
  expect_match(h_synthese, "Confidentialité", fixed = TRUE)
  expect_match(h_synthese, "aide-demarrage", fixed = TRUE)
  # L'ancien libellé « Accueil » ne doit plus correspondre à une page réelle
  expect_match(to_html("Accueil"), "L'aide de la page affichée", fixed = TRUE)

  # Onglets « Détails MAP » / « Détails SIFAC » supprimés (absorbés par la
  # modale de détail — décision du 26/12/2026) : repli sur l'aide neutre.
  expect_match(to_html("Détails MAP"), "L'aide de la page affichée",
               fixed = TRUE)
  expect_match(to_html("Détails SIFAC"), "L'aide de la page affichée",
               fixed = TRUE)

  # Onglet « Aide » : référence complète (chantier H)
  h_aide <- to_html("Aide")
  expect_match(h_aide, "référence complète", fixed = TRUE)

  # « Dépenses » : aide CONCISE — la sémantique des composantes (définitions
  # AE/CP) vit dans le glossaire de l'onglet Aide, plus dans le tiroir
  # (chantier H — décision utilisateur du 26/12/2026).
  h_dep <- to_html("Dépenses")
  expect_match(h_dep, "Détail par clic", fixed = TRUE)
  expect_match(h_dep, "modale", fixed = TRUE)
  expect_match(h_dep, "Total coloré", fixed = TRUE)
  expect_match(h_dep, "Imprimer", fixed = TRUE)
  expect_match(h_dep, "aide-personnel", fixed = TRUE)
  expect_false(grepl("AE consommés moins", h_dep, fixed = TRUE),
               label = "sémantique AE/CP déplacée dans l'onglet Aide")
  # L'ancien titre d'onglet ne doit plus correspondre à une page réelle
  expect_match(to_html("Détail des dépenses"), "L'aide de la page affichée",
               fixed = TRUE)
  # Note de simplification MAP : absente par défaut, présente si map_charge
  expect_false(grepl("outil MAP de l'IRD", h_dep, fixed = TRUE))
  h_dep_map <- paste(as.character(
    env$aide_contextuelle_page("Dépenses", map_charge = TRUE)
  ), collapse = " ")
  expect_match(h_dep_map, "outil MAP de l'IRD", fixed = TRUE)
  expect_match(h_dep_map, "Simplification MAP", fixed = TRUE)

  # Onglet inconnu / non détecté (NULL) : aide neutre
  h_neutre <- to_html(NULL)
  expect_match(h_neutre, "L'aide de la page affichée", fixed = TRUE)
})

# --- Chantier H : restructuration de l'aide ------------------------------

test_that("v2 chantier H : page Aide — sections ancrées + contenu pédagogique", {
  env <- tbb_v2_charger()
  h <- paste(as.character(env$page_aide()), collapse = " ")

  # 8 sections principales + sous-ancres (cartes fichiers, guide des
  # pages, tuile composantes)
  ancres <- c(
    "aide-demarrage", "aide-exercices", "aide-personnel",
    "aide-composantes", "aide-fichiers", "aide-pages", "aide-glossaire",
    "aide-options",
    "aide-fichier-metadonnees", "aide-fichier-map", "aide-fichier-sifac",
    "aide-fichier-ventilation",
    "aide-page-synthese", "aide-page-vue-annuelle", "aide-page-depenses",
    "aide-page-rubriques", "aide-page-affectation", "aide-page-conso-rubrique"
  )
  for (ancre in ancres)
    expect_match(h, paste0('id="', ancre, '"'), fixed = TRUE,
                 label = paste("ancre", ancre))

  # Sommaire présent
  expect_match(h, "aide-sommaire", fixed = TRUE)
  expect_match(h, "Sommaire", fixed = TRUE)

  # Tuile « Les composantes de la dépense » : concepts sources COMPATIBLES
  # → découpage MUTUELLEMENT EXCLUSIF → consommé → disponible ; sigles
  # AE/CP explicités ; règles de la comptabilité publique ; schéma inline
  expect_match(h, "Les composantes de la dépense", fixed = TRUE)
  expect_match(h, "autorisations d'engagement", fixed = TRUE)
  expect_match(h, "crédits de paiements", fixed = TRUE)
  expect_match(h, "mutuellement exclusives", fixed = TRUE)
  expect_match(h, "Total consommé", fixed = TRUE)
  expect_match(h, "comptabilité publique", fixed = TRUE)
  expect_match(h, "<svg", fixed = TRUE)

  # Limites actuelles de l'import SIFAC (point demandé le 26/12/2026 :
  # réservation et blocage non identifiés, tout assumé « Fonctionnement »)
  expect_match(h, "Limites actuelles de l'import SIFAC", fixed = TRUE)
  expect_match(h, "réservations", fixed = TRUE)
  expect_match(h, "blocages de fonds", fixed = TRUE)
  expect_match(h, "Fonctionnement", fixed = TRUE)

  # Dépenses de personnel (ressources humaines) : recommandation + PPE
  expect_match(h, "Dépenses de personnel (ressources humaines)",
               fixed = TRUE)
  expect_match(h, "PPE", fixed = TRUE)
  expect_match(h, "provision pour pertes d'emploi", fixed = TRUE)
  expect_match(h, "manuellement dans la feuille", fixed = TRUE)

  # Tip autres_depenses : réservation du disponible + pas de réconciliation
  expect_match(h, "Astuce — dépenses prévues non encore engagées",
               fixed = TRUE)
  expect_match(h, "réconcilie pas les lignes", fixed = TRUE)
  expect_match(h, "double", fixed = TRUE)

  # Glossaire complet (déplacé du tiroir) : groupes + sigles
  expect_match(h, "Composantes de la dépense", fixed = TRUE)
  expect_match(h, "Sources et fichiers", fixed = TRUE)
  expect_match(h, "Sigles et colonnes", fixed = TRUE)
})

test_that("v2 chantier H : tiroir — glossaire minimal, pas de glossaire complet", {
  env <- tbb_v2_charger()
  h <- paste(as.character(env$tiroir_aide), collapse = " ")

  # Glossaire minimal (5 entrées — composantes) + renvoi vers le complet
  expect_match(h, "Glossaire (essentiel)", fixed = TRUE)
  expect_match(h, "tbb_aller_aide", fixed = TRUE)
  expect_match(h, "aide-glossaire", fixed = TRUE)
  # Les groupes du glossaire COMPLET ne sont plus dans le tiroir
  expect_false(grepl("Sigles et colonnes", h, fixed = TRUE),
               label = "glossaire complet déplacé dans l'onglet Aide")
  expect_false(grepl("Sources et fichiers", h, fixed = TRUE),
               label = "glossaire complet déplacé dans l'onglet Aide")
})

test_that("v2 chantier H : helper JS tbb_aller_aide + liens sidebar/premiers pas", {
  env <- tbb_v2_charger()

  # Helper JS dans le <head> (bascule d'onglet par TITRE + défilement ancre)
  rt <- htmltools::renderTags(env$ui)
  head <- paste(as.character(rt$head), collapse = " ")
  expect_match(head, "tbb_aller_aide", fixed = TRUE)
  expect_match(head, "shown.bs.tab", fixed = TRUE)

  # Lien « Premiers pas » : désormais via le helper, ciblant #aide-demarrage
  carte <- paste(as.character(env$premiers_pas_carte(
    c(metas = TRUE, map = FALSE, sifac = FALSE, ventilation = FALSE)
  )), collapse = " ")
  expect_match(carte, "Consulter l'onglet « Aide »", fixed = TRUE)
  expect_match(carte, "tbb_aller_aide", fixed = TRUE)
  expect_match(carte, "aide-demarrage", fixed = TRUE)

  # Sidebar : infobulles COURTES renvoyant vers l'onglet Aide (chantier H)
  h_sb <- paste(as.character(env$sidebar_tbb), collapse = " ")
  expect_match(h_sb, "Détails : onglet Aide", fixed = TRUE)
})

# --- Modèle embarqué (onboarding O3) : synchronisation ----------------

test_that("v2 : modèle embarqué (www/modele/) synchrone avec la racine", {
  # La v2 embarque une COPIE du modèle de la racine
  # (v2/www/modele/metadonnees_modele.{xlsx,ods}, décision O3). AGENTS.md
  # impose de la recopier à chaque modification du modèle racine ; ce test
  # échoue si les deux divergent (la v2 servirait alors un modèle périmé).
  racine <- getOption("tbb_racine")
  skip_if(is.null(racine), "racine du dépôt inconnue")
  for (f in c("metadonnees_modele.xlsx", "metadonnees_modele.ods")) {
    src <- file.path(racine, f)
    dst <- file.path(racine, "v2", "www", "modele", f)
    skip_if_not(file.exists(src), paste("modèle racine absent :", f))
    skip_if_not(file.exists(dst), paste("copie v2 absente :", f))
    expect_identical(
      unname(tools::md5sum(dst)),
      unname(tools::md5sum(src)),
      info = paste0(f, " : la copie v2/www/modele/ diverge de la racine — ",
                    "la recopier (cp metadonnees_modele.* v2/www/modele/)")
    )
  }
})

# --- Chips d'import (E2) : intégration serveur -----------------------
# NOTE testServer : le premier flush consomme la course « init » des
# observeEvent (ignoreInit = TRUE) — sans échauffement (`flushReact()`),
# le premier setInputs ne déclenche PAS le handler (artefact du banc de
# test ; dans le navigateur le flush a lieu à chaque événement — chaîne
# validée manuellement). Les observateurs ne font qu'appeler les fonctions
# pures testées ci-dessus.

test_that("v2 serveur : import MAP par chips — fusion (préfixe map_), statut ✔, retrait", {
  env <- tbb_v2_charger()
  f <- file.path(d_exemples(),
                 "dotation_ceped/depenses_MAP_196R02_v2026-12-11.xlsx")
  skip_if_not(file.exists(f), "jeu d'exemple dotation_ceped absent")
  # `map_ajouter` est un fileInput multiple = TRUE (remis à neuf via nonce) :
  # input$map_ajouter est un data.frame (une ligne par fichier choisi).
  fil <- data.frame(
    name = basename(f),
    size = file.info(f)$size,
    type = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
    datapath = f,
    stringsAsFactors = FALSE
  )

  # attendu recalculé depuis les données (pas de codage en dur).
  # suppressWarnings : les exports MAP réels déclenchent des avertissements
  # de coercion de dates dans recoder_dates_excel — comportement IDENTIQUE
  # à la v1 (vérifié), artefact attendu des données, pas un bug de portage.
  n_map <- nrow(suppressWarnings(
    env$calcul_depenses_map(env$nettoyer_map(env$lire_map(f)))
  ))

  suppressWarnings(shiny::testServer(env$server, {
    session$flushReact()   # échauffement : consume la course « init »
    session$setInputs(
      map_ajouter = fil,
      simplification_ae = TRUE,      # défaut de l'UI v2
      exclure_dep_nulles = FALSE
    )

    # statut MAP : succès + nombre de dépenses
    statut <- out_html(output, "statut_map")
    expect_match(statut, "✔")
    expect_match(statut, paste0(n_map, " dépense"), fixed = TRUE)

    # la fusion inclut les dépenses MAP (préfixe map_) ; sans métadonnées,
    # les dépenses = MAP seules
    dep <- depenses()
    expect_false(is.null(dep))
    expect_equal(nrow(dep), n_map)
    expect_true(all(grepl("^map_", dep$id)))

    # statut métadonnées toujours en attente (mode partiel : MAP seules)
    expect_match(out_html(output, "statut_metas"), "En attente")

    # la puce affiche le fichier avec le statut ✔
    chips <- out_html(output, "map_zone_chips")
    expect_match(chips, basename(f), fixed = TRUE)
    expect_match(chips, "chip-ok")

    # RETRAIT de la puce (id stable f1) → plus aucune dépense MAP
    session$setInputs(map_retirer = list(id = "f1", nonce = 0.5))
    expect_null(depenses())
    expect_match(out_html(output, "statut_map"), "En attente")
  }))
})

test_that("v2 serveur : MAP sans métadonnées — note « mode partiel » + sections visibles", {
  env <- tbb_v2_charger()
  f <- file.path(d_exemples(),
                 "dotation_ceped/depenses_MAP_196R02_v2026-12-11.xlsx")
  skip_if_not(file.exists(f), "jeu d'exemple dotation_ceped absent")
  fil <- data.frame(
    name = basename(f),
    size = file.info(f)$size,
    type = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
    datapath = f,
    stringsAsFactors = FALSE
  )

  suppressWarnings(shiny::testServer(env$server, {
    session$flushReact()   # échauffement : consume la course « init »
    session$setInputs(
      map_ajouter = fil,
      simplification_ae = TRUE,      # défaut de l'UI v2
      exclure_dep_nulles = FALSE
    )

    # Dépenses MAP chargées SANS métadonnées → note « mode partiel »
    # affichée (condition : MAP ou SIFAC sans métadonnées).
    note <- out_html(output, "accueil_note")
    expect_match(note, "Aucune métadonnée chargée", fixed = TRUE)
    expect_match(note, "mode partiel", fixed = TRUE)

    # Budget / Composantes de la dépense affichés (des dépenses sont
    # chargées) ; l'identité retombe sur l'application (pas de métadonnées).
    expect_match(out_html(output, "vb_budget"), "Budget total", fixed = TRUE)
    expect_match(out_html(output, "vb_composantes"),
                 "Composantes de la dépense", fixed = TRUE)
    expect_match(out_html(output, "titre_projet"),
                 "Tableau de Bord Budgétaire", fixed = TRUE)
    expect_match(out_html(output, "marque_nom"),
                 "Tableau de Bord Budgétaire", fixed = TRUE)

    # RETRAIT du fichier → plus aucune dépense ni métadonnée : note et
    # sections Budget/Composantes masquées de nouveau.
    session$setInputs(map_retirer = list(id = "f1", nonce = 0.5))
    expect_null(out_html(output, "accueil_note"))
    expect_null(out_html(output, "vb_budget"))
    expect_null(out_html(output, "vb_composantes"))
  }))
})

test_that("v2 chips MAP : un fichier invalide n'exclut que lui-même (C4 assoupli)", {
  env <- tbb_v2_charger()
  f <- file.path(d_exemples(),
                 "dotation_ceped/depenses_MAP_196R02_v2026-12-11.xlsx")
  skip_if_not(file.exists(f), "jeu d'exemple dotation_ceped absent")
  # fichier invalide : colonnes requises manquantes (vs la règle C4 v1 où
  # un fichier invalide invalidait TOUT l'import — assoupli en v2, PLAN.md)
  tmp <- tempfile(fileext = ".xlsx")
  writexl::write_xlsx(data.frame(a = 1, b = 2), tmp)
  on.exit(unlink(tmp), add = TRUE)

  type_x <- "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
  fil_multi <- rbind(
    data.frame(name = basename(f), size = file.info(f)$size,
               type = type_x, datapath = f, stringsAsFactors = FALSE),
    data.frame(name = "invalide.xlsx", size = file.info(tmp)$size,
               type = type_x, datapath = tmp, stringsAsFactors = FALSE)
  )

  n_map <- nrow(suppressWarnings(
    env$calcul_depenses_map(env$nettoyer_map(env$lire_map(f)))
  ))

  suppressWarnings(shiny::testServer(env$server, {
    session$flushReact()   # échauffement : consume la course « init »
    session$setInputs(map_ajouter = fil_multi, simplification_ae = TRUE,
                      exclure_dep_nulles = FALSE)

    # seules les dépenses du fichier VALIDE sont fusionnées
    dep <- depenses()
    expect_equal(nrow(dep), n_map)
    expect_true(all(grepl("^map_", dep$id)))
    # statut agrégé ✔ (au moins un fichier valide)
    expect_match(out_html(output, "statut_map"), "✔")
    # les deux puces sont affichées : une ✔ (valide) et une ✖ (invalide)
    chips <- out_html(output, "map_zone_chips")
    expect_match(chips, "chip-ok")
    expect_match(chips, "chip-ko")
  }))
})

test_that("v2 chips MAP : dédoublonnage par nom+size (ajout en double ignoré)", {
  env <- tbb_v2_charger()
  f <- file.path(d_exemples(),
                 "dotation_ceped/depenses_MAP_196R02_v2026-12-11.xlsx")
  skip_if_not(file.exists(f), "jeu d'exemple dotation_ceped absent")
  # même fichier via un SECOND chemin (datapath distinct → l'observateur se
  # re-déclenche) mais nom+size identiques → dédoublonné (chip_ajouter)
  tmp2 <- tempfile(fileext = ".xlsx")
  file.copy(f, tmp2)
  on.exit(unlink(tmp2), add = TRUE)

  type_x <- "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
  fil <- data.frame(name = basename(f), size = file.info(f)$size,
                    type = type_x, datapath = f, stringsAsFactors = FALSE)
  fil2 <- fil
  fil2$datapath <- tmp2

  n_map <- nrow(suppressWarnings(
    env$calcul_depenses_map(env$nettoyer_map(env$lire_map(f)))
  ))

  suppressWarnings(shiny::testServer(env$server, {
    session$flushReact()   # échauffement : consume la course « init »
    session$setInputs(map_ajouter = fil, simplification_ae = TRUE,
                      exclure_dep_nulles = FALSE)
    session$setInputs(map_ajouter = fil2, simplification_ae = TRUE,
                      exclure_dep_nulles = FALSE)
    # compté une seule fois (pas de doublon)
    expect_equal(nrow(depenses()), n_map)
  }))
})
