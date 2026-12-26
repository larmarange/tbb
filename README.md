# TBB : Tableau de Bord Budgétaire

Outil de suivi des conventions de recherche de l'UMR 196 Ceped.

Le dépôt héberge **deux versions** de l'application, chacune servie par
Shiny Server depuis son sous-répertoire (la racine est une page d'accueil) :

- **Page d'accueil** : <https://analytics.huma-num.fr/Joseph.Larmarange/tbb/>
- **TBB v1** (flexdashboard — version stable) :
  <https://analytics.huma-num.fr/Joseph.Larmarange/tbb/v1/>
- **Version de développement** (v2, bslib — chantier D) :
  <https://analytics.huma-num.fr/Joseph.Larmarange/tbb/v2/>

Version de secours (miroir Posit Connect Cloud) :
<https://larmarange-tbb.share.connect.posit.cloud/>

## Dépendances

La **version stable, TBB v1**, est une application **Shiny flexdashboard
mono-fichier**, sans base de données : toutes les données proviennent de
fichiers Excel chargés par l'utilisateur et ne sont **jamais conservées sur le
serveur** (règle absolue — voir `AGENTS.md`). La **version de développement
(v2)** migre vers une app Shiny **bslib** (chantier D) ; son socle
(`v2/app.R`) ajoute `bslib` aux dépendances.

**Packages R requis** (dépendances directes ; les dépendances transitives
sont installées automatiquement) :

`flexdashboard`, `bslib`, `tidyverse`, `reactable`, `gt`, `readODS`, `shiny`,
`shinyWidgets`, `kableExtra`, `DataEditR`, `readxl`, `writexl`, `lubridate`,
`scales`, `knitr`, `rmarkdown`

Installation rapide :

```bash
Rscript install_packages.R
```

**Système** : le rapport PDF de la v1 (`rapport.Rmd`) nécessite en plus
**LaTeX** (pdfLaTeX, format landscape). Le rapport PDF de la **v2**
(chantier E5) est généré en **Quarto + Typst** (`quarto render --to typst`
— `--to pdf` forcerait LaTeX) : **quarto** et **typst** doivent être
installés sur le serveur de déploiement. Les tableaux du rapport utilisent
le paquet **gt** (Validé — décision E5 : reactable est impossible dans
Quarto, qui rejette les widgets HTML).

> **Note — dépendances passées.** `shinyjs` était utilisé jusqu'à la version
> v03 ; il a été retiré au chantier B.1 (aucun usage restant dans le code).
> `DT` (tableaux) a été remplacé par `reactable` au chantier C5 (version de
> développement actuelle), avec des exports serveur CSV/Excel/ODS (le paquet
> `readODS` ajoute l'export ODS / LibreOffice).
> La liste des dépendances évolue au fil des chantiers : elle est mise à jour
> dans ce README, dans `AGENTS.md` et dans `install_packages.R` **dans le même
> commit** que les changements de code correspondants.