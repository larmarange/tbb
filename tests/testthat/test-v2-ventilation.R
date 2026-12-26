# Chantier E4 — Ventilation budgétaire : fonctions pures.
#
# Couvre la zone « Ventilation budgétaire (E4) » de v2/app_dev.R :
# normalisation / alertes de configuration, état d'affectation
# (initialisation fichier, mise à jour par lot, orphelines — décision
# E4.5), filtrage, table d'affectation, consommation par rubrique
# (agrégat, tableau, graphe), export (structure du fichier figé,
# écriture Excel/ODS). Les tests d'intégration serveur (cycle de vie
# de l'état, modales) sont dans la section dédiée plus bas.

# --- Configuration : normalisation et alertes -------------------

test_that("v2 ventilation : normaliser_config_ventilation — tri, déduplication, arrondi", {
  env <- tbb_v2_charger()
  cfg <- tibble::tibble(
    id_ventilation = c("1", "2", NA, "1", "", " 3 "),
    rubrique = c("A", "B", "C", "A2", "", "D"),
    groupe = c("g2", "g1", NA, "g2", NA, "g1"),
    previsionnel = c(100.456, 200, 50, 100, 10, 50.12),
    notes = c(NA, NA, NA, NA, NA, NA)
  )
  n <- env$normaliser_config_ventilation(cfg)
  # lignes sans identifiant écartées (NA et chaîne vide) ; «  3 » trimé
  expect_equal(nrow(n), 3)
  expect_setequal(n$id_ventilation, c("1", "2", "3"))
  # déduplication : première occurrence conservée (rubrique A, pas A2)
  expect_equal(n$rubrique[n$id_ventilation == "1"], "A")
  # arrondi à 2 décimales
  expect_equal(n$previsionnel[n$id_ventilation == "1"], 100.46)
  expect_equal(n$previsionnel[n$id_ventilation == "3"], 50.12)
  # tri par groupe (l'ordre stable conserve l'ordre d'origine à groupe
  # égal : id 2 avant id 3)
  expect_equal(n$groupe, c("g1", "g1", "g2"))
  # entrées dégénérées
  expect_equal(nrow(env$normaliser_config_ventilation(NULL)), 0)
  expect_equal(nrow(env$normaliser_config_ventilation(tibble::tibble())), 0)
})

test_that("v2 ventilation : alertes_config_ventilation — non ventilé, sur-ventilation, ids", {
  env <- tbb_v2_charger()
  cfg <- tibble::tibble(
    id_ventilation = c("1", "2", NA, "1", ""),
    rubrique = c("A", "B", "C", "A2", ""),
    groupe = c("g2", "g1", NA, "g2", NA),
    previsionnel = c(100.456, 200, 50, 100, 10),
    notes = c(NA, NA, NA, NA, NA)
  )
  # somme des prévisionnels = 460.456
  al <- env$alertes_config_ventilation(cfg, 400)
  expect_equal(al$non_ventile, 400 - 460.456)
  expect_true(al$sur_ventilation)          # non ventilé < 0 (A14)
  expect_equal(al$ids_manquants, 2L)       # ligne NA (rubrique C) + ligne "" (prévia 10)
  expect_identical(al$doublons, "1")
  # pas de sur-ventilation
  al2 <- env$alertes_config_ventilation(cfg, 500)
  expect_false(al2$sur_ventilation)
  expect_equal(al2$non_ventile, 39.544)
  # pas de budget (métadonnées non chargées) : non_ventile NULL
  al3 <- env$alertes_config_ventilation(cfg, NULL)
  expect_null(al3$non_ventile)
  expect_false(al3$sur_ventilation)
  # configuration vide
  al4 <- env$alertes_config_ventilation(NULL, 100)
  expect_equal(al4$non_ventile, 100)
  expect_equal(al4$ids_manquants, 0L)
})

