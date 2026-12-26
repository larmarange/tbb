# Chantier E4 — Ventilation budgétaire : fonctions pures.
#
# Couvre la zone « Ventilation budgétaire (E4) » de v2/app.R :
# normalisation / alertes de configuration, état d'affectation
# (initialisation fichier, mise à jour par lot, orphelines — décision
# E4.5), filtrage, table d'affectation, consommation par rubrique
# (agrégat, tableau, graphe), export (structure du fichier figé,
# écriture Excel/ODS). Les tests d'intégration serveur (cycle de vie
# de l'état, modales) sont dans la section dédiée plus bas.

# --- Configuration : normalisation et alertes -------------------

test_that("v2 ventilation : normaliser_config_ventilation — tri, déduplication, arrondi", {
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

test_that("v2 ventilation : alertes_config_ventilation — non ventilé, sur-ventilation, ids", {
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

test_that("v2 ventilation : valider_rubrique — id obligatoire et unique", {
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

test_that("v2 ventilation : config_avec_colonnes — colonnes manquantes sur n > 0 (régression 26/12/2026)", {
  # Bug LATENT : `rep(numeric(), n)` donne numeric(0) QUEL QUE SOIT n
  # (rep d'un vecteur vide) — l'assignation d'une colonne manquante
  # (« previsionnel ») ÉCHOUAIT sur une config à n > 0 ligne (« Assigned
  # data has 0 rows »). En pratique jamais déclenché en prod (configs
  # importées / modales portant toutes les colonnes du contrat) —
  # découvert par le test « section Ventilation omise » du rapport
  # (fixture minimale). Corrigé en rep(NA_real_, n).
  env <- tbb_v2_charger()
  partiel <- tibble::tibble(id_ventilation = "1", rubrique = "R1")
  c <- env$config_avec_colonnes(partiel)
  expect_equal(nrow(c), 1)
  expect_type(c$previsionnel, "double")
  expect_true(is.na(c$previsionnel))
  expect_type(c$groupe, "character")
  expect_true(is.na(c$groupe))
})

test_that("v2 ventilation : maj_ligne_config — ajout, remplacement, surplus hors contrat", {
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

test_that("v2 ventilation : retirer_lignes_config — par indice", {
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

test_that("v2 ventilation : renommer_rubrique — propagation aux affectations", {
  env <- tbb_v2_charger()
  aff <- tibble::tibble(
    id_depense = c("d1", "d2", "d3", "d4"),
    id_ventilation = c("ancien", "autre", NA, "ancien"),
    notes = c(NA, NA, NA, "note")
  )
  # renommage : les lignes pointant sur l'ancien id basculent
  r <- env$renommer_rubrique(aff, "ancien", "nouveau")
  expect_equal(r$id_ventilation, c("nouveau", "autre", NA, "nouveau"))
  expect_equal(r$notes, aff$notes)          # notes intactes
  expect_equal(nrow(r), 4)                  # aucune ligne perdue/ajoutée
  # ids vides / égaux / NULL : sans effet
  expect_equal(env$renommer_rubrique(aff, "", "x"), aff)
  expect_equal(env$renommer_rubrique(aff, "ancien", "ancien"), aff)
  expect_equal(env$renommer_rubrique(aff, NA, "x"), aff)
  expect_null(env$renommer_rubrique(NULL, "a", "b"))
  # espaces ignorés (normalisation trim des deux côtés)
  r2 <- env$renommer_rubrique(aff, " ancien ", "nouveau")
  expect_equal(r2$id_ventilation[1], "nouveau")
})

test_that("v2 ventilation : desaffecter_rubriques — id vidé, notes conservées", {
  env <- tbb_v2_charger()
  aff <- tibble::tibble(
    id_depense = c("d1", "d2", "d3", "d4"),
    id_ventilation = c("r1", "r2", NA, "r1"),
    notes = c("n1", NA, "n3", "n4")
  )
  # suppression de r1 : les lignes pointant sur r1 deviennent non ventilées
  d <- env$desaffecter_rubriques(aff, "r1")
  expect_equal(d$id_ventilation, c(NA, "r2", NA, NA))
  expect_equal(d$notes, aff$notes)          # NOTES CONSERVÉES
  expect_equal(nrow(d), 4)                  # lignes conservées (pas supprimées)
  # ids vides : sans effet
  expect_equal(env$desaffecter_rubriques(aff, character()), aff)
  expect_equal(env$desaffecter_rubriques(aff, NA), aff)
  expect_null(env$desaffecter_rubriques(NULL, "r1"))
  # plusieurs identifiants supprimés d'un coup
  d2 <- env$desaffecter_rubriques(aff, c("r1", "r2"))
  expect_equal(d2$id_ventilation, rep(NA_character_, 4))
})

# --- Affectations : état en mémoire ------------------------------

test_that("v2 ventilation : affectations_depuis_fichier — contrat, orphelines conservées", {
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

test_that("v2 ventilation : affectations_maj — par lot, notes intactes, lignes neuves", {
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

test_that("v2 ventilation : orphelines — détection des deux cas, aucun nettoyage auto", {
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
  expect_equal(o2$raison, "rubrique inconnue (supprimée ?)")

  # les deux cas
  c <- env$affectations_maj(env$affectations_vide(), "map_9", "9")
  o3 <- env$detecter_affectations_orphelines(c, ids_dep, ids_cfg)
  expect_equal(o3$raison, "dépense non retrouvée ; rubrique inconnue")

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

test_that("v2 ventilation : rejeu automatique des orphelines (dépense rechargée)", {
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

test_that("v2 ventilation : filtrer_lignes_affectation — sentinelles, source, ids, recherche", {
  env <- tbb_v2_charger()
  dep <- tibble::tibble(
    id_depense = c("map_d1", "sifac_d2", "rh_d3"),
    annee = c("2019", "2021", "2022"),
    nature = c("F", "I", "F"),
    description = c("Aaa", "Bbb", "Ccc"),
    montant = c(10, 20, 30),
    id_ventilation = c("1", NA, NA),
    notes = c(NA, NA, NA),
    Ventilation = c("R1", "—", "—")
  )
  # aucun filtre / sentinelle « toutes » : table intacte
  expect_equal(nrow(env$filtrer_lignes_affectation(dep, "", "", "", NULL, "")),
               3)
  expect_equal(
    nrow(env$filtrer_lignes_affectation(
      dep, "__tous__", "__tous__", "__tous__", NULL, "")), 3)
  expect_equal(
    env$filtrer_lignes_affectation(dep, NULL, NULL, NULL, NULL, NULL),
    dep)
  # année / nature
  expect_equal(
    env$filtrer_lignes_affectation(dep, "2021", "", "", NULL, "")$id_depense,
    "sifac_d2")
  expect_equal(
    env$filtrer_lignes_affectation(dep, "", "F", "", NULL, "")$id_depense,
    c("map_d1", "rh_d3"))
  # source (révision du 26/12/2026 — déduite du préfixe d'id)
  expect_equal(
    env$filtrer_lignes_affectation(dep, "", "", "MAP", NULL, "")$id_depense,
    "map_d1")
  expect_equal(
    env$filtrer_lignes_affectation(dep, "", "", "SIFAC", NULL, "")$id_depense,
    "sifac_d2")
  expect_equal(
    env$filtrer_lignes_affectation(dep, "", "", "Métadonnées", NULL,
                                   "")$id_depense, "rh_d3")
  # ids (restriction CFI/eOTP via ids_cfi_eotp — NULL = pas de restriction)
  expect_equal(
    env$filtrer_lignes_affectation(dep, "", "", "", "sifac_d2", "")$id_depense,
    "sifac_d2")
  expect_equal(
    env$filtrer_lignes_affectation(dep, "", "", "", character(0), "")$id_depense,
    character(0))
  # recherche : littérale, insensible à la casse, id + description
  expect_equal(
    env$filtrer_lignes_affectation(dep, "", "", "", NULL, "dakar")$id_depense,
    character(0))
  expect_equal(
    env$filtrer_lignes_affectation(dep, "", "", "", NULL, "AAA")$id_depense,
    "map_d1")
  expect_equal(
    env$filtrer_lignes_affectation(dep, "", "", "", NULL, "2")$id_depense,
    "sifac_d2")
  # combinaison + résultat vide
  expect_equal(
    nrow(env$filtrer_lignes_affectation(dep, "2019", "I", "", NULL, "")), 0)
  # dep NULL / vide
  expect_null(env$filtrer_lignes_affectation(NULL, "", "", "", NULL, ""))
})

test_that("v2 ventilation : table_affectation — colonnes, libellés, cas B", {
  env <- tbb_v2_charger()
  dep <- tibble::tibble(
    id = c("d1", "d2"), annee = c(2019, 2021), nature = c("F", "I"),
    description = c("Aaa", "Bbb"), montant = c(10, 20))
  aff <- env$affectations_maj(env$affectations_vide(), "d1", "1", "note d1")
  cfg <- tibble::tibble(id_ventilation = "1", rubrique = "R1",
                        groupe = "g", previsionnel = 100, notes = NA)
  t <- env$table_affectation(dep, aff, cfg)
  # ordre des colonnes : « Ventilation » PRÉCÈDE « notes » (décision
  # utilisateur du 26/12/2026)
  expect_equal(names(t), c("id_depense", "annee", "nature", "description",
                           "montant", "id_ventilation", "Ventilation",
                           "notes"))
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

test_that("v2 ventilation : depenses_ventilees et consommation_ventilation", {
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

test_that("v2 ventilation : tableau_conso_budget_rubrique — groupes et spéciaux (S21)", {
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
  tt <- env$tableau_conso_budget_rubrique(conso, cfg, 40)
  expect_true("GROUPE / rubrique de ventilation" %in% names(tt))
  expect_true("type_ligne" %in% names(tt))
  # lignes dans l'ordre : en-tête du groupe g1, R1, R2, NON GROUPÉES,
  # Non ventilées, Total (ligne d'en-tête AVANT ses rubriques)
  lbl <- tt$`GROUPE / rubrique de ventilation`
  expect_equal(lbl, c("G1", "R1", "R2", "NON GROUPÉES",
                      "Non ventilées", "Total"))
  expect_equal(tt$type_ligne, c("groupe", "rubrique", "rubrique",
                                "groupe", "rubrique", "total"))
  # le prévisionnel non ventilé (40) alimente la ligne « Non ventilées »
  i_nv <- which(lbl == "Non ventilées")
  expect_equal(tt$Prévisionnel[i_nv], 40)
  expect_equal(tt$Consommé[i_nv], 20)
  # part consommée NUMÉRIQUE (div_protegee — le renderer fait label_pourcent)
  expect_equal(tt$`Part consommée`[i_nv], 0.5)
  expect_equal(tt$Disponible[i_nv], 20)
  # ligne d'en-tête du groupe : sommes du groupe (R1 + R2)
  i_g1 <- which(lbl == "G1")
  expect_equal(tt$Prévisionnel[i_g1], 150)
  expect_equal(tt$Consommé[i_g1], 40)
  # ligne « Total » : somme des lignes RUBRIQUE (pas des en-têtes de
  # groupe — sinon double comptage) ; sa Part = ratio des TOTAUX
  i_tot <- which(lbl == "Total")
  expect_equal(tt$Prévisionnel[i_tot], 190)   # 100 + 50 + 40
  expect_equal(tt$Consommé[i_tot], 60)        # 40 + 0 + 20
  expect_equal(tt$`Part consommée`[i_tot], 60 / 190)
  expect_equal(tt$Disponible[i_tot], 130)
  # sans budget non ventilé : la ligne « Non ventilées » subsiste (dépense
  # sans affectation) avec prévisionnel 0 et Part « — » (A10 : div_protegee
  # → NA quand le prévisionnel est nul)
  tt2 <- env$tableau_conso_budget_rubrique(conso, cfg, NULL)
  lbl2 <- tt2$`GROUPE / rubrique de ventilation`
  i_nv2 <- which(lbl2 == "Non ventilées")
  expect_equal(tt2$Prévisionnel[i_nv2], 0)
  expect_true(is.na(tt2$`Part consommée`[i_nv2]))
  # rubrique sans consommation : montant 0 (jointure avec la configuration)
  i_r2 <- which(lbl2 == "R2")
  expect_equal(tt2$Consommé[i_r2], 0)
  expect_equal(tt2$Prévisionnel[i_r2], 50)
  expect_null(env$tableau_conso_budget_rubrique(NULL, cfg, NULL))
})

test_that("v2 ventilation : tableau_conso_annuelle_rubrique — années + Total (S21)", {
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
  tt <- env$tableau_conso_annuelle_rubrique(conso, cfg, 40)
  # colonnes : libellé + type_ligne (masqué) + années croissantes + Total
  expect_equal(names(tt), c("GROUPE / rubrique de ventilation",
                            "type_ligne", "2019", "2020", "Total"))
  # PAS de ligne « Total » (comme le tableau de référence de la Vue
  # annuelle — seule la colonne « Total » existe)
  lbl <- tt$`GROUPE / rubrique de ventilation`
  expect_equal(lbl, c("G1", "R1", "R2", "NON GROUPÉES", "Non ventilées"))
  expect_false("total" %in% tt$type_ligne)
  # R1 : 16 (2019) + 24 (2020) = 40 ; R2 (sans dépense) : 0
  i_r1 <- which(lbl == "R1")
  expect_equal(tt$`2019`[i_r1], 16)
  expect_equal(tt$`2020`[i_r1], 24)
  expect_equal(tt$Total[i_r1], 40)
  i_r2 <- which(lbl == "R2")
  expect_equal(tt$Total[i_r2], 0)
  # « Non ventilées » : dépense sans affectation de 2019 (2020 = 0)
  i_nv <- which(lbl == "Non ventilées")
  expect_equal(tt$`2019`[i_nv], 20)
  expect_equal(tt$`2020`[i_nv], 0)
  # en-tête du groupe g1 : sommes par année
  i_g1 <- which(lbl == "G1")
  expect_equal(tt$`2019`[i_g1], 16)
  expect_equal(tt$Total[i_g1], 40)
  expect_null(env$tableau_conso_annuelle_rubrique(NULL, cfg, NULL))
})

test_that("v2 ventilation : plot_conso_ventilation — ggplot statique", {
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

test_that("v2 ventilation : plot_conso_ventilation — thème moderne + grille claire, sans bordure (26/12/2026)", {
  env <- tbb_v2_charger()
  conso <- tibble::tibble(
    annee = 2019, id_ventilation = "1",
    reserve = 1, engage = 3, paye = 5, bloque = 7, consomme = 16)
  cfg <- tibble::tibble(id_ventilation = "1", rubrique = "R1",
                        groupe = "g", previsionnel = 100, notes = NA)
  p <- env$plot_conso_ventilation(conso, cfg, 40)
  # PAS de bordure sur les segments (même rationale que
  # plot_conso_annuelle — l'échange de couleurs suffit).
  expect_null(p$layers[[1]]$aes_params$colour)
  # Grille claire sur l'axe des valeurs (x — barres HORIZONTALES)
  # SEULEMENT ; l'axe catégoriel (y) est éteint explicitement.
  expect_identical(p$theme$panel.grid.major.x$colour, "grey90")
  expect_s3_class(p$theme$panel.grid.major.y, "element_blank")
  # Thème moderne (theme_gg_tbb) : ni ticks, ni grille mineure,
  # légende en BAS, bandeaux HORIZONTAUX (angle = 0).
  expect_s3_class(p$theme$axis.ticks, "element_blank")
  expect_s3_class(p$theme$panel.grid.minor, "element_blank")
  expect_identical(p$theme$legend.position, "bottom")
  expect_identical(p$theme$strip.text.y.left$angle, 0)
})

test_that("v2 ventilation : plot_conso_ventilation — texte réduit si >= 10 facettes (26/12/2026)", {
  env <- tbb_v2_charger()
  # Un bandeau par rubrique (jusqu'à 33 sur la dotation CEPED) : au-delà
  # de 9 rubriques, le texte global du graphe est réduit (base_size 9 ;
  # défaut 10 — cf. taille_base_ggplot).
  mk <- function(n_rub) {
    ids <- paste0("r", seq_len(n_rub))
    cfg <- tibble::tibble(id_ventilation = ids,
                          rubrique = paste("Rubrique", ids),
                          groupe = "g", previsionnel = 1000,
                          notes = NA_character_)
    conso <- tibble::tibble(annee = 2025, id_ventilation = ids,
                            reserve = 0, engage = 100, paye = 50,
                            bloque = 0, consomme = 150)
    env$plot_conso_ventilation(conso, cfg, NULL)
  }
  expect_equal(ggplot2::ggplot_build(mk(10))$plot$theme$text$size, 9)
  expect_equal(ggplot2::ggplot_build(mk(9))$plot$theme$text$size, 10)
})

test_that("v2 ventilation : plot_conso_ventilation — nom de rubrique long (wrap, 26/12/2026)", {
  env <- tbb_v2_charger()
  conso <- tibble::tibble(
    annee = 2019, id_ventilation = "1",
    reserve = 1, engage = 3, paye = 5, bloque = 7, consomme = 16)
  cfg <- tibble::tibble(id_ventilation = "1",
                        rubrique = "Achats de matériel informatique et consommables",
                        groupe = "g", previsionnel = 100, notes = NA)
  # Se construit sans erreur avec un nom long — le wrap (labeller
  # label_wrap_gen, 22 car.) évite le rognage du bandeau vertical
  # (défaut theme_minimal, angle 90°).
  expect_s3_class(env$plot_conso_ventilation(conso, cfg, NULL), "ggplot")
})

# --- Export ------------------------------------------------------

test_that("v2 ventilation : construire_export_ventilation — contrat figé", {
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

test_that("v2 ventilation : ecrire_ventilation — Excel et ODS (2 feuilles)", {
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

test_that("v2 ventilation : nom_export_ventilation — nomenclature v1", {
  env <- tbb_v2_charger()
  expect_equal(env$nom_export_ventilation(NULL, "xlsx"),
               "ventilation_budgetaire.xlsx")
  expect_equal(env$nom_export_ventilation("Projet Test", "ods"),
               "ventilation_budgetaire_Projet_Test.ods")
  expect_equal(env$nom_export_ventilation("  ", "xlsx"),
               "ventilation_budgetaire.xlsx")
})

# --- Ré-import : affectations écrasées (décision E4.4) ---------------

test_that("v2 ventilation : compter_affectations_eccrasees — ré-import", {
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

# --- E4 étape 3 : maj_ligne_config par indice --------------------------

test_that("v2 ventilation : maj_ligne_config — remplacement par indice", {
  env <- tbb_v2_charger()
  cfg <- tibble::tibble(
    id_ventilation = c("1", NA, "3"),
    rubrique = c("A", "B", "C"),
    groupe = c("g", NA, "g"),
    previsionnel = c(1, 2, 3),
    notes = c(NA, NA, NA),
    extra = c("x", "y", "z")          # colonne hors contrat (feuille
  )                                    # importée — conservée au remplacement
  ligne <- tibble::tibble(id_ventilation = "2bis", rubrique = "B2",
                          groupe = "g2", previsionnel = 20, notes = NA)

  # remplacement PAR INDICE (ligne 2 — sans identifiant d'origine :
  # le remplacement par identifiant NA ne matcherait aucune ligne)
  c1 <- env$maj_ligne_config(cfg, ligne, index = 2)
  expect_equal(nrow(c1), 3)
  expect_equal(c1$id_ventilation[2], "2bis")
  expect_equal(c1$rubrique[2], "B2")
  expect_equal(c1$previsionnel[2], 20)
  expect_equal(c1$extra[2], "y")        # surplus hors contrat conservé

  # indice hors plage sans id_modifie : AJOUT (garde défensive)
  c2 <- env$maj_ligne_config(cfg, ligne, index = 99)
  expect_equal(nrow(c2), 4)

  # l'indice est PRIORITAIRE sur id_modifie
  c3 <- env$maj_ligne_config(cfg, ligne, id_modifie = "1", index = 3)
  expect_equal(c3$id_ventilation[3], "2bis")
  expect_equal(c3$id_ventilation[1], "1")   # ligne 1 intacte
})

# --- E4 étape 3 : auxiliaires UI (constructeurs HTML) -------------------

test_that("v2 ventilation E4 : filtres_affectation_ui — selects et sentinelles", {
  env <- tbb_v2_charger()
  dep <- tibble::tibble(
    id_depense = c("map_d1", "rh_d2"), annee = c(2024, 2025),
    nature = c("Fonctionnement", "Personnel"),
    description = c("A", "B"), montant = c(10, 20),
    id_ventilation = c("r1", NA), notes = c(NA, NA),
    Ventilation = c("Rub 1", "—"))
  inter <- tibble::tibble(
    id = c("map_d1", "rh_d2"), annee = c(2024, 2025),
    nature = c("Fonctionnement", "Personnel"),
    cfi = c("10", "20"), eotp = c("100", "200"),
    reserve = c(1, 1), engage = c(1, 1), paye = c(1, 1), bloque = c(0, 0),
    montant = c(10, 10))
  h <- paste(as.character(env$filtres_affectation_ui(dep, inter)),
             collapse = " ")
  # les 6 filtres (ids attendus — output dédié côté serveur) —
  # révision du 26/12/2026 : RUBRIQUE retiré (l'affectation se fait en
  # place), CFI / eOTP / Source ajoutés.
  expect_match(h, "filtre_aff_annee")
  expect_match(h, "filtre_aff_nature")
  expect_match(h, "filtre_aff_cfi")
  expect_match(h, "filtre_aff_eotp")
  expect_match(h, "filtre_aff_source")
  expect_match(h, "filtre_aff_recherche")
  expect_false(grepl("filtre_aff_rubrique", h, fixed = TRUE))
  # sentinelles non vides (piège selectize, AGENTS.md)
  expect_match(h, "__tous__")
  # RÉGRESSION (bug de validation navigateur du 26/12/2026) : les CINQ
  # selects doivent contenir l'option « __tous__ » — sinon un select
  # créé avec selected = "__tous__" retombe sur la première valeur et
  # filtre silencieusement la table.
  n_tous <- lengths(regmatches(h, gregexpr('value="__tous__"', h)))[[1]]
  expect_equal(n_tous, 5)
  # source : choix déduits des préfixes d'id (source_depense)
  expect_match(h, ">MAP<")
  expect_match(h, "Métadonnées")
  # CFI / eOTP : choix déduits du tableau intermédiaire
  expect_match(h, ">10<")
  expect_match(h, ">200<")
  # sans intermédiaire : pas de filtres CFI / eOTP (source conservé)
  h2 <- paste(as.character(env$filtres_affectation_ui(dep, NULL)),
              collapse = " ")
  expect_false(grepl("filtre_aff_cfi", h2, fixed = TRUE))
  expect_false(grepl("filtre_aff_eotp", h2, fixed = TRUE))
  expect_match(h2, "filtre_aff_source")
  # dégénéré : pas de dépenses → pas de filtres
  expect_null(env$filtres_affectation_ui(NULL, inter))
  expect_null(env$filtres_affectation_ui(dep[0, ], inter))
})

test_that("v2 ventilation : lignes_groupees_ventilation — squelette partagé (S21)", {
  env <- tbb_v2_charger()
  # id « 2 » : groupe NA → NON GROUPÉES ; id NA : rubrique NA →
  # « Non ventilées » (le prévisionnel non ventilé n'intervient pas ici —
  # il est injecté par les fonctions de tableau, pas par le squelette).
  donnees <- tibble::tibble(
    id_ventilation = c("1", "2", NA),
    rubrique = c("R1", "R2", NA),
    groupe = c("g1", NA, NA),
    montant = c(10, 20, 30))
  tbl <- env$lignes_groupees_ventilation(donnees)
  expect_equal(names(tbl), c("label", "type_ligne", "montant"))
  # ordre : en-tête du groupe g1, R1, NON GROUPÉES (groupe NA), R2,
  # Non ventilées (rubrique NA en dernier du bloc NA)
  expect_equal(tbl$label, c("G1", "R1", "NON GROUPÉES", "R2",
                            "Non ventilées"))
  expect_equal(tbl$type_ligne, c("groupe", "rubrique", "groupe",
                                 "rubrique", "rubrique"))
  # sommes par groupe : g1 = 10 ; groupe NA = 20 + 30 = 50
  expect_equal(tbl$montant[tbl$label == "G1"], 10)
  expect_equal(tbl$montant[tbl$label == "NON GROUPÉES"], 50)
  # capitales pour les intitulés de groupe (tan au rendu)
  expect_true(all(tbl$label[tbl$type_ligne == "groupe"] ==
                    toupper(tbl$label[tbl$type_ligne == "groupe"])))
})

test_that("v2 ventilation : creer_style_ligne_groupe — tan / gras (S21)", {
  env <- tbb_v2_charger()
  types <- c("rubrique", "groupe", "total")
  st_tan <- env$creer_style_ligne_groupe(types, tan = TRUE)
  # ligne de groupe : titre en tan ASSOMBRIDI de la sidebar (#8f6f56 —
  # le tan clair #c9b3a1 de .sidebar-section-titre est conçu pour le
  # pétrole ; sur fond blanc il tombe à ~2:1), gras + lettrage
  st <- st_tan(NULL, 2)
  expect_equal(st$color, "#8f6f56")
  expect_equal(st$fontWeight, "bold")
  expect_equal(st$letterSpacing, "0.06em")
  # autres lignes : pas de style
  expect_null(st_tan(NULL, 1))
  expect_null(st_tan(NULL, 3))
  # sans tan (colonnes numériques) : gras seul
  st_gras <- env$creer_style_ligne_groupe(types)
  expect_equal(st_gras(NULL, 2), list(fontWeight = "bold"))
  expect_null(st_gras(NULL, 1))
})

test_that("v2 ventilation E4 : modale_rubrique_ui — ajout vs édition", {
  env <- tbb_v2_charger()
  h_ajout <- paste(as.character(env$modale_rubrique_ui(NULL)),
                   collapse = " ")
  expect_match(h_ajout, "Ajouter une rubrique")
  for (id in c("vent_cfg_id", "vent_cfg_rubrique", "vent_cfg_groupe",
               "vent_cfg_previsionnel", "vent_cfg_notes",
               "vent_cfg_sauver"))
    expect_match(h_ajout, id, fixed = TRUE)

  ligne <- tibble::tibble(id_ventilation = "r1", rubrique = "Rub 1",
                          groupe = "g", previsionnel = 150.5, notes = "n")
  h_edit <- paste(as.character(env$modale_rubrique_ui(ligne)),
                  collapse = " ")
  expect_match(h_edit, "Modifier une rubrique")
  # valeurs pré-remplies (champs du formulaire)
  expect_match(h_edit, "Rub 1")
  expect_match(h_edit, "150.5")
  expect_match(h_edit, ">n<|value=\"n\"")
})

test_that("v2 ventilation E4 : modale_rubrique_ui — présentation 26/12/2026", {
  env <- tbb_v2_charger()
  # icône folder (tuile + modale — décision utilisateur)
  h <- paste(as.character(env$modale_rubrique_ui(NULL)), collapse = " ")
  expect_match(h, "fa-folder|folder")
  # croix de fermeture en haut à droite (helper partagé croix_fermer_modale
  # — décision du 26/12/2026 ; shiny::modalDialog ne rend aucune croix par
  # défaut, celle-ci est la seule)
  expect_match(h, "modale-fermer-haut")
  # wrapper de présentation (compacité — CSS ; largeur par défaut 500 px,
  # comme les confirmations — décision du 26/12/2026)
  expect_match(h, "modale-form-rubrique")
  # bulles d'aide contextuelles (identifiant, groupe, prévisionnel)
  expect_match(h, "bslib-tooltip|aide-tip")
  expect_match(h, "snake_case")                    # aide de l'identifiant
  expect_match(h, "Consommation par rubrique")     # aide du groupe
  # suggestions de groupe : datalist avec les groupes existants (sans
  # doublon ni valeur vide) ; saisie libre toujours possible (input texte)
  h_grp <- paste(as.character(env$modale_rubrique_ui(
    NULL, groupes = c("logistique", "logistique", "", NA, "mission"))),
    collapse = " ")
  expect_match(h_grp, "vent_cfg_groupes_list")
  expect_match(h_grp, "logistique")
  expect_match(h_grp, "mission")
  n_log <- lengths(regmatches(h_grp,
    gregexpr("value=\"logistique\"", h_grp)))[[1]]
  expect_equal(n_log, 1)                           # pas de doublon
  # sans groupes : pas de datalist (input sans suggestion)
  expect_false(grepl("vent_cfg_groupes_list",
                     paste(as.character(env$modale_rubrique_ui(NULL)),
                           collapse = " "), fixed = TRUE))
})

test_that("v2 ventilation E4 : croix de fermeture — helper + toutes les modales (26/12/2026)", {
  env <- tbb_v2_charger()
  # helper : fermeture Bootstrap native par défaut (data-bs-dismiss)
  h <- paste(as.character(env$croix_fermer_modale()), collapse = " ")
  expect_match(h, "modale-fermer-haut")
  expect_match(h, "data-bs-dismiss=\"modal\"")
  expect_match(h, "aria-label=\"Fermer\"")
  # variante onclick : PAS de data-bs-dismiss (l'action JS remplace la
  # fermeture native — modale d'écrasement : la croix vaut « Annuler »,
  # nettoyage serveur de l'état en attente)
  h2 <- paste(as.character(env$croix_fermer_modale(
    onclick = "Shiny.setInputValue('x', 1)")), collapse = " ")
  expect_false(grepl("data-bs-dismiss", h2, fixed = TRUE))
  expect_match(h2, "Shiny.setInputValue")
  # TOUTES les modales de la ventilation portent la croix (décision
  # utilisateur du 26/12/2026 — la modale de détail est couverte par
  # test-v2-pages.R). NB : la modale d'affectation individuelle a été
  # SUPPRIMÉE le 26/12/2026 (édition en place des cellules —
  # creer_cellule_edition_*) : elle n'est plus dans la liste.
  ligne <- tibble::tibble(id_ventilation = "r1", rubrique = "Rub 1",
                          groupe = "g", previsionnel = 150.5, notes = "n")
  orph <- tibble::tibble(id_depense = "map_x", id_ventilation = "r9",
                         notes = NA_character_, raison = "cas A")
  modales <- list(
    env$modale_rubrique_ui(ligne),
    env$modale_confirmation_suppression_rubrique_ui(ligne, n_aff = 2),
    env$modale_confirmation_ecrasement_vent_ui("f.xlsx", n_aff = 3),
    env$modale_orphelines_ui(orph, NULL),
    env$modale_confirmation_orphelines_ui(2)
  )
  for (m in modales)
    expect_match(paste(as.character(m), collapse = " "), "modale-fermer-haut")
  # la croix de la modale d'écrasement vaut « Annuler » : elle déclenche
  # input$vent_ecraser_annuler (pas de simple data-bs-dismiss — l'état
  # « en attente » serait laissé sans nettoyage)
  h_ecr <- paste(as.character(
    env$modale_confirmation_ecrasement_vent_ui("f.xlsx")), collapse = " ")
  expect_match(h_ecr, "vent_ecraser_annuler")
})

test_that("v2 ventilation E4 : lire_montant_saisi — point ou virgule décimal (26/12/2026)", {
  env <- tbb_v2_charger()
  f <- env$lire_montant_saisi
  # formats acceptés
  expect_equal(f("150"), 150)
  expect_equal(f("150.5"), 150.5)
  expect_equal(f("150,50"), 150.5)          # virgule décimale
  expect_equal(f(" 150,50 "), 150.5)        # espaces de bord
  expect_equal(f("1 234,56"), 1234.56)      # séparateur de milliers (espace)
  expect_equal(f("1.234,56"), 1234.56)      # point = millier, virgule = décimale
  expect_equal(f("-2,5"), -2.5)
  expect_equal(f(".5"), 0.5)
  expect_equal(f("150."), 150)              # point terminal toléré
  expect_equal(f("0,01"), 0.01)
  # numériques (défensif — coercition propre)
  expect_equal(f(100), 100)
  # invalides -> NA
  expect_true(is.na(f("")))
  expect_true(is.na(f("   ")))
  expect_true(is.na(f(NULL)))
  expect_true(is.na(f("abc")))
  expect_true(is.na(f("150€")))
  expect_true(is.na(f("1,2,3")))            # plus d'une virgule
  expect_true(is.na(f("1.234.56")))         # plusieurs points, sans virgule
  expect_true(is.na(f("1e5")))              # pas de notation scientifique
  expect_true(is.na(f("--5")))
})

test_that("v2 ventilation E4 : champ_previsionnel — texte, unité €, inputmode (26/12/2026)", {
  env <- tbb_v2_charger()
  h <- paste(as.character(env$champ_previsionnel(150.5, "Prévisionnel")),
             collapse = " ")
  # champ TEXTE (pas type=number — la virgule y est refusée par certains
  # navigateurs) + inputmode decimal (claviers mobiles)
  expect_match(h, "type=\"text\"")
  expect_match(h, "inputmode=\"decimal\"")
  # unité € en suffixe Bootstrap (.input-group + .input-group-text)
  expect_match(h, "input-group-text")
  expect_match(h, "€")
  # pré-remplissage SANS arrondi, deux décimales minimales
  expect_match(h, "value=\"150.50\"")
  # valeur NULL -> champ vide (colonne optionnelle)
  expect_match(paste(as.character(env$champ_previsionnel(NULL, "P")),
                     collapse = " "), "value=\"\"")
  # grand montant : pas de notation scientifique
  expect_match(paste(as.character(
    env$champ_previsionnel(1234567.891, "P")), collapse = " "),
    "1234567.89")
  # le champ vit dans la modale formulaire (avec l'aide contextuelle)
  hm <- paste(as.character(env$modale_rubrique_ui(NULL)), collapse = " ")
  expect_match(hm, "vent_cfg_previsionnel")
  expect_match(hm, "POINT ou une VIRGULE")
})

test_that("v2 ventilation E4 : cellules éditables en place — renderers et choix (26/12/2026)", {
  env <- tbb_v2_charger()
  # choix_rubriques_vent : liste {v, l} pour le select client — libellé
  # « [id] rubrique » (noms_ventilation) ; NULL / 0 ligne -> liste vide
  cfg <- tibble::tibble(
    id_ventilation = c("r1", "r2"), rubrique = c("Rub 1", "Rub 2"),
    groupe = c("g", "g"), previsionnel = c(1, 2), notes = c(NA, NA))
  ch <- env$choix_rubriques_vent(cfg)
  expect_length(ch, 2)
  expect_equal(ch[[1]]$v, "r1")
  expect_equal(ch[[1]]$l, "[r1] Rub 1")
  expect_equal(ch[[2]]$l, "[r2] Rub 2")
  expect_equal(env$choix_rubriques_vent(NULL), list())
  expect_equal(env$choix_rubriques_vent(cfg[0, ]), list())

  # Table d'affichage (colonnes renommées comme côté serveur)
  aff <- tibble::tibble(
    Identifiant = c("map_d1", "rh_d2"), annee = c(2024, 2025),
    Nature = c("F", "I"), Description = c("A", "B"), Montant = c(10, 20),
    id_ventilation = c("r1", NA), Ventilation = c("Rub 1", "—"),
    Notes = c("note X", NA))

  # Cellule « Ventilation » : span cliquable (classes + data-*) — PAS
  # d'onclick inline (le clic est géré PAR DÉLÉGATION par le script
  # délégué du <head> : classes cellule-edition / cellule-edition-vent)
  fv <- env$creer_cellule_edition_affectation(aff, "Identifiant")
  hv <- paste(as.character(fv("Rub 1", 1)), collapse = " ")
  expect_match(hv, "cellule-edition cellule-edition-vent")
  expect_match(hv, 'data-id="map_d1"')
  expect_match(hv, 'data-valeur="r1"')
  expect_match(hv, "Rub 1")
  expect_false(grepl("onclick", hv, fixed = TRUE))
  expect_false(grepl("href", hv, fixed = TRUE))
  # non ventilée : data-valeur vide (chaîne) — le select client propose
  # « — Non ventilée — » (valeur '')
  hv2 <- paste(as.character(fv("—", 2)), collapse = " ")
  expect_match(hv2, 'data-valeur=""')
  # id NA (défensif) : valeur brute, pas de span
  aff_na <- aff
  aff_na$Identifiant[2] <- NA_character_
  fv_na <- env$creer_cellule_edition_affectation(aff_na, "Identifiant")
  expect_equal(as.character(fv_na("—", 2)), "—")

  # Cellule « Note » : note vide -> TIRET CADRATIN, cellule restant
  # cliquable (data-note vide) ; note présente -> texte + data-note
  fn <- env$creer_cellule_edition_note(aff, "Identifiant", "Notes")
  hn <- paste(as.character(fn("note X", 1)), collapse = " ")
  expect_match(hn, "cellule-edition cellule-edition-note")
  expect_match(hn, 'data-id="map_d1"')
  expect_match(hn, 'data-note="note X"')
  expect_match(hn, ">note X<")
  expect_false(grepl("onclick", hn, fixed = TRUE))
  hn2 <- paste(as.character(fn("—", 2)), collapse = " ")
  expect_match(hn2, ">—<")                # tiret cadratin si vide
  expect_match(hn2, 'data-note=""')
  expect_match(hn2, 'data-id="rh_d2"')
})

test_that("v2 ventilation E4 : modales orphelines (consultation, confirmation)", {
  env <- tbb_v2_charger()
  orph <- tibble::tibble(
    id_depense = c("d1", "d2"),
    id_ventilation = c("r1", "rx"),
    notes = c(NA, "n"),
    raison = c("dépense non retrouvée", "rubrique inconnue (supprimée ?)"))
  cfg <- tibble::tibble(
    id_ventilation = "r1", rubrique = "Rub 1",
    groupe = "g", previsionnel = 1, notes = NA)
  h <- paste(as.character(env$modale_orphelines_ui(orph, cfg)),
             collapse = " ")
  expect_match(h, "dépense non retrouvée")
  expect_match(h, "rubrique inconnue")
  expect_match(h, "Rub 1")            # rubrique retrouvée pour r1
  expect_match(h, "NE SONT PAS")      # rappel : les orphelines sont conservées

  hc <- paste(as.character(env$modale_confirmation_orphelines_ui(3)),
              collapse = " ")
  expect_match(hc, "3")
  expect_match(hc, "vent_orph_confirmer")
})

test_that("v2 ventilation E4 : alerte_orphelines_ui — compte et boutons", {
  env <- tbb_v2_charger()
  expect_null(env$alerte_orphelines_ui(NULL))
  expect_null(env$alerte_orphelines_ui(
    tibble::tibble(id_depense = character(), id_ventilation = character(),
                   notes = character(), raison = character())))
  orph <- tibble::tibble(
    id_depense = c("d1", "d2"), id_ventilation = c("r1", NA),
    notes = c(NA, NA), raison = c("x", "y"))
  h <- paste(as.character(env$alerte_orphelines_ui(orph)), collapse = " ")
  expect_match(h, "2 affectations orphelines")
  expect_match(h, "vent_orph_voir")
  expect_match(h, "vent_orph_tout_supprimer")
  # une seule orpheline : formulation singulière
  h1 <- paste(as.character(env$alerte_orphelines_ui(orph[1, ])),
              collapse = " ")
  expect_match(h1, "1 affectation orpheline")
})

test_that("v2 ventilation E4 : creer_cellule_actions_config — boutons par ligne", {
  env <- tbb_v2_charger()
  tbl <- tibble::tibble(Identifiant = c("r1", NA, "r3"))
  f <- env$creer_cellule_actions_config(tbl)
  expect_true(is.function(f))
  # deux boutons : Modifier (input vent_cfg_modifier_ligne) et Supprimer
  # (input vent_cfg_supprimer_ligne) — indice de ligne embarqué, priorité
  # « event », PAS de href (piège reactR/React)
  h <- paste(as.character(f("", 2)), collapse = " ")
  expect_match(h, "vent_cfg_modifier_ligne")
  expect_match(h, "vent_cfg_supprimer_ligne")
  expect_match(h, ", 2, {priority:", fixed = TRUE)
  expect_match(h, "fa-pen|pen")
  expect_match(h, "fa-trash|trash")
  expect_false(grepl("href", h, fixed = TRUE))
  # chaque ligne a ses propres indices (capture fixe de tbl — pas de
  # boucle) : la ligne 1 envoie 1, la ligne 3 envoie 3 (apostrophes
  # échappées en &#39; par htmltools — d'où fixed = TRUE sur l'indice)
  expect_match(paste(as.character(f("", 1)), collapse = " "),
               ", 1, {priority:", fixed = TRUE)
  expect_match(paste(as.character(f("", 3)), collapse = " "),
               ", 3, {priority:", fixed = TRUE)
})

test_that("v2 ventilation E4 : pages — outputs attendus", {
  env <- tbb_v2_charger()
  p1 <- paste(as.character(env$page_vent_config()), collapse = " ")
  expect_match(p1, "vent_cfg_table")
  expect_match(p1, "vent_cfg_ajouter")
  expect_match(p1, "vent_config_alertes")
  # décision du 26/12/2026 : sélection par cases supprimée — modification
  # et suppression PAR LIGNE (colonne Action de la table) ; le compteur de
  # sélection et les boutons « Modifier » / « Supprimer la sélection »
  # globaux ont disparu.
  expect_false(grepl("vent_cfg_modifier", p1, fixed = TRUE))
  expect_false(grepl("vent_cfg_supprimer", p1, fixed = TRUE))
  expect_false(grepl("vent_cfg_compteur", p1, fixed = TRUE))
  # encadré de rappel de sauvegarde (décision du 26/12/2026 — boutons
  # XLSX / ODS ; ids suffixés « cfg » — une instance par page)
  expect_match(p1, "vent_sauvegarde_cfg")

  p2 <- paste(as.character(env$page_vent_affectation()), collapse = " ")
  expect_match(p2, "vent_affectation_filtres")
  expect_match(p2, "vent_affectation_table")
  # révision du 26/12/2026 : l'affectation PAR LOT (sélection par cases
  # + « Appliquer/Vider la sélection ») est supprimée — remplacée par
  # l'édition en place des cellules (script délégué du <head>)
  expect_false(grepl("vent_lot_rubrique", p2, fixed = TRUE))
  expect_false(grepl("vent_lot_appliquer", p2, fixed = TRUE))
  expect_false(grepl("vent_lot_vidier", p2, fixed = TRUE))
  expect_false(grepl("vent_lot_compteur", p2, fixed = TRUE))
  expect_match(p2, "vent_orphelines_alerte")
  # révision du 26/12/2026 : l'info « budget non ventilé » +
  # sur-ventilation est DE RETOUR sur la page « Rubriques (configuration) »
  # (output$vent_aff_budget_alerte supprimé) ; en revanche l'encadré de
  # sauvegarde est aussi sur cette page (ids suffixés « aff »), EN DÉBUT
  # D'ONGLET (décision utilisateur du 26/12/2026).
  expect_false(grepl("vent_aff_budget_alerte", p2, fixed = TRUE))
  expect_match(p2, "vent_sauvegarde_aff")

  p3 <- paste(as.character(env$page_vent_conso()), collapse = " ")
  expect_match(p3, "vent_conso_plot_zone")
  # S21 (décision utilisateur du 26/12/2026) : l'ancienne table unique
  # (dans la tuile du graphe) est remplacée par DEUX tuiles de tableaux ;
  # la note d'information au-dessus du graphe est supprimée.
  expect_match(p3, "tuile_conso_budget_vent")
  expect_match(p3, "tuile_conso_annuelle_vent")
  expect_false(grepl("vent_conso_table", p3, fixed = TRUE))
  expect_false(grepl("note-explicative", p3, fixed = TRUE))
})

# --- E4 étape 3 : intégration serveur (testServer) -----------------------
#
# Pattern : échauffement `session$flushReact()` (course « init » des
# observeEvent — piège AGENTS.md), puis setInputs. L'état (rv_vent) est
# accessible directement dans le test (testServer évalue dans un clone de
# l'environnement du serveur — les reactiveValues sont partagées).
# Lecture des outputs : option shiny.allowoutputreads (cf. test-v2-donnees.R).

lit_output_vent <- function(output, nom) {
  old <- getOption("shiny.allowoutputreads")
  options(shiny.allowoutputreads = TRUE)
  on.exit(options(shiny.allowoutputreads = old), add = TRUE)
  tryCatch(output[[nom]]$html, error = function(e) NULL)
}

fil_exemple <- function(f) {
  data.frame(
    name = basename(f), size = file.info(f)$size,
    type = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
    datapath = f, stringsAsFactors = FALSE)
}

fil_vent_princesse <- function() {
  f <- file.path(d_exemples(), "ventilation_budgetaire_PRINCESSE.xlsx")
  skip_if_not(file.exists(f), "jeu d'exemple PRINCESSE absent")
  fil_exemple(f)
}

test_that("v2 serveur E4 : le fichier importé initialise l'état", {
  env <- tbb_v2_charger()
  shiny::testServer(env$server, {
    session$flushReact()   # échauffement (course « init »)
    session$setInputs(ventilation_ajouter = fil_vent_princesse())
    session$flushReact()

    # état initialisé depuis le fichier (8 rubriques, 32 affectations)
    expect_equal(nrow(rv_vent$config), 8)
    expect_equal(nrow(rv_vent$affectations), 32)
    expect_false(rv_vent$saisie_locale)

    # smoke test : la table des rubriques se rend (reactableOutput — avec
    # la colonne Action : boutons modifier/supprimer PAR LIGNE, décision
    # du 26/12/2026) sans sélection de lignes.
    w <- local({
      old <- getOption("shiny.allowoutputreads")
      options(shiny.allowoutputreads = TRUE)
      on.exit(options(shiny.allowoutputreads = old), add = TRUE)
      tryCatch(output[["vent_cfg_table"]], error = function(e) NULL)
    })
    expect_false(is.null(w))
  })
})

test_that("v2 serveur E4 : ajout de rubrique — validation bloquante puis succès", {
  env <- tbb_v2_charger()
  shiny::testServer(env$server, {
    session$flushReact()
    session$setInputs(ventilation_ajouter = fil_vent_princesse())
    session$flushReact()
    n0 <- nrow(rv_vent$config)

    # identifiant déjà existant (« informatique ») → BLOQUANT : l'état ne
    # change pas (la modale reste ouverte côté client)
    session$setInputs(
      vent_cfg_id = "informatique",
      vent_cfg_rubrique = "Doublon",
      vent_cfg_groupe = "",
      vent_cfg_previsionnel = 100,
      vent_cfg_notes = "",
      vent_cfg_sauver = 1)
    session$flushReact()
    expect_equal(nrow(rv_vent$config), n0)
    expect_false(rv_vent$saisie_locale)

    # identifiant unique → AJOUT (+ saisie locale)
    session$setInputs(
      vent_cfg_id = "rub_new",
      vent_cfg_rubrique = "Nouvelle rubrique",
      vent_cfg_sauver = 2)
    session$flushReact()
    expect_equal(nrow(rv_vent$config), n0 + 1)
    expect_true(rv_vent$saisie_locale)
    expect_true("rub_new" %in% rv_vent$config$id_ventilation)

    # édition PAR INDICE (rv_cfg_edition$index — la modale a été ouverte
    # sur la ligne 2 de l'état) : remplacement, pas d'ajout
    rv_cfg_edition$index <- 2
    session$setInputs(
      vent_cfg_id = "rub_edit",
      vent_cfg_rubrique = "Éditée",
      vent_cfg_sauver = 3)
    session$flushReact()
    expect_equal(nrow(rv_vent$config), n0 + 1)
    expect_equal(rv_vent$config$rubrique[2], "Éditée")
    expect_equal(rv_vent$config$id_ventilation[2], "rub_edit")
    expect_null(rv_cfg_edition$index)
  })
})

test_that("v2 serveur E4 : prévisionnel — virgule acceptée, saisie invalide bloquante (26/12/2026)", {
  env <- tbb_v2_charger()
  shiny::testServer(env$server, {
    session$flushReact()
    session$setInputs(ventilation_ajouter = fil_vent_princesse())
    session$flushReact()
    n0 <- nrow(rv_vent$config)
    prev_de <- function(id)
      rv_vent$config$previsionnel[
        trimws(as.character(rv_vent$config$id_ventilation)) == id]

    # virgule décimale : « 150,50 » -> 150.5 dans l'état
    session$setInputs(
      vent_cfg_id = "rub_prev",
      vent_cfg_rubrique = "Rub prévisionnel",
      vent_cfg_previsionnel = "150,50",
      vent_cfg_sauver = 1)
    session$flushReact()
    expect_equal(nrow(rv_vent$config), n0 + 1)
    expect_equal(prev_de("rub_prev"), 150.5)

    # point décimal : « 200.25 » -> 200.25
    session$setInputs(
      vent_cfg_id = "rub_prev2",
      vent_cfg_rubrique = "Rub 2",
      vent_cfg_previsionnel = "200.25",
      vent_cfg_sauver = 2)
    session$flushReact()
    expect_equal(prev_de("rub_prev2"), 200.25)

    # séparateur de milliers : « 1 234,56 » -> 1234.56
    session$setInputs(
      vent_cfg_id = "rub_prev3",
      vent_cfg_rubrique = "Rub 3",
      vent_cfg_previsionnel = "1 234,56",
      vent_cfg_sauver = 3)
    session$flushReact()
    expect_equal(prev_de("rub_prev3"), 1234.56)

    # champ vide -> NA (colonne optionnelle)
    session$setInputs(
      vent_cfg_id = "rub_prev4",
      vent_cfg_rubrique = "Rub 4",
      vent_cfg_previsionnel = "",
      vent_cfg_sauver = 4)
    session$flushReact()
    expect_true(is.na(prev_de("rub_prev4")))

    # saisie invalide -> BLOQUANT : l'état ne change pas (la modale
    # reste ouverte côté client, notification d'erreur)
    n1 <- nrow(rv_vent$config)
    session$setInputs(
      vent_cfg_id = "rub_prev5",
      vent_cfg_rubrique = "Rub 5",
      vent_cfg_previsionnel = "abc",
      vent_cfg_sauver = 5)
    session$flushReact()
    expect_equal(nrow(rv_vent$config), n1)
    expect_false("rub_prev5" %in%
                   trimws(as.character(rv_vent$config$id_ventilation)))
  })
})

test_that("v2 serveur E4 : renommage d'un identifiant — propagation aux affectations (26/12/2026)", {
  env <- tbb_v2_charger()
  shiny::testServer(env$server, {
    session$flushReact()
    session$setInputs(ventilation_ajouter = fil_vent_princesse())
    session$flushReact()

    # ligne 1 (PRINCESSE) : id + affectations pointant dessus
    id_avant <- trimws(as.character(rv_vent$config$id_ventilation[1]))
    idx_aff <- which(rv_vent$affectations$id_ventilation == id_avant)
    skip_if(length(idx_aff) == 0, "ligne 1 sans affectation (jeu PRINCESSE)")
    notes_avant <- rv_vent$affectations$notes[idx_aff]

    # modification PAR LIGNE du bouton de la table → édition de la ligne 1
    session$setInputs(vent_cfg_modifier_ligne = 1)
    session$flushReact()
    expect_equal(rv_cfg_edition$index, 1)
    session$setInputs(
      vent_cfg_id = paste0(id_avant, "_v2"),
      vent_cfg_rubrique = "Renommée",
      vent_cfg_sauver = 1)
    session$flushReact()

    # configuration : même ligne, nouvel identifiant
    expect_equal(nrow(rv_vent$config), 8)
    expect_equal(trimws(as.character(rv_vent$config$id_ventilation[1])),
                 paste0(id_avant, "_v2"))
    # affectations PROPAGÉES : nouvel id, notes conservées, aucune
    # orpheline créée par le renommage (décision du 26/12/2026)
    expect_equal(rv_vent$affectations$id_ventilation[idx_aff],
                 rep(paste0(id_avant, "_v2"), length(idx_aff)))
    expect_equal(rv_vent$affectations$notes[idx_aff], notes_avant)
    expect_false(any(rv_vent$affectations$id_ventilation == id_avant,
                     na.rm = TRUE))
    expect_true(rv_vent$saisie_locale)
  })
})

test_that("v2 serveur E4 : info « budget non ventilé » de retour sur la page Rubriques (révision 26/12/2026)", {
  env <- tbb_v2_charger()
  shiny::testServer(env$server, {
    session$flushReact()
    f_meta <- file.path(d_exemples(), "metadonnees_PRINCESSE.xlsx")
    skip_if_not(file.exists(f_meta), "jeu d'exemple PRINCESSE absent")
    session$setInputs(
      metas_ajouter = fil_exemple(f_meta),
      ventilation_ajouter = fil_vent_princesse())
    session$flushReact()

    # page « Rubriques (configuration) » : le montant non ventilé s'y
    # affiche DE NOUVEAU (révision du 26/12/2026 — c'est ici que les
    # rubriques et leurs prévisionnels sont définis), avec l'explicatif
    # en AIDE CONTEXTUELLE (budget total HORS frais de gestion moins la
    # somme des prévisionnels — décision du 26/12/2026).
    cfg_alertes <- lit_output_vent(output, "vent_config_alertes")
    expect_match(cfg_alertes, "Budget prévisionnel non ventilé")
    expect_match(cfg_alertes, "hors frais de gestion")
    # l'output déplacé sur la page Affectation n'existe PLUS
    expect_null(lit_output_vent(output, "vent_aff_budget_alerte"))
  })
})

test_that("v2 serveur E4 : rechargement du fichier — confirmation avant écrasement (26/12/2026)", {
  env <- tbb_v2_charger()
  shiny::testServer(env$server, {
    session$flushReact()
    session$setInputs(ventilation_ajouter = fil_vent_princesse())
    session$flushReact()
    # (le chargement initial ci-dessus passe PAR le hook avant_ajout :
    # sans saisie locale, chargement DIRECT — hook = TRUE)

    # saisie locale simulée (orpheline + drapeau — comme après une
    # affectation individuelle ou une application par lot)
    rv_vent$affectations <- env$affectations_maj(
      rv_vent$affectations, "map_suppime", "stages")
    rv_vent$saisie_locale <- TRUE
    session$flushReact()
    n_fich0 <- length(chips_vent$rv$fichiers)

    # --- rechargement avec saisie locale : ajout DIFFÉRÉ ---------------
    # (le fileInput est « remis à neuf » par NULL — comme le nonce côté
    # navigateur — pour que le second ajout déclenche l'observateur)
    session$setInputs(ventilation_ajouter = NULL)
    session$setInputs(ventilation_ajouter = fil_vent_princesse())
    session$flushReact()
    # le hook a ouvert la confirmation : fichier en attente, puce et
    # état INTACTS (rien n'est écrasé avant décision)
    expect_false(is.null(rv_vent$pending_ecrasement))
    expect_equal(length(chips_vent$rv$fichiers), n_fich0)
    expect_true("map_suppime" %in% rv_vent$affectations$id_depense)

    # --- ANNULER : rien n'est écrasé, fileInput remis à neuf -----------
    nonce0 <- chips_vent$rv$nonce
    session$setInputs(vent_ecraser_annuler = 1)
    session$flushReact()
    expect_null(rv_vent$pending_ecrasement)
    expect_equal(length(chips_vent$rv$fichiers), n_fich0)
    expect_true("map_suppime" %in% rv_vent$affectations$id_depense)
    expect_equal(chips_vent$rv$nonce, nonce0 + 1L)

    # --- CONFIRMER : l'état est ré-initialisé depuis le fichier --------
    session$setInputs(ventilation_ajouter = NULL)
    session$setInputs(ventilation_ajouter = fil_vent_princesse())
    session$flushReact()
    expect_false(is.null(rv_vent$pending_ecrasement))
    session$setInputs(vent_ecraser_confirmer = 1)
    session$flushReact()
    expect_null(rv_vent$pending_ecrasement)
    expect_equal(length(chips_vent$rv$fichiers), n_fich0)  # remplacement
    # l'orpheline locale a DISPARU, l'état revient au fichier, drapeau
    # remis à FALSE (l'observateur de cycle de vie ré-initialise rv_vent)
    expect_false("map_suppime" %in% rv_vent$affectations$id_depense)
    expect_equal(nrow(rv_vent$config), 8)
    expect_equal(nrow(rv_vent$affectations), 32)
    expect_false(rv_vent$saisie_locale)
  })
})

test_that("v2 serveur E4 : encadré de sauvegarde — affichage selon l'état (26/12/2026)", {
  env <- tbb_v2_charger()
  shiny::testServer(env$server, {
    session$flushReact()
    # état vide : pas d'encadré (rien à sauvegarder)
    expect_null(lit_output_vent(output, "vent_sauvegarde_cfg"))
    expect_null(lit_output_vent(output, "vent_sauvegarde_aff"))

    session$setInputs(ventilation_ajouter = fil_vent_princesse())
    session$flushReact()
    # ventilation constituée : encadré sur les DEUX pages, ids distincts
    h_cfg <- lit_output_vent(output, "vent_sauvegarde_cfg")
    h_aff <- lit_output_vent(output, "vent_sauvegarde_aff")
    expect_match(h_cfg, "vent_dl_xlsx_cfg")
    expect_match(h_cfg, "vent_dl_ods_cfg")
    expect_match(h_aff, "vent_dl_xlsx_aff")
    expect_match(h_aff, "vent_dl_ods_aff")
    # pas de saisie locale en cours → style info
    expect_match(h_cfg, "alert-info")

    # saisie locale → style warning + texte adapté
    rv_vent$saisie_locale <- TRUE
    session$flushReact()
    h_loc <- lit_output_vent(output, "vent_sauvegarde_cfg")
    expect_match(h_loc, "alert-warning")
    expect_match(h_loc, "en MÉMOIRE")
  })
})

test_that("v2 serveur E4 : suppression PAR LIGNE avec confirmation (26/12/2026)", {
  env <- tbb_v2_charger()
  shiny::testServer(env$server, {
    session$flushReact()
    session$setInputs(ventilation_ajouter = fil_vent_princesse())
    session$flushReact()
    n0 <- nrow(rv_vent$config)
    aff0 <- nrow(rv_vent$affectations)

    # ligne choisie : celle qui a le PLUS d'affectations (test parlant)
    ids <- trimws(as.character(rv_vent$config$id_ventilation))
    n_aff <- vapply(ids, function(i)
      sum(!is.na(rv_vent$affectations$id_ventilation) &
            rv_vent$affectations$id_ventilation == i, na.rm = TRUE),
      integer(1))
    skip_if(max(n_aff) == 0, "aucune affectation dans le jeu PRINCESSE")
    idx_row <- unname(which.max(n_aff))
    id_row <- ids[idx_row]
    idx_aff <- which(rv_vent$affectations$id_ventilation == id_row)
    notes_avant <- rv_vent$affectations$notes[idx_aff]

    # clic « Supprimer » sur la ligne : la modale de CONFIRMATION
    # s'ouvre, l'état ne change PAS (indice en attente)
    session$setInputs(vent_cfg_supprimer_ligne = idx_row)
    session$flushReact()
    expect_equal(nrow(rv_vent$config), n0)
    expect_equal(rv_cfg_edition$index_suppression, idx_row)

    # indice invalide : rien ne se passe
    session$setInputs(vent_cfg_supprimer_ligne = 999L)
    session$flushReact()
    expect_equal(nrow(rv_vent$config), n0)

    # confirmation → suppression + les affectations pointant sur la
    # rubrique deviennent « non ventilées » (id vidé, NOTES CONSERVÉES,
    # lignes conservées — décision du 26/12/2026)
    session$setInputs(vent_cfg_supp_confirmer = 1)
    session$flushReact()
    expect_equal(nrow(rv_vent$config), n0 - 1)
    expect_true(rv_vent$saisie_locale)
    expect_null(rv_cfg_edition$index_suppression)
    expect_false(id_row %in% rv_vent$config$id_ventilation)
    expect_equal(nrow(rv_vent$affectations), aff0)   # lignes conservées
    expect_false(any(rv_vent$affectations$id_ventilation == id_row,
                     na.rm = TRUE))                  # id vidé
    expect_equal(rv_vent$affectations$notes[idx_aff], notes_avant)

    # confirmation sans suppression en attente : sans effet
    session$setInputs(vent_cfg_supp_confirmer = 2)
    session$flushReact()
    expect_equal(nrow(rv_vent$config), n0 - 1)
  })
})

test_that("v2 serveur E4 : modification PAR LIGNE ouvre l'édition (26/12/2026)", {
  env <- tbb_v2_charger()
  shiny::testServer(env$server, {
    session$flushReact()
    session$setInputs(ventilation_ajouter = fil_vent_princesse())
    session$flushReact()

    # clic « Modifier » sur la ligne 3 : rv_cfg_edition$index = 3
    # (la modale est ouverte côté client — en test, seul l'état compte)
    session$setInputs(vent_cfg_modifier_ligne = 3)
    session$flushReact()
    expect_equal(rv_cfg_edition$index, 3)

    # indice invalide : pas d'édition
    session$setInputs(vent_cfg_modifier_ligne = 0)
    session$flushReact()
    expect_equal(rv_cfg_edition$index, 3)
  })
})

test_that("v2 serveur E4 : édition en place des cellules (ventilation + note)", {
  env <- tbb_v2_charger()
  shiny::testServer(env$server, {
    session$flushReact()
    f_meta <- file.path(d_exemples(), "metadonnees_PRINCESSE.xlsx")
    f_map  <- file.path(d_exemples(),
                        "depenses_MAP_PRINCESSE_septembre_2025.xlsx")
    skip_if_not(file.exists(f_meta), "jeu d'exemple PRINCESSE absent")
    skip_if_not(file.exists(f_map), "fichier MAP PRINCESSE absent")

    session$setInputs(
      metas_ajouter = fil_exemple(f_meta),
      map_ajouter = fil_exemple(f_map),
      ventilation_ajouter = fil_vent_princesse())
    session$flushReact()

    # table d'affectation : les dépenses MAP sont listées ; filtres
    # révisés du 26/12/2026 (CFI / eOTP / Source — plus de rubrique)
    ids <- tbl_aff_filtree()$id_depense
    expect_gt(length(ids), 2)
    filtres <- lit_output_vent(output, "vent_affectation_filtres")
    expect_match(filtres, "filtre_aff_annee")
    expect_match(filtres, "filtre_aff_cfi")
    expect_match(filtres, "filtre_aff_source")
    expect_false(grepl("filtre_aff_rubrique", filtres, fixed = TRUE))

    # filtre SOURCE : uniquement les MAP (préfixe d'id)
    session$setInputs(filtre_aff_source = "MAP")
    session$flushReact()
    expect_true(all(grepl("^map_", tbl_aff_filtree()$id_depense)))
    session$setInputs(filtre_aff_source = "__tous__")
    session$flushReact()

    # filtre CFI : restriction par ids (ids_cfi_eotp — table
    # intermédiaire) ; seules les dépenses ayant un compte avec ce CFI
    cfi_1 <- unique(tbl_inter()$cfi)[1]
    session$setInputs(filtre_aff_cfi = cfi_1)
    session$flushReact()
    t1 <- tbl_aff_filtree()
    expect_gt(nrow(t1), 0)
    expect_true(all(t1$id_depense %in%
                      tbl_inter()$id[tbl_inter()$cfi == cfi_1]))
    session$setInputs(filtre_aff_cfi = "__tous__")
    session$flushReact()

    # cellule « Ventilation » : le select client envoie {id, valeur} —
    # la rubrique est enregistrée (même socle que l'ancienne modale :
    # affectations_maj, état clée par id_depense)
    session$setInputs(vent_cellule_affectation =
                        list(id = ids[1], valeur = "stages"))
    session$flushReact()
    aff <- rv_vent$affectations
    expect_equal(aff$id_ventilation[match(ids[1], aff$id_depense)], "stages")
    expect_true(rv_vent$saisie_locale)

    # « — Non ventilée » (valeur '') retire l'affectation
    session$setInputs(vent_cellule_affectation =
                        list(id = ids[1], valeur = ""))
    session$flushReact()
    aff <- rv_vent$affectations
    expect_true(is.na(aff$id_ventilation[match(ids[1], aff$id_depense)]))

    # cellule « Note » : le textarea client envoie {id, note} — la note
    # libre est enregistrée (les affectations de rubrique ne la
    # touchent jamais, et réciproquement)
    session$setInputs(vent_cellule_note =
                        list(id = ids[2], note = "note en place"))
    session$flushReact()
    aff <- rv_vent$affectations
    expect_equal(aff$notes[match(ids[2], aff$id_depense)], "note en place")

    # note vidée -> NA
    session$setInputs(vent_cellule_note = list(id = ids[2], note = ""))
    session$flushReact()
    aff <- rv_vent$affectations
    expect_true(is.na(aff$notes[match(ids[2], aff$id_depense)]))

    # rubrique INCONNUE (état périmé entre le rendu et le clic) : garde
    # — l'état n'est PAS modifié
    avant <- rv_vent$affectations$id_ventilation[
      match(ids[3], rv_vent$affectations$id_depense)]
    session$setInputs(vent_cellule_affectation =
                        list(id = ids[3], valeur = "rubrique_supprimee"))
    session$flushReact()
    apres <- rv_vent$affectations$id_ventilation[
      match(ids[3], rv_vent$affectations$id_depense)]
    expect_identical(avant, apres)
  })
})

test_that("v2 serveur E4 : orphelines — bannière puis « Tout supprimer »", {
  env <- tbb_v2_charger()
  shiny::testServer(env$server, {
    session$flushReact()
    f_meta <- file.path(d_exemples(), "metadonnees_PRINCESSE.xlsx")
    f_map  <- file.path(d_exemples(),
                        "depenses_MAP_PRINCESSE_septembre_2025.xlsx")
    skip_if_not(file.exists(f_meta), "jeu d'exemple PRINCESSE absent")
    skip_if_not(file.exists(f_map), "fichier MAP PRINCESSE absent")

    session$setInputs(
      metas_ajouter = fil_exemple(f_meta),
      map_ajouter = fil_exemple(f_map),
      ventilation_ajouter = fil_vent_princesse())
    session$flushReact()

    # aucune orpheline dans l'état initial (toutes les affectations du
    # fichier pointent vers des dépenses et des rubriques existantes)
    expect_null(orph_aff())
    expect_null(lit_output_vent(output, "vent_orphelines_alerte"))

    # simulation d'une dépense non retrouvée (cas A — le fichier de
    # dépenses a changé depuis l'import) : affectation vers un id inconnu
    rv_vent$affectations <- env$affectations_maj(
      rv_vent$affectations, "map_suppime", "informatique")
    session$flushReact()
    orph <- orph_aff()
    expect_equal(nrow(orph), 1)
    expect_match(orph$raison[1], "dépense non retrouvée")
    bann <- lit_output_vent(output, "vent_orphelines_alerte")
    expect_match(bann, "1 affectation orpheline")
    expect_match(bann, "vent_orph_voir")
    expect_match(bann, "vent_orph_tout_supprimer")

    # « Tout supprimer » → confirmation → suppression UNIQUEMENT de
    # l'orpheline (les 32 affectations du fichier sont conservées)
    session$setInputs(vent_orph_tout_supprimer = 1)
    session$flushReact()
    session$setInputs(vent_orph_confirmer = 1)
    session$flushReact()
    aff <- rv_vent$affectations
    expect_equal(nrow(aff), 32)
    expect_false("map_suppime" %in% aff$id_depense)
    expect_null(orph_aff())
    expect_null(lit_output_vent(output, "vent_orphelines_alerte"))
  })
})

test_that("v2 serveur E4 : affectation (édition en place) et consommation", {
  env <- tbb_v2_charger()
  shiny::testServer(env$server, {
    session$flushReact()
    f_meta <- file.path(d_exemples(), "metadonnees_PRINCESSE.xlsx")
    f_map  <- file.path(d_exemples(),
                        "depenses_MAP_PRINCESSE_septembre_2025.xlsx")
    skip_if_not(file.exists(f_meta), "jeu d'exemple PRINCESSE absent")
    skip_if_not(file.exists(f_map), "fichier MAP PRINCESSE absent")

    session$setInputs(
      metas_ajouter = fil_exemple(f_meta),
      map_ajouter = fil_exemple(f_map),
      ventilation_ajouter = fil_vent_princesse())
    session$flushReact()

    # --- affectation en place : cellule « Ventilation » → rubrique +
    # note libre (l'ancienne modale individuelle a été supprimée le
    # 26/12/2026 — cf. test « édition en place des cellules »)
    id_cible <- tbl_aff_filtree()$id_depense[1]
    session$setInputs(vent_cellule_affectation =
                        list(id = id_cible, valeur = "conf"))
    session$setInputs(vent_cellule_note =
                        list(id = id_cible, note = "note individuelle"))
    session$flushReact()
    aff <- rv_vent$affectations
    expect_equal(aff$id_ventilation[match(id_cible, aff$id_depense)], "conf")
    expect_equal(aff$notes[match(id_cible, aff$id_depense)],
                 "note individuelle")
    expect_true(rv_vent$saisie_locale)

    # --- consommation par rubrique : agrégat + DEUX tuiles de tableaux
    # (S21) + zone graphe
    conso <- conso_vent()
    expect_false(is.null(conso))
    expect_gt(nrow(conso), 0)
    tuile_budget <- lit_output_vent(output, "tuile_conso_budget_vent")
    expect_match(tuile_budget, "Consommation du budget")
    expect_match(tuile_budget, "Matériel informatique")   # rubrique « informatique »
    tuile_annuelle <- lit_output_vent(output, "tuile_conso_annuelle_vent")
    expect_match(tuile_annuelle, "Consommation annuelle")
    expect_match(tuile_annuelle, "Matériel informatique")
    zone <- lit_output_vent(output, "vent_conso_plot_zone")
    expect_match(zone, "vent_conso_plot")
  })
})

# --- E4 étape 4 : export du fichier + statut sidebar -------------------
#
# Les fonctions pures (construire_export_ventilation, ecrire_ventilation,
# nom_export_ventilation) sont testées plus haut ; ces tests couvrent le
# BRANCHEMENT : downloadHandler (déclenché par la lecture de l'output dans
# testServer — filename() + content() s'exécutent, fichier généré dans le
# tempdir de la session) et statut de la puce sidebar.

test_that("v2 ventilation E4 : encadré de sauvegarde — pages + boutons XLSX/ODS (26/12/2026)", {
  env <- tbb_v2_charger()
  p <- paste(as.character(env$page_vent_affectation()), collapse = " ")
  expect_match(p, "vent_sauvegarde_aff")
  # PAS de CSV : le contrat du fichier impose DEUX feuilles
  expect_false(grepl("_csv", p, fixed = TRUE))
  # l'ancienne barre d'export (select de format + bouton unique) a
  # disparu — remplacée par l'encadré (décision du 26/12/2026)
  expect_false(grepl("vent_export_format", p, fixed = TRUE))
  expect_false(grepl("export_ventilation", p, fixed = TRUE))
  p1 <- paste(as.character(env$page_vent_config()), collapse = " ")
  expect_match(p1, "vent_sauvegarde_cfg")
  # fonction pure : les DEUX boutons de téléchargement, ids suffixés
  h <- paste(as.character(env$encadre_sauvegarde_ventilation_ui("cfg")),
             collapse = " ")
  expect_match(h, "vent_dl_xlsx_cfg")
  expect_match(h, "vent_dl_ods_cfg")
  expect_match(h, "Sauvegarde de la ventilation")
  # saisie locale en cours → style warning + texte adapté
  h_loc <- paste(as.character(env$encadre_sauvegarde_ventilation_ui(
    "aff", locale = TRUE)), collapse = " ")
  expect_match(h_loc, "alert-warning")
  expect_match(h_loc, "vent_dl_xlsx_aff")
  expect_match(h_loc, "en MÉMOIRE")
})

test_that("v2 serveur E4 : export Excel — état en mémoire, orphelines, nomenclature v1", {
  env <- tbb_v2_charger()
  shiny::testServer(env$server, {
    session$flushReact()
    f_meta <- file.path(d_exemples(), "metadonnees_PRINCESSE.xlsx")
    f_vent <- file.path(d_exemples(), "ventilation_budgetaire_PRINCESSE.xlsx")
    skip_if_not(file.exists(f_meta), "jeu d'exemple PRINCESSE absent")
    skip_if_not(file.exists(f_vent), "fichier ventilation PRINCESSE absent")

    session$setInputs(metas_ajouter = fil_exemple(f_meta),
                      ventilation_ajouter = fil_exemple(f_vent))
    session$flushReact()
    # saisie locale : une orpheline (dépense non retrouvée — cas A,
    # E4.5) — CONSERVÉE dans l'export
    rv_vent$affectations <- env$affectations_maj(
      rv_vent$affectations, "map_suppime", "stages")
    session$flushReact()

    # lecture de l'output : déclenche filename() + content() du
    # downloadHandler (fichier généré dans le tempdir de la session).
    # Instance « aff » (page d'affectation) — « cfg » et « aff » partagent
    # le MÊME contenu (l'état en mémoire rv_vent).
    old <- getOption("shiny.allowoutputreads")
    options(shiny.allowoutputreads = TRUE)
    p <- output[["vent_dl_xlsx_aff"]]
    options(shiny.allowoutputreads = old)

    # nomenclature v1 : ventilation_budgetaire_<slug>.<ext> — nom du
    # projet déduit des métadonnées (pas de date)
    expect_match(basename(p), "^ventilation_budgetaire_.+\\.xlsx$")
    expect_true(file.exists(p))
    # les DEUX feuilles du contrat ; la saisie locale (orpheline) figure
    # dans la feuille ventilation
    cfg <- readxl::read_excel(p, sheet = "configuration")
    vent <- readxl::read_excel(p, sheet = "ventilation")
    expect_equal(nrow(cfg), 8)
    expect_equal(nrow(vent), 33)   # 32 du fichier + 1 orpheline locale
    expect_true("map_suppime" %in% vent$id_depense)
  })
})

test_that("v2 serveur E4 : export ODS — bouton dédié (encadré de sauvegarde)", {
  env <- tbb_v2_charger()
  shiny::testServer(env$server, {
    session$flushReact()
    f_vent <- file.path(d_exemples(), "ventilation_budgetaire_PRINCESSE.xlsx")
    skip_if_not(file.exists(f_vent), "fichier ventilation PRINCESSE absent")
    session$setInputs(ventilation_ajouter = fil_exemple(f_vent))
    session$flushReact()

    # le format ne passe plus par un select : bouton ODS dédié de
    # l'encadré (décision du 26/12/2026)
    old <- getOption("shiny.allowoutputreads")
    options(shiny.allowoutputreads = TRUE)
    p <- output[["vent_dl_ods_aff"]]
    options(shiny.allowoutputreads = old)

    # sans métadonnées : pas de slug de projet (nomenclature v1)
    expect_match(p, "\\.ods$")
    expect_true(file.exists(p))
    # round-trip : les deux feuilles se relisent par nom
    cfg <- readODS::read_ods(p, sheet = "configuration")
    vent <- readODS::read_ods(p, sheet = "ventilation")
    expect_equal(nrow(cfg), 8)
    expect_equal(nrow(vent), 32)
  })
})

test_that("v2 serveur E4 : statut de la puce ventilation — comptages, saisie, orphelines", {
  env <- tbb_v2_charger()
  shiny::testServer(env$server, {
    session$flushReact()
    f_meta <- file.path(d_exemples(), "metadonnees_PRINCESSE.xlsx")
    f_map  <- file.path(d_exemples(),
                        "depenses_MAP_PRINCESSE_septembre_2025.xlsx")
    f_vent <- file.path(d_exemples(), "ventilation_budgetaire_PRINCESSE.xlsx")
    skip_if_not(file.exists(f_meta), "jeu d'exemple PRINCESSE absent")
    skip_if_not(file.exists(f_map), "fichier MAP PRINCESSE absent")
    skip_if_not(file.exists(f_vent), "fichier ventilation PRINCESSE absent")

    session$setInputs(metas_ajouter = fil_exemple(f_meta),
                      map_ajouter = fil_exemple(f_map),
                      ventilation_ajouter = fil_exemple(f_vent))
    session$flushReact()

    # état initial : comptages du fichier, aucun rappel, aucune orpheline
    st <- lit_output_vent(output, "statut_ventilation")
    expect_match(st, "8 rubrique")
    expect_match(st, "32 affectation")
    expect_false(grepl("Saisie en mémoire", st, fixed = TRUE))
    expect_false(grepl("orpheline", st))

    # saisie locale → rappel d'export + orpheline signalée (cas A : la
    # dépense « map_suppime » n'existe pas dans les dépenses chargées).
    # Le drapeau saisie_locale est posé comme dans les handlers réels.
    rv_vent$affectations <- env$affectations_maj(
      rv_vent$affectations, "map_suppime", "stages")
    rv_vent$saisie_locale <- TRUE
    session$flushReact()
    st <- lit_output_vent(output, "statut_ventilation")
    expect_match(st, "Saisie en mémoire")
    expect_match(st, "1 affectation\\(s\\) orpheline")
  })
})