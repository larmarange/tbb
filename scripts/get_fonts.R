# Récupère les polices auto-hébergées (Open Sans + Crimson Text) depuis
# l'API CSS Google Fonts, en ne gardant que les sous-ensembles latin et
# latin-ext (suffisant pour le français). Télécharge les woff2 dans
# v2/www/fonts/ et écrit un fonts.css local (aucun appel Google à l'exécution
# — RGPD : l'app ne référence que des fichiers bundled).
#
# Dédoublonnage : Open Sans est distribué en police *variable* — le même
# fichier woff2 sert les poids 400/600/700 (md5 identiques). Un seul
# téléchargement par URL ; chaque poids garde sa déclaration @font-face
# (le navigateur instancie la police variable selon le descripteur).
#
# Phase 2 (rapport PDF, chantier E5) : Typst n'embarque que du TTF/OTF —
# les woff2 de la phase 1 lui sont inutilisables. L'API Google Fonts renvoie
# du TTF (un fichier par poids, jeu complet) avec un User-Agent NON
# navigateur (vérifié déc. 2026) ; les TTF d'Open Sans (300 Light, 400, 700,
# italique 400) sont téléchargés dans v2/rapport/polices/ et embarqués dans le PDF
# via la métadonnée `mainfont` + l'option de format `font-paths`
# (v2/rapport.R).
#
# Usage : Rscript scripts/get_fonts.R   (depuis la racine du dépôt)
# Nécessite un accès réseau au moment du build (pas à l'exécution).

css_url <- paste0(
  "https://fonts.googleapis.com/css2?",
  "family=Open+Sans:wght@400;600;700&",
  "family=Crimson+Text:ital,wght@1,400;1,700&",
  "display=swap"
)
css_path <- file.path(tempdir(), "gf.css")
# User-Agent navigateur pour que l'API renvoie du woff2 (et non du ttf)
options(HTTPUserAgent = paste0(
  "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 ",
  "(KHTML, like Gecko) Chrome/120.0 Safari/537.36"))
download.file(css_url, css_path, quiet = TRUE, method = "libcurl")

dest <- "v2/www/fonts"
dir.create(dest, recursive = TRUE, showWarnings = FALSE)

txt <- paste(readLines(css_path, warn = FALSE), collapse = "\n")

# Blocs « /* sous-ensemble */ @font-face { ... } ».
# gregexec + regmatches : matrice 2 × n (ligne 1 = blocs complets,
# ligne 2 = sous-ensembles capturés), transposée en n × 2.
pat <- "/\\*\\s*([a-z-]+)\\s*\\*/\\s*@font-face\\s*\\{[^}]*\\}"
m <- gregexec(pat, txt, perl = TRUE)
mm <- t(matrix(regmatches(txt, m)[[1]], nrow = 2))
if (nrow(mm) == 0) stop("Aucun bloc @font-face trouvé dans le CSS.")

# Variantes voulues : Open Sans normal 400/600/700 ; Crimson Text italique 400/700
want <- list(
  list(family = "Open Sans",    style = "normal", weight = "400"),
  list(family = "Open Sans",    style = "normal", weight = "600"),
  list(family = "Open Sans",    style = "normal", weight = "700"),
  list(family = "Crimson Text", style = "italic", weight = "400"),
  list(family = "Crimson Text", style = "italic", weight = "700")
)
subsets <- c("latin", "latin-ext")

field <- function(body, name) {
  hit <- regmatches(body, regexpr(paste0(name, "\\s*:\\s*[^;]+"), body, perl = TRUE))
  if (length(hit) == 0) return("")
  trimws(sub(paste0(name, "\\s*:\\s*"), "", hit, perl = TRUE))
}

# --- Passe 1 : collecte des blocs correspondants aux variantes voulues ---
cands <- list()
for (i in seq_len(nrow(mm))) {
  blk    <- mm[i, 1]       # bloc complet
  subset <- mm[i, 2]       # sous-ensemble (groupe capturant)
  if (!(subset %in% subsets)) next

  body <- sub("^\\s*/\\*\\s*[a-z-]+\\s*\\*/\\s*@font-face\\s*\\{", "", blk, perl = TRUE)
  body <- sub("\\}\\s*$", "", body)

  family <- gsub("['\"]", "", field(body, "font-family"))
  style  <- field(body, "font-style")
  weight <- field(body, "font-weight")
  urlmm  <- regmatches(body, regexpr("https://[^ )]+\\.woff2", body, perl = TRUE))
  if (length(urlmm) == 0) next

  keep <- vapply(want, function(w)
    identical(family, w$family) && identical(style, w$style) &&
    identical(weight, w$weight), logical(1))
  if (!any(keep)) next

  cands[[length(cands) + 1L]] <- list(
    body = body, family = family, style = style, weight = weight,
    subset = subset, url = urlmm[1])
}
if (length(cands) == 0) stop("Aucune variante voulue trouvée dans le CSS.")

# --- Noms de fichiers : déduplication par URL (police variable) ---
# Une URL sert plusieurs poids (Open Sans variable) → nom sans le poids ;
# une URL pour un seul poids → nom avec le poids.
n_par_url <- table(vapply(cands, function(c) c$url, character(1)))