test_that("v2 ventilation : valider_rubrique — id obligatoire et unique", {
  env <- tbb_v2_charger()
  expect_false(env$valider_rubrique("", "R")$ok)
  expect_false(env$valider_rubrique("  ", "R")$ok)
  expect_false(env$valider_rubrique("1", "")$ok)
  expect_false(env$valider_rubrique("1", "   ")$ok)
  # id déjà pris par une AUTRE ligne
  ko <- env$valider_rubrique("1", "R", c("1", "2"))
  expect_false(ko$ok)
  expect_match(ko$raison, "existe déjà")
  # édition : la ligne ne se compare qu'aux autres
  expect_true(env$valider_rubrique("1", "R", c("1", "2"), "1")$ok)
  expect_false(env$valider_rubrique("2", "R", c("1", "2"), "1")$ok)
  # id libre
  expect_true(env$valider_rubrique("3", "R", c("1", "2"))$ok)
  # ids NA / vides de l'état ignorés
  expect_true(env$valider_rubrique("1", "R", c(NA, ""))$ok)
})

test_that("v2 ventilation : maj_ligne_config — ajout, remplacement, surplus hors contrat", {
  env <- tbb_v2_charger()
  c0 <- env$config_avec_colonnes(tibble::tibble())
  expect_equal(nrow(c0), 0)
  expect_type(c0$id_ventilation, "character")
  expect_type(c0$previsionnel, "double")

  ligne <- tibble::tibble(id_ventilation = "1", rubrique = "R1",
                          groupe = "g", previsionnel = 10, notes = NA)
  c1 <- env$maj_ligne_config(c0, ligne)
  expect_equal(nrow(c1), 1)
  expect_equal(c1$rubrique, "R1")

  # remplacement (édition, même id)
  ligne2 <- tibble::tibble(id_ventilation = "1", rubrique = "R1b",
                           groupe = "g", previsionnel = 20, notes = NA)
  c2 <- env$maj_ligne_config(c1, ligne2, "1")
  expect_equal(nrow(c2), 1)
  expect_equal(c2$rubrique, "R1b")
  expect_equal(c2$previsionnel, 20)

  # colonnes hors contrat (feuille importée) : NA typés à l'ajout,
  # conservés au remplacement (bug de types logique/character corrigé)
  cfgx <- tibble::tibble(id_ventilation = "1", rubrique = "R",
                         groupe = "g", previsionnel = 1, notes = NA,
                         extra_num = 42, extra_chr = "x")
  cx <- env$maj_ligne_config(cfgx, ligne)
  expect_equal(nrow(cx), 2)
  expect_true(is.na(cx$extra_num[2]))
  expect_true(is.na(cx$extra_chr[2]))
  expect_type(cx$extra_num, "double")
  cx2 <- env$maj_ligne_config(cx, ligne2, "1")
  expect_equal(cx2$extra_num[1], 42)   # surplus de la ligne éditée conservé
})

test_that("v2 ventilation : retirer_lignes_config — par indice", {
  env <- tbb_v2_charger()
  cfg <- tibble::tibble(
    id_ventilation = c("1", "2", NA),
    rubrique = c("A", "B", "C"), groupe = c("g", "g", NA),
    previsionnel = c(1, 2, 3), notes = c(NA, NA, NA)
  )
  expect_equal(nrow(env$retirer_lignes_config(cfg, 2L)), 2)
  # ligne sans identifiant supprimable par indice aussi
  expect_equal(nrow(env$retirer_lignes_config(cfg, 3L)), 2)
  expect_equal(nrow(env$retirer_lignes_config(cfg, NULL)), 3)
  expect_equal(nrow(env$retirer_lignes_config(NULL, 1)), 0)
})

# --- Affectations : état en mémoire ------------------------------

