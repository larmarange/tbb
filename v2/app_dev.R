# =============================================================
# TBB v2 — Tableau de Bord Budgétaire (bslib)
# =============================================================
#
# Socle du chantier D (D.0) : structure de l'interface uniquement.
#
#   - thème bslib aux couleurs Ceped (chrome) ;
#   - polices Open Sans + Crimson Text auto-hébergées (v2/www/fonts/,
#     générées par scripts/get_fonts.R — RGPD : aucun appel Google/CDN
#     à l'exécution) ;
#   - navbar haute (menus déroulants + lien « Version stable » → v1/
#     + tiroir d'aide offcanvas) ;
#   - sidebar repliable à gauche (badge confidentialité, imports,
#     options, exports) ;
#   - panneaux placeholder : le pipeline réactif (lectures Excel,
#     totaux, graphiques) arrive à l'étape E1 ; la ventilation en E4,
#     le rapport Quarto/Typst en E5.
#
# Règle absolue (AGENTS.md) : aucune donnée utilisateur n'est conservée
# sur le serveur — mémoire de session et tempdir() uniquement.
#
# Développement : ce fichier (app_dev.R) est promue en app.R à la
# promotion v06, en équivalence fonctionnelle avec v1.
# Lancement local : shiny::runApp("v2", port = 7801)
# =============================================================

library(shiny)
library(bslib)

# Helper (convention v1) ---------------------------------------
`%||%` <- function(x, y) if (is.null(x)) y else x

