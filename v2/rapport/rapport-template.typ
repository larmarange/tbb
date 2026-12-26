// v2/rapport/rapport-template.typ — template du rapport PDF TBB (Quarto +
// Typst, chantier E5).
//
// CE FICHIER EST UN TEMPLATE PANDOC COMPLET : copie du template par défaut
// de Quarto pour le format typst (share/formats/typst/pandoc/typst.template)
// dans lequel la définition `conf` par défaut (template.typst()) est
// REMPLACÉE par la nôtre (cf. « Adaptations » ci-dessous). L'option de
// format `template: rapport-template.typ` (YAML du .qmd — v2/rapport.R)
// remplace le template pandoc : un fichier partiel (juste `conf`) donnerait
// un document vide (pas de substitution du corps — vérifié). Le fichier est
// copié dans le dossier du .qmd par le downloadHandler ; les chemins
// relatifs (image("logo.svg")) se résolvent depuis le .typ compilé,
// lui-même dans ce dossier.
//
// Adaptations (retours utilisateur du 26/12/2026) :
//   - texte ALIGNÉ À GAUCHE (template par défaut : justifié) ;
//   - bloc titre : surtitre « Tableau de Bord Budgétaire » (logo TBB +
//     graisse LIGHT — « léger, pas en gras »), titre (nom du projet, gras),
//     sous-titre REGULAR et plus petit ; sans nom de projet (title: none),
//     le surtitre tient lieu d'en-tête de page de titre ;
//   - en-tête de page « Tableau de Bord Budgétaire · <nom du projet> »,
//     CENTRÉ et MASQUÉ sur la première page ;
//   - pied de page « x / XX » (nombre total de pages, 10 px) ;
//   - tableaux : bordures haute et basse pour les délimiter (les en-têtes
//     de colonnes ne sont plus en pétrole — cf. rapport_gt_base de
//     v2/rapport_tableaux.R : fond beige de l'app, texte noir).
// Pas de table des matières (retirée à la demande de l'utilisateur du
// 26/12/2026 — toc: false dans le YAML du .qmd).
//
// NE PAS « nettoyer » les variables pandoc ci-dessous (title, margin,
// body, …) : ce sont leurs substitutions — le fichier est lu par pandoc
// comme un template, pas par Typst directement.

#set terms(hanging-indent: 1.5em)

#set table(
  inset: 6pt,
  stroke: none
)

#let horizontalRule = line(start: (25%,0%), end: (75%,0%))
// Polyfill divider to allow compiling with typst < 0.15:
#let divider = if "divider" in std { divider } else { horizontalRule }

#show figure.where(
  kind: table
): set figure.caption(position: $if(table-caption-position)$$table-caption-position$$else$top$endif$)

#show figure.where(
  kind: image
): set figure.caption(position: $if(figure-caption-position)$$figure-caption-position$$else$bottom$endif$)

$if(highlighting-definitions)$
// syntax highlighting functions from skylighting:
$highlighting-definitions$

$endif$
$if(csl-settings)$
// formatting called for by CSL style
#show <refs>: set par(
$if(csl-hanging-indent)$
  hanging-indent: $csl-hanging-indent$,
$endif$
$if(csl-entry-spacing)$
  spacing: $csl-entry-spacing$,
$endif$
)

$endif$
#let content-to-string(content) = {
  if content.has("text") {
    content.text
  } else if content.has("children") {
    content.children.map(content-to-string).join("")
  } else if content.has("body") {
    content-to-string(content.body)
  } else if content == [ ] {
    " "
  }
}