test_that("v2 ventilation : affectations_depuis_fichier — contrat, orphelines conservées", {
  env <- tbb_v2_charger()
  vent <- tibble::tibble(
    id_depense = c("map_1", "map_2", NA, "", "map_1"),
    id_ventilation = c("1", "", NA, "2", "2"),
    notes = c("n1", "n2", NA, NA, NA)
  )
  a <- env$affectations_depuis_fichier(vent)
  # lignes sans id_depense écartées ; déduplication : DERNIÈRE conservée
  expect_equal(nrow(a), 2)
  expect_equal(a$id_depense, c("map_2", "map_1"))
  expect_equal(a$id_ventilation[2], "2")
  expect_true(is.na(a$id_ventilation[1]))   # "" normalisé NA
  expect_equal(a$notes[1], "n2")
  # identifiants numériques coercés en character
  a2 <- env$affectations_depuis_fichier(
    tibble::tibble(id_depense = 1, id_ventilation = 2, notes = NA))
  expect_equal(a2$id_depense, "1")
  expect_equal(a2$id_ventilation, "2")
  # colonne manquante (garde défensive) : NA character typés
  a3 <- env$affectations_depuis_fichier(tibble::tibble(id_depense = "d1"))
  expect_true(is.na(a3$id_ventilation))
  expect_type(a3$id_ventilation, "character")
  expect_equal(nrow(env$affectations_depuis_fichier(NULL)), 0)
})

test_that("v2 ventilation : affectations_maj — par lot, notes intactes, lignes neuves", {
  env <- tbb_v2_charger()
  a <- env$affectations_depuis_fichier(tibble::tibble(
    id_depense = c("d1", "d2"), id_ventilation = c("1", "2"),
    notes = c("n1", "n2")))
  # application par lot : rubrique seule, notes NON touchées (v1)
  a2 <- env$affectations_maj(a, c("d1", "d2"), "1")
  expect_equal(a2$id_ventilation, c("1", "1"))
  expect_equal(a2$notes, c("n1", "n2"))
  # vidage (NA) : la note survive
  a3 <- env$affectations_maj(a2, "d1", NA_character_)
  expect_true(is.na(a3$id_ventilation[1]))
  expect_equal(a3$notes[1], "n1")
  # id absent de l'état : ligne ajoutée
  a4 <- env$affectations_maj(a3, "d9", "2", "note neuve")
  expect_equal(nrow(a4), 3)
  expect_equal(a4$id_ventilation[3], "2")
  expect_equal(a4$notes[3], "note neuve")
  # ids vides / NULL ignorés
  expect_equal(nrow(env$affectations_maj(a4, character(), "1")), 3)
  expect_equal(nrow(env$affectations_maj(a4, NA_character_, "1")), 3)
  # ni rubrique ni note : état inchangé
  expect_equal(env$affectations_maj(a4, "d1"), a4)
  # état NULL : créé
  a5 <- env$affectations_maj(NULL, "d1", "1")
  expect_equal(nrow(a5), 1)
})

test_that("v2 ventilation : orphelines — détection des deux cas, aucun nettoyage auto", {
  env <- tbb_v2_charger()
  ids_dep <- c("map_2", "map_3")
  ids_cfg <- c("1", "2")

  # cas A seul : dépense absente, rubrique connue
  a <- env$affectations_maj(env$affectations_vide(), "map_9", "1", "note")
  o <- env$detecter_affectations_orphelines(a, ids_dep, ids_cfg)
  expect_equal(nrow(o), 1)
  expect_equal(o$raison, "dépense non retrouvée")

  # cas B seul : dépense présente, rubrique inconnue
  b <- env$affectations_maj(env$affectations_vide(), "map_2", "9")
  o2 <- env$detecter_affectations_orphelines(b, ids_dep, ids_cfg)
  expect_equal(o2$raison, "rubrique inconnue (supprimée ?)")

  # les deux cas
  c <- env$affectations_maj(env$affectations_vide(), "map_9", "9")
  o3 <- env$detecter_affectations_orphelines(c, ids_dep, ids_cfg)
  expect_equal(o3$raison, "dépense non retrouvée ; rubrique inconnue")

  # note seule sur dépense PRÉSENTE : pas orpheline
  d <- env$affectations_maj(env$affectations_vide(), "map_2", NA, "note seule")
  expect_null(env$detecter_affectations_orphelines(d, ids_dep, ids_cfg))

  # aucune orpheline : NULL
  e <- env$affectations_maj(env$affectations_vide(), "map_2", "1")
  expect_null(env$detecter_affectations_orphelines(e, ids_dep, ids_cfg))

  # retirer_orphelines : retrait par id (action explicite — E4.5)
  r <- env$retirer_orphelines(c, o3)
  expect_equal(nrow(r), 0)
  r2 <- env$retirer_orphelines(a, o)
  expect_equal(nrow(r2), 0)
  # sans orpheline : état inchangé
  expect_equal(env$retirer_orphelines(e, NULL), e)
})

