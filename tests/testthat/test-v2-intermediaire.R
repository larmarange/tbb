# Tests v2 — tableau INTERMÉDIAIRE et agrégats (conception du 26/12/2026,
# PLAN.md S5–S8).
#
# Le tableau intermédiaire (granularité id × année × nature × cfi × eotp,
# avant simplification) est le socle de deux agrégats : le tableau DES DÉPENSES
# (par id) et le tableau AGRÉGÉ par compte (année, nature, cfi, eotp). Le
# tableau dépenses dérivé doit être ÉQUIVALENT au chemin actuel
# assembler_depenses() (« ne casse rien et renvoie la même chose »).
#
# Les fonctions v2 sont obtenues via tbb_v2_charger() (évaluation de
# v2/app_dev.R hors session Shiny). Les tests sur jeux réels sont sautés si
# exemples_donnees/ est absent.

# --- Helpers ---------------------------------------------------------------

test_that("v2 intermédiaire : tiret_si_vide — NA / vide / « - » -> tiret cadratin", {
  env <- tbb_v2_charger()
  t <- "\u2014" # tiret cadratin
  expect_equal(env$tiret_si_vide(c("196R02", NA, "", "-")), c("196R02", t, t, t))
  # détection après trim, mais valeur NON vide rendue telle quelle (sans trim)
  expect_equal(env$tiret_si_vide(" 8144A2 "), " 8144A2 ")
  expect_equal(env$tiret_si_vide("   "), t) # espaces seuls -> tiret
})

test_that("v2 intermédiaire : mode_valeur — plus fréquente ; égalité -> 1re alphabétique", {
  env <- tbb_v2_charger()
  expect_equal(env$mode_valeur(c("Achat", "Autre", "Achat")), "Achat")
  # égalité (1 contre 1) -> première en ordre alphabétique
  expect_equal(env$mode_valeur(c("Investissement", "Fonctionnement")), "Fonctionnement")
  expect_equal(
    env$mode_valeur(c("Fonctionnement", "Investissement", "Fonctionnement")),
    "Fonctionnement")
  # tout NA / vide -> NA
  expect_true(is.na(env$mode_valeur(c(NA_character_, NA))))
  expect_true(is.na(env$mode_valeur(character(0))))
})

test_that("v2 intermédiaire : somme_na — NA si tout NA (auxiliaires non-MAP), sinon somme", {
  env <- tbb_v2_charger()
  expect_equal(env$somme_na(c(100, NA, 50)), 150)
  expect_equal(env$somme_na(c(5)), 5)
  expect_true(is.na(env$somme_na(c(NA_real_, NA))))
})

# --- Jeu MAP synthétique (pluri-exercices + cfi/eotp) ----------------------

# Une commande (cmde_X) étalée sur 2 exercices (2019/2020) + une facture 2020
# avec CFI/eOTP distincts : teste l'éclatement en intermédiaire et le min à la
# dépense. Colonnes requises seules (les optionnelles sont peuplées par
# nettoyer_map).
map_multi <- function() {
  tibble::tibble(
    Exercice = c(2019L, 2020L, 2020L),
    `Nature de dépenses` = c("Achat", "Achat", "Achat"),
    `AE consommés` = c(100, 50, 70),
    `CP consommés` = c(0, 80, 70),
    `Solde réservations` = c(10, 5, 0),
    `Blocage de fond` = c(0, 0, 0),
    `CF - Code` = c("196R02", "196R02", "196CVN"),
    `eOTP : Code` = c("8144A2", "8144A2", "-"),
    `Dépl. : N° déplacement` = c("-", "-", "-"),
    `Cde achat : Num pièce` = c("X", "X", "-"),
    `Fact : Num pièce FI` = c("-", "-", "F1"),
    `Résa : Texte` = c("-", "-", "-")
  )
}

test_that("v2 intermédiaire : granularité (id, année, nature, cfi, eotp) + éclatement pluri-exercices", {
  env <- tbb_v2_charger()
  m <- env$nettoyer_map(map_multi())
  inter <- env$tableau_intermediaire(NULL, NULL, m, NULL)

  # colonnes du contrat intermédiaire
  expect_true(all(c("id", "annee", "nature", "cfi", "eotp", "description",
                    "notes", "reserve", "engage", "paye", "bloque",
                    "ae", "cp", "bf", "sr") %in% names(inter)))
  # ids préfixés map_
  expect_true(all(grepl("^map_", inter$id)))

  # la commande cmde_X (2 exercices) éclate en 2 lignes ; la facture F1 en 1
  cmde <- inter[grepl("cmde_X", inter$id), ]
  expect_equal(nrow(cmde), 2L)
  expect_equal(sort(cmde$annee), c(2019, 2020))
  # cfi/eOTP repris ; eOTP « - » -> tiret cadratin (facture F1)
  expect_true(all(cmde$cfi == "196R02"))
  fac <- inter[grepl("fact_F1", inter$id), ]
  expect_equal(fac$eotp, "\u2014") # « - » -> tiret cadratin
  expect_equal(fac$cfi, "196CVN")

  # à la dépense : min(année) = 2019, sommes conservées (1 seule ligne)
  dep <- env$depenses_depuis_intermediaire(inter, simplifier = FALSE)
  cx <- dep[grepl("cmde_X", dep$id), ]
  expect_equal(nrow(cx), 1L)
  expect_equal(cx$annee, 2019)
  expect_equal(cx$ae, 150)  # 100 + 50
  expect_equal(cx$paye, 80) # 0 + 80
  expect_equal(cx$engage, 70) # round(150 - 80 - 0, 2)
})