#let conf(
  title: none,
  subtitle: none,
  authors: (),
  keywords: (),
  date: none,
  abstract-title: none,
  abstract: none,
  thanks: none,
  cols: 1,
  margin: (x: 1.25in, y: 1.25in),
  paper: "us-letter",
  lang: "en",
  region: "US",
  font: none,
  fontsize: 11pt,
  mathfont: none,
  codefont: none,
  linestretch: 1,
  sectionnumbering: none,
  linkcolor: none,
  citecolor: none,
  filecolor: none,
  pagenumbering: "1",
  doc,
) = {
  set document(
    title: title,
    keywords: keywords,
  )
  set document(
    author: authors.map(author => content-to-string(author.name)).join(", ", last: " & "),
  ) if authors != none and authors != ()

  // En-tête / pied de page (retours utilisateur du 26/12/2026) : en-tête
  // « Tableau de Bord Budgétaire · <nom du projet> » (gris atténué),
  // CENTRÉ et MASQUÉ sur la première page (pas d'en-tête de garde), pied
  // « x / XX » (10 px — le décompte du nombre total de pages).
  set page(
    paper: paper,
    margin: margin,
    numbering: pagenumbering,
    columns: cols,
    header: context [
      #if counter(page).get().first() > 1 [
        #set text(size: 8pt, fill: rgb("#8a8378"))
        #align(center)[
          Tableau de Bord Budgétaire#if title != none [#h(0.4em)·#h(0.4em)#title]
        ]
      ]
    ],
    footer: context [
      #set text(size: 7.5pt, fill: rgb("#8a8378"))  // 10 px
      #align(center)[#counter(page).display() / #counter(page).final().first()]
    ],
  )

  // Texte aligné à GAUCHE (template par défaut : justifié — retours
  // utilisateur du 26/12/2026).
  set par(
    justify: false,
    leading: linestretch * 0.65em,
  )
  set text(lang: lang,
         region: region,
         size: fontsize)

  set text(font: font) if font != none
  show math.equation: set text(font: mathfont) if mathfont != none
  show raw: set text(font: codefont) if codefont != none

  set heading(numbering: sectionnumbering)

  show link: set text(fill: rgb(content-to-string(linkcolor))) if linkcolor != none
  show ref: set text(fill: rgb(content-to-string(citecolor))) if citecolor != none
  show link: this => {
    if filecolor != none and type(this.dest) == label {
      text(this, fill: rgb(content-to-string(filecolor)))
    } else {
      text(this)
    }
  }

  // Tableaux : bordures haute et basse (tan de l'app — css_tbb) pour les
  // délimiter (retours utilisateur du 26/12/2026 — les en-têtes de colonnes
  // ne sont plus en pétrole). Largeur : les colonnes en % définies par gt
  // (rapport_cols_width / rapport_largeurs_defaut) occupent toute la
  // largeur du texte.
  show table: it => block(
    above: 4pt,
    below: 10pt,
    inset: (top: 5pt, bottom: 5pt, left: 0pt, right: 0pt),
    stroke: (
      top: 0.75pt + rgb("#a98d76"),
      bottom: 0.75pt + rgb("#a98d76"),
    ),
    it,
  )

  // Bloc titre : surtitre (logo TBB + nom de l'outil, LIGHT), titre (nom du
  // projet, gras), sous-titre REGULAR et plus petit (retours utilisateur
  // du 26/12/2026). Le bloc ne tient que s'il y a quelque chose à afficher.
  if title != none or subtitle != none {
    place(top, float: true, scope: "parent", clearance: 4mm, block(below: 1.5em, width: 100%)[
      // Reprise de la marque du bandeau (navbar de l'app) : logo + texte
      // sur UNE même ligne, CENTRÉS VERTICALEMENT l'un sur l'autre
      // (grid align: horizon — équivalent du flex align-items: center de
      // la navbar ; grid n'a PAS de valign mais bien align). Logo
      // CANONIQUE (carré pétrole — visible sur fond blanc ; la variante
      // crème logo-navbar.svg est réservée à la navbar pétrole). AGRANDI
      // à 1,6 em (ratio du bandeau ≈ 2× la taille du texte).
      #align(center)[
        #grid(
          columns: (auto, auto),
          column-gutter: 0.4em,
          align: horizon,
          image("logo.svg", height: 1.6em),
          text(weight: "light", size: 0.9em,
               fill: rgb("#55514c"))[Tableau de Bord Budgétaire],
        )
      ]
      #if title != none {
        [
          #v(0.6em)
          #align(center, block[
            #text(weight: "bold", size: 1.5em, hyphenate: false)[#title #if thanks != none {
              footnote(thanks, numbering: "*")
              counter(footnote).update(n => n - 1)
            }]
          ])
        ]
      }
      #if subtitle != none {
        [
          #parbreak()
          #align(center)[
            #text(weight: "regular", size: 0.95em)[#subtitle]
          ]
        ]
      }
      #if date != none {
        align(center)[#block(inset: 1em)[
          #date
        ]]
      }
      #if abstract != none {
        block(inset: 2em)[
          #text(weight: "semibold")[#abstract-title] #h(1em) #abstract
        ]
      }
    ])
  }
  doc
}