test_that("v2 ventilation : rejeu automatique des orphelines (dépense rechargée)", {
  env <- tbb_v2_charger()
  # état : map_9 ventilée, fichier de dépenses map_9 absent
  a <- env$affectations_maj(env$affectations_vide(), "map_9", "1")
  expect_equal(nrow(env$detecter_affectations_orphelines(
    a, "map_2", "1")), 1)
  # le fichier map_9 est chargé : l'affectation redevient normale
  # SANS action (jointure d'affichage par id)
  expect_null(env$detecter_affectations_orphelines(
    a, c("map_2", "map_9"), "1"))
})

# --- Filtrage et table d'affectation -----------------------------

test_that("v2 ventilation : filtrer_lignes_affectation — sentinelles et recherche", {
  env <- tbb_v2_charger()
  dep <- tibble::tibble(
    id_depense = c("d1", "d2", "d3"),
    annee = c("2019", "2021", "2022"),
    nature = c("F", "I", "F"),
    description = c("Aaa", "Bbb", "Ccc"),
    montant = c(10, 20, 30),
    id_ventilation = c("1", NA, NA),
    notes = c(NA, NA, NA),
    Ventilation = c("R1", "—", "—")
  )
  # aucun filtre / sentinelle « toutes » : table intacte
  expect_equal(nrow(env$filtrer_lignes_affectation(dep, "", "", "", "")), 3)
  expect_equal(
    nrow(env$filtrer_lignes_affectation(
      dep, "__tous__", "__tous__", "__tous__", "")), 3)
  expect_equal(env$filtrer_lignes_affectation(dep, NULL, NULL, NULL, NULL),
               dep)
  # année / nature
  expect_equal(
    env$filtrer_lignes_affectation(dep, "2021", "", "", "")$id_depense, "d2")
  expect_equal(
    env$filtrer_lignes_affectation(dep, "", "F", "", "")$id_depense,
    c("d1", "d3"))
  # rubrique : identifiant ou « non ventilées »
  expect_equal(
    env$filtrer_lignes_affectation(dep, "", "", "1", "")$id_depense, "d1")
  expect_equal(
    env$filtrer_lignes_affectation(
      dep, "", "", "__non_ventilees__", "")$id_depense, c("d2", "d3"))
  # recherche : littérale, insensible à la casse, id + description
  expect_equal(
    env$filtrer_lignes_affectation(dep, "", "", "", "dakar")$id_depense,
    character(0))
  expect_equal(
    env$filtrer_lignes_affectation(dep, "", "", "", "AAA")$id_depense, "d1")
  expect_equal(
    env$filtrer_lignes_affectation(dep, "", "", "", "2")$id_depense, "d2")
  # combinaison + résultat vide
  expect_equal(
    nrow(env$filtrer_lignes_affectation(dep, "2019", "I", "", "")), 0)
  # dep NULL / vide
  expect_null(env$filtrer_lignes_affectation(NULL, "", "", "", ""))
})