nom_fichier <- function(c) {
  fam <- tolower(gsub(" ", "-", c$family))
  it  <- if (identical(c$style, "italic")) "-italic" else ""
  if (n_par_url[[c$url]] > 1) {
    paste0(fam, it, "-", c$subset, ".woff2")          # variable : un fichier
  } else {
    paste0(fam, it, "-", c$weight, "-", c$subset, ".woff2")
  }
}

# --- Téléchargements (une fois par fichier unique) ---
noms <- vapply(cands, function(c) nom_fichier(c), character(1))
cat("Blocs retenus :", length(cands), "\n")
deja <- character(0)
for (j in seq_along(cands)) {
  c <- cands[[j]]
  f <- noms[j]
  if (f %in% deja) next          # police variable : déjà téléchargé
  deja <- c(deja, f)
  cat("  ", f, "\n")
  ok <- tryCatch({
    download.file(c$url, file.path(dest, f), mode = "wb", quiet = TRUE)
    TRUE
  }, error = function(e) FALSE)
  cat(if (ok) "Téléchargé : " else "ÉCHEC     : ", f, "\n")
  if (!ok) stop("Échec du téléchargement : ", c$url)
}

# --- fonts.css local (une déclaration @font-face par variante retenue) ---
css_out <- c(
  "/* Polices auto-hébergées — Open Sans & Crimson Text (SIL Open Font License 1.1).",
  "   Source : Google Fonts, sous-ensembles latin + latin-ext uniquement.",
  "   Généré par scripts/get_fonts.R — ne pas éditer à la main. */",
  ""
)
for (j in seq_along(cands)) {
  c <- cands[[j]]
  f <- noms[j]
  b2 <- sub("https://[^ )]+\\.woff2", f, c$body, perl = TRUE)
  lignes <- trimws(strsplit(b2, "\n", fixed = TRUE)[[1]])
  lignes <- lignes[nzchar(lignes)]
  css_out <- c(css_out, paste0("/* ", c$family, " ", c$weight, " (", c$style,
                               ", ", c$subset, ") */"),
               "@font-face {", paste0("  ", lignes), "}", "")
}
writeLines(css_out, file.path(dest, "fonts.css"))

cat("\nContenu de", dest, ":\n")
fich <- list.files(dest)
print(setNames(format(file.info(file.path(dest, fich))$size, big.mark = " "), fich))

# --- Phase 2 : TTF Open Sans pour le rapport PDF (v2/rapport/polices/) ---

css_url_ttf <- paste0(
  "https://fonts.googleapis.com/css2?",
  "family=Open+Sans:ital,wght@0,300;0,400;0,700;1,400&",
  "display=swap"
)
css_path_ttf <- file.path(tempdir(), "gf-ttf.css")
# User-Agent NON navigateur : l'API renvoie du TTF (et non du woff2).
options(HTTPUserAgent = "TBB-build")
download.file(css_url_ttf, css_path_ttf, quiet = TRUE, method = "libcurl")

dest_ttf <- "v2/rapport/polices"
dir.create(dest_ttf, recursive = TRUE, showWarnings = FALSE)

txt_ttf <- paste(readLines(css_path_ttf, warn = FALSE), collapse = "\n")
# Blocs @font-face SANS commentaire de sous-ensemble (contrairement à la
# phase 1 : un bloc par variante, jeu complet de caractères).
pat_ttf <- "@font-face\\s*\\{[^}]*\\}"
blocs_ttf <- regmatches(txt_ttf, gregexec(pat_ttf, txt_ttf, perl = TRUE))[[1]]
if (length(blocs_ttf) == 0)
  stop("Aucun bloc @font-face (TTF) trouvé dans le CSS.")

want_ttf <- list(
  # 300 (Light) : surtitre du rapport PDF (« Tableau de Bord Budgétaire »,
  # léger — retours utilisateur du 26/12/2026 ; v2/rapport/rapport-template.typ).
  list(style = "normal", weight = "300", fichier = "OpenSans-300.ttf"),
  list(style = "normal", weight = "400", fichier = "OpenSans-400.ttf"),
  list(style = "normal", weight = "700", fichier = "OpenSans-700.ttf"),
  list(style = "italic", weight = "400", fichier = "OpenSans-Italic-400.ttf")
)

cat("\nPhase 2 (TTF pour le rapport PDF) —", dest_ttf, ":\n")
for (w in want_ttf) {
  bloc <- NULL
  for (b in blocs_ttf) {
    fam <- gsub("['\"]", "", field(b, "font-family"))
    st  <- field(b, "font-style")
    wt  <- field(b, "font-weight")
    if (identical(fam, "Open Sans") && identical(st, w$style) &&
        identical(wt, w$weight)) {
      bloc <- b
      break
    }
  }
  if (is.null(bloc))
    stop("Variante TTF introuvable dans le CSS : ", w$fichier)
  url <- regmatches(bloc, regexpr("https://[^ )]+\\.ttf", bloc, perl = TRUE))
  if (length(url) == 0)
    stop("URL TTF introuvable dans le bloc : ", w$fichier)
  ok <- tryCatch({
    download.file(url, file.path(dest_ttf, w$fichier), mode = "wb", quiet = TRUE)
    TRUE
  }, error = function(e) FALSE)
  cat(if (ok) "Téléchargé : " else "ÉCHEC     : ", w$fichier, "\n")
  if (!ok) stop("Échec du téléchargement TTF : ", url)
}

fich_ttf <- list.files(dest_ttf)
print(setNames(format(file.info(file.path(dest_ttf, fich_ttf))$size, big.mark = " "),
               fich_ttf))