$if(smart)$
$else$
#set smartquote(enabled: false)

$endif$
$for(header-includes)$
$header-includes$

$endfor$
#show: doc => conf(
$if(title)$
  title: [$title$],
$endif$
$if(subtitle)$
  subtitle: [$subtitle$],
$endif$
$if(author)$
  authors: (
$for(author)$
$if(author.name)$
    ( name: [$author.name$],
      affiliation: [$author.affiliation$],
      email: [$author.email$] ),
$else$
    ( name: [$author$],
      affiliation: "",
      email: "" ),
$endif$
$endfor$
    ),
$endif$
$if(keywords)$
  keywords: ($for(keywords)$"$keywords/nowrap$"$sep$,$endfor$),
$endif$
$if(date)$
  date: [$date$],
$endif$
$if(lang)$
  lang: "$lang$",
$endif$
$if(region)$
  region: "$region$",
$endif$
$if(abstract-title)$
  abstract-title: [$abstract-title$],
$endif$
$if(abstract)$
  abstract: [$abstract$],
$endif$
$if(thanks)$
  thanks: [$thanks$],
$endif$
$if(margin)$
  margin: ($for(margin/pairs)$$margin.key$: $margin.value$,$endfor$),
$endif$
$if(papersize)$
  paper: "$papersize$",
$endif$
$if(mainfont)$
  font: ("$mainfont$",),
$endif$
$if(fontsize)$
  fontsize: $fontsize$,
$endif$
$if(mathfont)$
  mathfont: ($for(mathfont)$"$mathfont$",$endfor$),
$endif$
$if(codefont)$
  codefont: ($for(codefont)$"$codefont$",$endfor$),
$endif$
$if(linestretch)$
  linestretch: $linestretch$,
$endif$
$if(section-numbering)$
  sectionnumbering: "$section-numbering$",
$endif$
  pagenumbering: $if(page-numbering)$"$page-numbering$"$else$none$endif$,
$if(linkcolor)$
  linkcolor: [$linkcolor$],
$endif$
$if(citecolor)$
  citecolor: [$citecolor$],
$endif$
$if(filecolor)$
  filecolor: [$filecolor$],
$endif$
  cols: $if(columns)$$columns$$else$1$endif$,
  doc,
)

$for(include-before)$
$include-before$

$endfor$
$if(toc)$
#outline(
  title: auto,
  depth: $toc-depth$
);
$endif$

$body$

$if(citations)$
$for(nocite-ids)$
#cite(label("${it}"), form: none)
$endfor$
$if(csl)$

#set bibliography(style: "$csl$")
$elseif(bibliographystyle)$

#set bibliography(style: "$bibliographystyle$")
$endif$
$if(bibliography)$

#bibliography(($for(bibliography)$"$bibliography$"$sep$,$endfor$)$if(full-bibliography)$, full: true$endif$)
$endif$
$endif$
$for(include-after)$

$include-after$
$endfor$