test_that("v2 ventilation : table_affectation — colonnes, libellés, cas B", {
  env <- tbb_v2_charger()
  dep <- tibble::tibble(
    id = c("d1", "d2"), annee = c(2019, 2021), nature = c("F", "I"),
    description = c("Aaa", "Bbb"), montant = c(10, 20))
  aff <- env$affectations_maj(env$affectations_vide(), "d1", "1", "note d1")
  cfg <- tibble::tibble(id_ventilation = "1", rubrique = "R1",
                        groupe = "g", previsionnel = 100, notes = NA)
  t <- env$table_affectation(dep, aff, cfg)
  expect_equal(names(t), c("id_depense", "annee", "nature", "description",
                           "montant", "id_ventilation", "notes",
                           "Ventilation"))
  expect_equal(t$Ventilation[1], "R1")
  expect_equal(t$Ventilation[2], "—")        # non ventilée
  expect_equal(t$id_ventilation[2], NA_character_)
  # cas B : rubrique inconnue -> libellé explicite
  aff2 <- env$affectations_maj(aff, "d2", "9")
  t2 <- env$table_affectation(dep, aff2, cfg)
  expect_equal(t2$Ventilation[2], "⚠ 9 (inconnue)")
  # orpheline (dépense absente de dep) : ignorée par la jointure
  aff3 <- env$affectations_maj(aff2, "dX", "1")
  t3 <- env$table_affectation(dep, aff3, cfg)
  expect_equal(nrow(t3), 2)
  # dep NULL
  expect_null(env$table_affectation(NULL, aff, cfg))
})

# --- Consommation par rubrique -----------------------------------

test_that("v2 ventilation : depenses_ventilees et consommation_ventilation", {
  env <- tbb_v2_charger()
  dep <- tibble::tibble(
    id = c("d1", "d2", "d3"), annee = c(2019, 2019, 2020),
    reserve = c(1, 2, 3), engage = c(3, 4, 5), paye = c(5, 6, 7),
    bloque = c(7, 8, 9), montant = c(16, 20, 24))
  aff <- env$affectations_maj(env$affectations_vide(), c("d1", "d3"), "1")
  aff <- env$affectations_maj(aff, "d2", "9")   # rubrique inconnue
  cfg <- tibble::tibble(id_ventilation = "1", rubrique = "R1",
                        groupe = "g", previsionnel = 100, notes = NA)
  dv <- env$depenses_ventilees(dep, aff, cfg)
  expect_equal(dv$id_ventilation[1], "1")
  expect_true(is.na(dv$id_ventilation[2]))    # rubrique inconnue -> NA
  expect_equal(dv$id_ventilation[3], "1")
  conso <- env$consommation_ventilation(dv)
  # d1 + d3 (id 1, 2019 et 2020) ; d2 seul (NA, 2019)
  expect_equal(nrow(conso), 3)
  # (l'id NA de d2 donne NA dans la comparaison — exclusion explicite)
  expect_equal(
    conso$consomme[conso$annee == 2019 & conso$id_ventilation == "1" &
                     !is.na(conso$id_ventilation)], 16)
  expect_null(env$consommation_ventilation(NULL))
  expect_null(env$depenses_ventilees(NULL, aff, cfg))
})