test_that("v2 intermédiaire : métadonnées — nature RH « Personnel », cfi = eotp = « — », auxiliaires NA", {
  env <- tbb_v2_charger()
  pers <- tibble::tibble(id = "p1", annee = 2025, description = "RH",
                         reserve = 100, paye = 50, notes = "")
  autr <- tibble::tibble(id = "a1", nature = "Fonct.", annee = 2025,
                         description = "Autre", reserve = 10, engage = 5,
                         paye = 3, bloque = 2, notes = "")
  inter <- env$tableau_intermediaire(pers, autr, NULL, NULL)

  rh <- inter[inter$id == "rh_p1", ]
  expect_equal(rh$nature, "Personnel")
  expect_equal(rh$cfi, "\u2014")
  expect_equal(rh$eotp, "\u2014")
  expect_equal(rh$engage, 0) # RH : engage/bloqué nuls
  expect_equal(rh$bloque, 0)
  expect_true(all(is.na(rh$ae))) # auxiliaires NA (non-MAP)

  dep <- inter[inter$id == "dep_a1", ]
  expect_equal(dep$cfi, "\u2014")
  expect_equal(dep$eotp, "\u2014")
  expect_equal(dep$nature, "Fonct.") # nature native conservée
  expect_true(all(is.na(dep$ae)))
})

test_that("v2 tableau_agrege : granularité (année, nature, cfi, eotp), perd id/description/note", {
  env <- tbb_v2_charger()
  m <- env$nettoyer_map(map_multi())
  inter <- env$tableau_intermediaire(NULL, NULL, m, NULL)
  agr <- env$tableau_agrege(inter)

  expect_true(all(c("annee", "nature", "cfi", "eotp") %in% names(agr)))
  expect_false(any(c("id", "description", "notes") %in% names(agr)))
  # le fixture a 3 combos distincts (2019/196R02/8144A2, 2020/196R02/8144A2,
  # 2020/196CVN/—)
  expect_equal(nrow(agr), 3L)
  # conservation : somme des montants agrégés == somme des montants dépenses
  dep <- env$depenses_depuis_intermediaire(inter, simplifier = FALSE)
  expect_equal(sum(agr$montant), sum(dep$montant), tolerance = 1e-8)
})

# --- Équivalence sur jeux réelles (le gardez-fil « ne casse rien ») --------

# Compare assembler_depenses() (chemin actuel) et
# depenses_depuis_intermediaire() (nouveau chemin) sur un jeu complet.
equiv_jeu <- function(env, fm, fichiers_map) {
  fich <- function(p) list(name = basename(p), datapath = p)
  pers <- suppressWarnings(env$lecture_personnel(fich(fm)))
  autr <- suppressWarnings(env$lecture_autres_depenses(fich(fm)))
  map <- env$fusionner_map(lapply(fichiers_map, function(f)
    env$nettoyer_map(env$lire_map(f))))
  inter <- env$tableau_intermediaire(pers, autr, map, NULL)
  cols_num <- c("annee", "reserve", "engage", "paye", "bloque", "montant",
                "ae", "cp", "bf", "sr")
  for (simplifier in c(FALSE, TRUE)) {
    actuel <- env$assembler_depenses(pers, autr, env$calcul_depenses_map(map),
                                     NULL, FALSE, simplifier)
    nouveau <- env$depenses_depuis_intermediaire(inter, FALSE, simplifier)
    stopifnot(identical(sort(actuel$id), sort(nouveau$id)))
    m <- merge(actuel, nouveau, by = "id", suffixes = c(".a", ".n"))
    for (col in cols_num) {
      if (!isTRUE(all.equal(as.numeric(m[[paste0(col, ".a")]]),
                            as.numeric(m[[paste0(col, ".n")]]),
                            tolerance = 1e-8)))
        return(sprintf("colonne numérique %s (simplifier=%s)", col, simplifier))
    }
    for (col in c("nature", "description", "notes")) {
      if (!identical(as.character(m[[paste0(col, ".a")]]),
                     as.character(m[[paste0(col, ".n")]])))
        return(sprintf("colonne texte %s (simplifier=%s)", col, simplifier))
    }
  }
  NULL # OK
}

test_that("v2 intermédiaire : équivalence assembler_depenses ≡ depenses_depuis_intermediaire (dotations)", {
  d <- d_exemples()
  fm <- file.path(d, "dotation_ceped/metadonnees_dotations_IRD-INSERM-UPC_2026.xlsx")
  f1 <- file.path(d, "dotation_ceped/depenses_MAP_196R02_v2026-12-11.xlsx")
  f2 <- file.path(d, "dotation_ceped/depenses_MAP_8144A2_v2026-12-11.xlsx")
  skip_if_not(file.exists(fm) && file.exists(f1) && file.exists(f2),
              "jeu d'exemple dotation_ceped absent")
  env <- tbb_v2_charger()
  expect_null(equiv_jeu(env, fm, c(f1, f2)))
})

test_that("v2 intermédiaire : équivalence assembler_depenses ≡ depenses_depuis_intermediaire (PRINCESSE, pluri-exercices)", {
  d <- d_exemples()
  fm <- file.path(d, "metadonnees_PRINCESSE.xlsx")
  f1 <- file.path(d, "depenses_MAP_PRINCESSE_septembre_2025.xlsx")
  skip_if_not(file.exists(fm) && file.exists(f1),
              "jeu d'exemple PRINCESSE absent")
  env <- tbb_v2_charger()
  expect_null(equiv_jeu(env, fm, f1))
})