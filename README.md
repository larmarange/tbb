# TBB : Tableau de Bord Budgétaire

Outil de suivi des conventions de recherche de l'UMR 196 Ceped.

Le dépôt héberge **deux versions** de l'application, chacune servie par
Shiny Server depuis son sous-répertoire (la racine est une page d'accueil) :

- **Page d'accueil** : <https://analytics.huma-num.fr/Joseph.Larmarange/tbb/>
- **Version stable** (v1, flexdashboard) :
  <https://analytics.huma-num.fr/Joseph.Larmarange/tbb/v1/>
- **Version de développement** (v2, bslib — chantier D) :
  <https://analytics.huma-num.fr/Joseph.Larmarange/tbb/v2/>

Version de secours (miroir Posit Connect Cloud) :
<https://larmarange-tbb.share.connect.posit.cloud/>

## Dépendances

La **version stable (v1)** est une application **Shiny flexdashboard
mono-fichier**, sans base de données : toutes les données proviennent de
fichiers Excel chargés par l'utilisateur et ne sont **jamais conservées sur le
serveur** (règle absolue — voir `AGENTS.md`). La **version de développement
(v2)** migre vers une app Shiny **bslib** (chantier D) ; elle ajoutera `bslib`
aux dépendances.

**Packages R requis** (dépendances directes de la version de développement
actuelle ; les dépendances transitives sont installées automatiquement) :

`flexdashboard`, `tidyverse`, `reactable`, `readODS`, `shiny`,
`shinyWidgets`, `kableExtra`, `DataEditR`, `readxl`, `writexl`, `lubridate`,
`scales`, `knitr`, `rmarkdown`

Installation rapide :

```bash
Rscript install_packages.R
```

**Système** : le rapport PDF (`rapport.Rmd`) nécessite en plus **LaTeX**
(pdfLaTeX, format landscape).

> **Note — dépendances passées.** `shinyjs` était utilisé jusqu'à la version
> v03 ; il a été retiré au chantier B.1 (aucun usage restant dans le code).
> `DT` (tableaux) a été remplacé par `reactable` au chantier C5 (version de
> développement actuelle), avec des exports serveur CSV/Excel/ODS (le paquet
> `readODS` ajoute l'export ODS / LibreOffice).
> La liste des dépendances évolue au fil des chantiers : elle est mise à jour
> dans ce README, dans `AGENTS.md` et dans `install_packages.R` **dans le même
> commit** que les changements de code correspondants.