test_that("v2 ventilation : tableau_consommation_ventilation — groupes et spéciaux", {
  env <- tbb_v2_charger()
  conso <- tibble::tibble(
    annee = c(2019, 2019, 2020),
    id_ventilation = c("1", NA, "1"),
    reserve = c(1, 2, 3), engage = c(3, 4, 5), paye = c(5, 6, 7),
    bloque = c(7, 8, 9), consomme = c(16, 20, 24))
  cfg <- tibble::tibble(
    id_ventilation = c("1", "2"), rubrique = c("R1", "R2"),
    groupe = c("g1", "g1"), previsionnel = c(100, 50),
    notes = c(NA, NA))
  tt <- env$tableau_consommation_ventilation(conso, cfg, 40)
  expect_true("GROUPE / rubrique de ventilation" %in% names(tt))
  # lignes : total du groupe g1, R1, NON GROUPÉES, Non ventilées
  lbl <- tt$`GROUPE / rubrique de ventilation`
  expect_true(any(grepl("G1", lbl, fixed = TRUE)))     # capitales HTML
  expect_true("R1" %in% lbl)
  expect_true("Non ventilées" %in% lbl)
  expect_true(any(grepl("NON GROUPÉES", lbl, fixed = TRUE)))
  # le prévisionnel non ventilé (40) alimente la ligne « Non ventilées »
  i_nv <- which(lbl == "Non ventilées")
  expect_equal(tt$Prévisionnel[i_nv], 40)
  expect_equal(tt$`Total consommé`[i_nv], 20)
  # part consommée protégée (div_protegee) et disponible
  expect_match(tt$`Part consommée`[i_nv], "50,0%")
  expect_equal(tt$Disponible[i_nv], 20)
  # sans prévisionnel : « — » (A10)
  tt2 <- env$tableau_consommation_ventilation(conso, cfg, NULL)
  i_r1 <- which(tt2$`GROUPE / rubrique de ventilation` == "R1")
  expect_equal(tt2$Prévisionnel[i_r1], 100)
  expect_null(env$tableau_consommation_ventilation(NULL, cfg, NULL))
})

test_that("v2 ventilation : plot_conso_ventilation — ggplot statique", {
  env <- tbb_v2_charger()
  conso <- tibble::tibble(
    annee = 2019, id_ventilation = "1",
    reserve = 1, engage = 3, paye = 5, bloque = 7, consomme = 16)
  cfg <- tibble::tibble(id_ventilation = "1", rubrique = "R1",
                        groupe = "g", previsionnel = 100, notes = NA)
  p <- env$plot_conso_ventilation(conso, cfg, 40)
  expect_s3_class(p, "ggplot")
  expect_null(env$plot_conso_ventilation(NULL, cfg, NULL))
  # construction sans erreur même sans prévisionnel nul
  p2 <- env$plot_conso_ventilation(conso, cfg, 0)
  expect_s3_class(p2, "ggplot")
})

# --- Export ------------------------------------------------------

test_that("v2 ventilation : construire_export_ventilation — contrat figé", {
  env <- tbb_v2_charger()
  cfg <- tibble::tibble(id_ventilation = "1", rubrique = "R1",
                        groupe = "g", previsionnel = 100, notes = NA)
  aff <- env$affectations_maj(env$affectations_vide(), "d1", "1", "note")
  aff <- env$affectations_maj(aff, "d2", NA, NA)      # ni rubrique ni note
  aff <- env$affectations_maj(aff, "dX", "1", NA)     # orpheline : conservée
  ex <- env$construire_export_ventilation(cfg, aff)
  expect_identical(names(ex), c("configuration", "ventilation"))
  expect_identical(names(ex$configuration),
                   env$cols_feuille_configuration)
  expect_identical(names(ex$ventilation),
                   env$cols_feuille_ventilation)
  # seule la ligne avec affectation (d1) + l'orpheline (dX) sortent
  expect_equal(nrow(ex$ventilation), 2)
  expect_setequal(ex$ventilation$id_depense, c("d1", "dX"))
  # états vides : feuilles vides aux colonnes du contrat
  ex2 <- env$construire_export_ventilation(NULL, NULL)
  expect_equal(nrow(ex2$configuration), 0)
  expect_equal(nrow(ex2$ventilation), 0)
  expect_identical(names(ex2$configuration),
                   env$cols_feuille_configuration)
})