# --- Thème Ceped (chrome uniquement) --------------------------
# Palette de marque (décisions D.5) : turquoise, pétrole, gris-teal,
# cramoisi, orange, tan, crème, charbon. Les couleurs des dépenses
# (palette Paul Tol « bright ») seront définies en E1 — source unique
# de vérité en R → variables CSS → légende partagée.
theme_tbb <- bs_theme(
  version      = 5,
  primary      = "#3b9e95", # turquoise Ceped
  secondary    = "#7f9ea5", # gris-teal
  success      = "#228833", # vert Paul Tol (dépenses, E1+)
  info         = "#4477AA", # bleu Paul Tol (prévisionnel, E1+)
  warning      = "#CCBB44", # jaune Paul Tol (engagé, E1+)
  danger       = "#EE6677", # rouge Paul Tol (payé, E1+)
  bg           = "#f2eee7", # crème clair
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
/* Accents éditoriaux : Crimson Text gras-italique (décisions D.5).
   Crimson (serif) a un x-height plus faible qu'Open Sans : à taille égale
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
/* Tuiles / boîtes de contenu : fond BLANC sur la page crème. Bootstrap
   aligne --bs-card-bg sur le fond du body (crème) → les cartes étaient
   invisibles à l'œil sur la page. Motif du site Ceped : tuiles blanches,
   crème réservé au fond de page (contraste). */
.card {
  --bs-card-bg: #ffffff;
}
/* Marque (navbar) */
.marque-tbb { display: flex; align-items: center; gap: 0.55rem; }
.marque-logo { width: 2.1rem; height: 2.1rem; display: block; }
.marque-nom { font-weight: 600; font-size: 1.02rem; color: inherit; }
@media (max-width: 576px) { .marque-nom { display: none; } }
/* Centrage vertical de la marque : bslib enveloppe .navbar-brand dans un
   .navbar-header en « block », alors que les menus vivent dans un
   .navbar-collapse flex centré. La marque (inline) collait donc en haut du
   header, ~15 px au-dessus des menus. On centre le header comme un flex
   (miroir de .navbar-collapse) pour aligner marque et menus. */
.navbar-header { display: flex; align-items: center; }
/* Badge confidentialité (sidebar) — règle absolue, visible (D.5) */
.badge-confid {
  display: flex; align-items: flex-start; gap: 0.5rem;
  padding: 0.55rem 0.7rem; margin-bottom: 0.75rem;
  background: rgba(59, 158, 149, 0.12);
  border: 1px solid rgba(59, 158, 149, 0.4);
  border-radius: 8px;
  font-size: 0.8rem; line-height: 1.35; color: #2f5f5a;
}
.badge-confid .bi, .badge-confid svg { flex: 0 0 auto; margin-top: 0.1rem; }
/* Bandeau confidentialité (page Accueil). Pas de max-width : le bandeau
   doit s'aligner sur la carte en dessous (même conteneur, pleine largeur).
   La limite de largeur de lisibilité ne concerne que la page d'accueil
   racine (classe distincte .confid dans index.html). */
.confid-app {
  display: flex; align-items: center; gap: 0.65rem;
  margin-bottom: 1.25rem; padding: 0.8rem 1.15rem;
  background: rgba(59, 158, 149, 0.10);
  border: 1px solid rgba(59, 158, 149, 0.38); border-radius: 10px;
  color: #2f5f5a; font-size: 0.92rem; line-height: 1.45;
}
/* Bouton « ? » du tiroir d'aide (navbar) */
.btn-tiroir {
  display: inline-flex; align-items: center; justify-content: center;
  width: 1.9rem; height: 1.9rem; border-radius: 50%;
  border: 1.5px solid currentColor; padding: 0;
  font-weight: 700; line-height: 1; text-decoration: none;
}
.btn-tiroir:hover { text-decoration: none; }
/* Lien « Version stable » (navbar sombre). PAS de classe Bootstrap
   « nav-link » : le plugin Tab de Bootstrap résout le href de chaque
   enfant .nav-link comme sélecteur de panneau au chargement — un href
   externe (« ../v1/ ») lève une erreur JS. Classe dédiée, aspect équivalent. */
.tbb-lien-nav {
  color: rgba(255, 255, 255, 0.78);
  text-decoration: none;
  padding: 0.5rem 0.75rem;
  font-size: 0.95rem;
  white-space: nowrap;
}
.tbb-lien-nav:hover, .tbb-lien-nav:focus { color: #fff; }
/* Menu actif (nav_menu / nav_panel sélectionné) : BLANC pour le détacher
   de la marque (crème #f2eee7) et des menus inactifs (crème terni à 55 %).
   Hiérarchie en 3 niveaux dans la navbar pétrole : actif blanc > marque
   crème > inactifs crème ternis. Le filet de soulignement actif (border-
   bottom) vaut currentColor ⇒ il suit le texte et passe lui aussi au blanc. */
.navbar-nav .nav-link.active { color: #ffffff; }
/* Sections à venir (placeholders E1–E5) */
.section-avenir { max-width: 46rem; margin-top: 1rem; }
/* Badges de statut d'import (sidebar) — statiques au socle, dynamiques en E1 */
.statut-import { font-size: 0.78rem; color: #6b6560; margin: -0.4rem 0 0.7rem; }
/* Pied de page (bas de la zone de contenu, sous toutes les pages).
   Sobre et discret : petite taille, gris, lien turquoise souligné. */
.pied-app {
  margin-top: 2rem;
  padding: 0.9rem 0 0.4rem;
  border-top: 1px solid rgba(0, 61, 76, 0.12);
  font-size: 0.8rem;
  color: #9a938c;
  text-align: center;
}
.pied-app a {
  color: #6b6560;
  text-decoration: none;
  border-bottom: 1px solid rgba(59, 158, 149, 0.45);
}
.pied-app a:hover {
  color: #003d4c;
  border-bottom-color: #3b9e95;
}
"

# --- Panneaux placeholder --------------------------------------
# Chaque section sera implémentée à son étape (E1–E5) ; le socle
# fournit la coque navigable.
section_a_venir <- function(etape, titre, description = NULL) {
  card(
    class = "section-avenir",
    card_header(tags$span(class = "accent-crimson", titre)),
    tags$p(
      tags$strong(paste0("Chantier ", etape)),
      " — cette section sera implémentée à l'étape ", etape,
      " du chantier D (refonte bslib)."
    ),
    tags$p(
      class = "text-muted small",
      description %||%
        "Le socle D.0 fournit la structure : thème Ceped, navigation, sidebar repliable, tiroir d'aide."
    )
  )
}

# --- Sidebar (repliable — bouton intégré par bslib) -------------
sidebar_tbb <- sidebar(
  id = "sidebar",
  # Ouverte au chargement sur desktop, repliée sur mobile (sinon elle
  # couvre le contenu au démarrage — constat test navigateur, socle D.0).
  open = list(desktop = "open", mobile = "closed"),
  width = 300,
  # Confidentialité — règle absolue, rappel visible (D.5)
  tags$div(
    class = "badge-confid",
    icon("lock"),
    tags$span(
      tags$strong("Aucune donnée conservée sur le serveur."),
      " Fichiers traités dans votre session, supprimés à la fermeture."
    )
  ),
  tags$hr(),
  # Imports (UI statique au socle — pipeline réactif en E1)
  fileInput("metadonnees_fichier", "Métadonnées (obligatoire)",
            accept = ".xlsx"),
  tags$div(class = "statut-import", "⏳ En attente de fichier"),
  fileInput("map_fichier", "Dépenses MAP IRD (plusieurs fichiers)",
            accept = ".xlsx", multiple = TRUE),
  tags$div(class = "statut-import", "⏳ En attente de fichier"),
  fileInput("sifac_fichier", "Dépenses SIFAC (plusieurs fichiers)",
            accept = ".xlsx", multiple = TRUE),
  tags$div(class = "statut-import", "⏳ En attente de fichier"),
  fileInput("ventilation_fichier", "Ventilation budgétaire",
            accept = ".xlsx"),
  tags$div(class = "statut-import", "⏳ En attente de fichier"),
  tags$hr(),
  # Options (mêmes identifiants que la v1 — E1)
  input_switch("simplification_ae", "Simplification des dépenses AE"),
  input_switch("exclure_dep_nulles", "Exclure les dépenses nulles"),
  tags$hr(),
  # Exports (inertes au socle — handlers en E1/E4)
  tags$p(class = "statut-import", "Exports — activés aux étapes E1/E4"),
  tags$button(class = "btn btn-sm btn-secondary w-100 mb-1", disabled = "",
              "Exporter la ventilation (Excel)"),
  tags$button(class = "btn btn-sm btn-secondary w-100", disabled = "",
              "Exporter en PDF")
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
tiroir_aide <- offcanvas(
  title = tags$span(class = "accent-crimson", "Aide & glossaire"),
  id = "tiroir_aide",
  placement = "right",
  width = "420px",
  # Aide contextuelle (page courante) — dynamique en E1+
  tags$p(
    "Aide contextuelle relative à la page courante — ",
    tags$em("disponible à partir de l'étape E1.")
  ),
  tags$hr(),
  tags$h6("Glossaire (extrait)"),
  tags$dl(
    tags$dt("Réserve"),
    tags$dd("Montant réservé sur la convention, non encore engagé."),
    tags$dt("Engagé"),
    tags$dd("Montant engagé (dépense actée, non encore payée)."),
    tags$dt("Payé"),
    tags$dd("Montant effectivement réglé."),
    tags$dt("Bloqué"),
    tags$dd("Montant bloqué (retainer, retenue de garantie…)."),
    tags$dt("Disponible"),
    tags$dd("Budget moins la somme des consommations."),
    tags$dt("Ventilation"),
    tags$dd("Affectation des dépenses aux rubriques budgétaires.")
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

# --- Pied de page -----------------------------------------------
# Mention discrète en bas de la zone de contenu + lien vers le dépôt
# GitHub (code source). Rendu via l'argument `footer` de page_navbar.
repo_tbb <- "https://github.com/larmarange/tbb"
pied_app <- tags$div(
  class = "pied-app",
  "Propulsé par ",
  tags$a(href = repo_tbb, "TBB", target = "_blank", rel = "noopener"),
  " · Code source sur ",
  tags$a(href = repo_tbb, "GitHub", target = "_blank", rel = "noopener")
)

# --- Page Accueil (socle) ---------------------------------------
page_accueil <- function() {
  tags$div(
    class = "accueil-socle",
    tags$h1("Tableau de Bord Budgétaire"),
    tags$p(
      class = "accent-crimson",
      "Outil de suivi budgétaire des conventions de recherche et de la dotation de l'unité"
    ),
    # Confidentialité — rappel proéminent (D.5)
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
    card(
      card_header("Socle D.0 — structure de l'interface"),
      tags$ul(
        tags$li("Thème Ceped + polices Open Sans / Crimson Text auto-hébergées"),
        tags$li("Navbar haute : menus déroulants, lien « Version stable » (v1)"),
        tags$li("Sidebar repliable à gauche (imports, options, exports)"),
        tags$li("Tiroir d'aide contextuelle (bouton « ? » à droite)"),
        tags$li(tags$strong("Pipeline de données : à venir (étape E1)"))
      ),
      tags$p(
        class = "text-muted small",
        paste0(
          "Les fichiers chargés dans la sidebar ne sont pas encore traités : ",
          "le pipeline réactif (lectures Excel, totaux, graphiques) arrive à ",
          "l'étape E1. La structure des fichiers Excel importés ne changera ",
          "pas (contrat figé — PLAN.md D.5)."
        )
      )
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
    tags$style(HTML(css_tbb))
  ),
  page_navbar(
    theme          = theme_tbb,
    title          = tags$span(
      class = "marque-tbb",
      # Logo TBB — variante navbar (carré crème, sigle pétrole) : le carré
      # pétrole du monogramme canonique se fondrait dans la navbar pétrole.
      # Canonique (carré pétrole) : v2/www/brand/logo.svg + favicon.svg.
      tags$img(src = "brand/logo-navbar.svg", class = "marque-logo", alt = "TBB"),
      tags$span(class = "marque-nom", "Tableau de Bord Budgétaire")
    ),
    window_title   = "TBB — Tableau de Bord Budgétaire",
    lang           = "fr",
    id             = "page",
    fillable       = TRUE,
    sidebar        = sidebar_tbb,
    # Panneau du tiroir d'aide : hors du <nav> (voir commentaire sur
    # tiroir_aide) — `header` est rendu dans le body, sous la navbar.
    header         = tiroir_aide,
    # Pied de page : en bas de la zone de contenu (sous les pages).
    footer         = pied_app,
    navbar_options = navbar_options(bg = "#003d4c"), # pétrole
    # Menus (gauche) — pages placeholders jusqu'à E1–E5
    nav_menu("Vue d'ensemble", icon = icon("compass"),
             nav_panel("Accueil", page_accueil()),
             nav_panel("Consommation annuelle",
                       section_a_venir("E1", "Consommation annuelle",
                         "Graphique et tableau de la consommation par exercice."))),
    nav_menu("Dépenses", icon = icon("euro-sign"),
             nav_panel("Détail des dépenses",
                       section_a_venir("E1", "Détail des dépenses",
                         "Tableau récapitulatif des dépenses (réserve, engagé, payé, bloqué).")),
             nav_panel("Détails MAP",
                       section_a_venir("E2", "Détails MAP",
                         "Détail des dépenses MAP IRD (fichiers multiples, chips).")),
             nav_panel("Détails SIFAC",
                       section_a_venir("E3", "Détails SIFAC",
                         "Détail des dépenses SIFAC (plusieurs lignes par n° de flux)."))),
    nav_menu("Ventilation", icon = icon("chart-pie"),
             nav_panel("Ventilation budgétaire",
                       section_a_venir("E4", "Ventilation budgétaire",
                         "Configuration, affectation des dépenses et consommation par rubrique."))),
    nav_panel("Aide",
              section_a_venir("—", "Aide",
                "Mode d'emploi utilisateur (fichiers attendus, options, exports) — page épurée mais conservée (D.5) ; la version actuelle reste lisible dans la v1.")),
    # Éléments à droite : spacer puis liens.
    # NB : le lien externe n'a PAS la classe « nav-link » (voir css_tbb) —
    # Bootstrap Tab résoudrait son href comme sélecteur de panneau.
    nav_spacer(),
    nav_item(tags$a(class = "tbb-lien-nav", href = "../v1/",
                    title = "Ouvrir la version stable (flexdashboard)",
                    "Version stable")),
    # Déclencheur du tiroir d'aide (le panneau est dans `header`, hors nav)
    nav_item(bouton_tiroir)
  )
)

# --- Server (socle : aucune logique) ------------------------------
# Le pipeline réactif (lectures Excel, reactifs de fusion, totaux,
# graphiques, ventilation) arrive à l'étape E1. Rappel : aucune donnée
# n'est conservée sur le serveur (règle absolue — AGENTS.md).
server <- function(input, output, session) {
  NULL
}

shinyApp(ui, server)