test_that("v2 ventilation : ecrire_ventilation — Excel et ODS (2 feuilles)", {
  env <- tbb_v2_charger()
  ex <- list(
    configuration = tibble::tibble(id_ventilation = "1",
                                   rubrique = "R1", groupe = "g",
                                   previsionnel = 100, notes = NA),
    ventilation = tibble::tibble(id_ventilation = "1", id_depense = "d1",
                                 notes = "note")
  )
  fx <- tempfile(fileext = ".xlsx")
  env$ecrire_ventilation(ex, fx, "xlsx")
  expect_identical(readxl::excel_sheets(fx),
                   c("configuration", "ventilation"))
  fo <- tempfile(fileext = ".ods")
  env$ecrire_ventilation(ex, fo, "ods")
  expect_gt(file.info(fo)$size, 0)
  # round-trip ODS : les deux feuilles se relisent par nom
  cfg_ods <- readODS::read_ods(fo, sheet = "configuration")
  vent_ods <- readODS::read_ods(fo, sheet = "ventilation")
  expect_equal(nrow(cfg_ods), 1)
  expect_equal(vent_ods$id_depense, "d1")
  # format inconnu : erreur
  expect_error(env$ecrire_ventilation(ex, tempfile(), "csv"))
})

test_that("v2 ventilation : nom_export_ventilation — nomenclature v1", {
  env <- tbb_v2_charger()
  expect_equal(env$nom_export_ventilation(NULL, "xlsx"),
               "ventilation_budgetaire.xlsx")
  expect_equal(env$nom_export_ventilation("Projet Test", "ods"),
               "ventilation_budgetaire_Projet_Test.ods")
  expect_equal(env$nom_export_ventilation("  ", "xlsx"),
               "ventilation_budgetaire.xlsx")
})

# --- Ré-import : affectations écrasées (décision E4.4) ---------------

test_that("v2 ventilation : compter_affectations_eccrasees — ré-import", {
  env <- tbb_v2_charger()
  fichier <- tibble::tibble(
    id_depense = c("d1", "d2"),
    id_ventilation = c("1", "2"),
    notes = c(NA, NA))

  # état vide / NULL : rien à écraser
  expect_equal(env$compter_affectations_eccrasees(NULL, fichier), 0L)
  expect_equal(
    env$compter_affectations_eccrasees(env$affectations_vide(), fichier), 0L)

  # état identique au fichier : rien d'écrasé
  a <- env$affectations_depuis_fichier(fichier)
  expect_equal(env$compter_affectations_eccrasees(a, fichier), 0L)

  # une rubrique modifiée
  a2 <- env$affectations_maj(a, "d1", "9")
  expect_equal(env$compter_affectations_eccrasees(a2, fichier), 1L)

  # une note ajoutée (la rubrique seule ne suffit pas à « écraser »)
  a3 <- env$affectations_maj(a, "d1", NA, "note")
  expect_equal(env$compter_affectations_eccrasees(a3, fichier), 1L)

  # ligne absente du fichier : écrasée
  a4 <- env$affectations_maj(a, "dX", "1")
  expect_equal(env$compter_affectations_eccrasees(a4, fichier), 1L)

  # le fichier EN CONTIENT plus que l'état : rien n'est écrasé
  fichier2 <- tibble::tibble(
    id_depense = c("d1", "d2", "d3"),
    id_ventilation = c("1", "2", "1"),
    notes = c(NA, NA, NA))
  expect_equal(env$compter_affectations_eccrasees(a, fichier2), 0L)

  # combination : d1 modifiée + dX absente
  a5 <- env$affectations_maj(env$affectations_maj(a, "d1", "9"), "dX", "1")
  expect_equal(env$compter_affectations_eccrasees(a5, fichier), 2L)

  # distinctions NA / vides : les deux états normalisés (NA partout)
  # sont identiques — rien d'écrasé
  expect_equal(
    env$compter_affectations_eccrasees(
      tibble::tibble(id_depense = "d1", id_ventilation = NA_character_,
                     notes = NA_character_),
      tibble::tibble(id_depense = "d1", id_ventilation = NA_character_,
                     notes = NA_character_)),
    0L)
})