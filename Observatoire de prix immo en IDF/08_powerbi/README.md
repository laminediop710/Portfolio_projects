# Rapport Power BI : observatoire des prix immobiliers en Île-de-France

Ce dossier contient le rapport Power BI du projet, au format PBIP. Il lit la couche `dwh` de l'entrepôt PostgreSQL et répond aux sept questions métier de la note de cadrage (Q1 à Q7) pour la direction du crédit immobilier.

## Sigles utilisés dans ce document

| Sigle ou code | Signification |
|---|---|
| PBIP | Power BI Project : format de rapport fait de fichiers texte, lisibles dans Git |
| PBIR | Format des pages et des visuels dans un projet PBIP (fichiers JSON) |
| TMDL | Format du modèle de données dans un projet PBIP (fichiers texte) |
| DAX | Langage de calcul des mesures Power BI |
| dwh | Data warehouse : la couche de l'entrepôt lue par le rapport |
| Q1 à Q7 | Questions métier de la note de cadrage |
| K01 à K18 | Indicateurs du catalogue des KPI |
| RG | Règle de gestion (conception détaillée) |
| EF | Exigence fonctionnelle (cahier des charges) |
| S1, S2 | 1er et 2e semestre d'une année, par exemple 2022-S2 |

## Contenu du dossier

| Élément | Rôle |
|---|---|
| `observatoire DVF.pbip` | Fichier à ouvrir dans Power BI Desktop |
| `observatoire DVF.Report/` | Pages, visuels, thème et images de fond (PBIR) |
| `observatoire DVF.SemanticModel/` | Tables, relations et mesures (TMDL) |
| `communes_idf.topojson` | Contours des communes d'Île-de-France pour les cartes, produits par le notebook `06_etl/04_contours_communes.ipynb` à partir d'ADMIN EXPRESS (IGN) |

Les fichiers `.pbi/cache.abf` (copie des données) et `.pbi/localSettings.json` (réglages du poste) sont propres à chaque ordinateur : ils ne doivent pas être publiés.

## Ouvrir le rapport

1. Construire l'entrepôt avec les scripts de `06_etl/` et `07_sql/` : la base `observatoire_dvf` doit contenir le schéma `dwh`.
2. Ouvrir `observatoire DVF.pbip` dans Power BI Desktop.
3. Au premier chargement, Power BI demande le mot de passe PostgreSQL (serveur `localhost:5432`, base `observatoire_dvf`). Il se saisit dans Power BI et n'est enregistré dans aucun fichier du dépôt.
4. Cliquer sur « Actualiser » pour charger les données et calculer les tables créées dans Power BI.

## Les pages

| Page | Questions | Ce qu'on y trouve |
|---|---|---|
| Vue d'ensemble | Q1, Q2, Q5 | Prix médian au m², évolution sur un an, nombre de ventes, carte des communes selon la baisse depuis le pic de 2022-S2, courbe des prix, ventes par département, top 10 des plus fortes baisses |
| Fiche commune | Q1, Q5, Q6 | Filtre « Commune › Code postal », phrase de synthèse « En bref », six indicateurs, prix de la commune comparé à son département, prix par nombre de pièces, ventes par trimestre |
| Accessibilité | Q3, Q4, Q6 | Années de revenu pour 60 m², classement des communes selon un budget choisi, communes abordables dont les prix commencent à monter |
| Risque des garanties | Q7 | Taux de rotation, volatilité, dispersion, carte de la rotation, matrice de risque en quatre zones, filtre « Situer une commune », scénarios de baisse de 10, 15 et 20 % appliqués aux garanties fragiles |
| Qualité des données | (contrôle) | Volumes chargés par millésime, ventes écartées par règle, part des prix calculés sur 4 semestres, dates de publication et de chargement |

Une page cachée, « Infobulle commune », s'affiche au survol d'une commune sur les cartes, les nuages de points et le top 10 : nom de la commune, prix au m², évolution sur un an, évolution depuis le pic et nombre de ventes.

Le volet de gauche sert à la navigation entre pages et porte trois filtres communs à toutes les pages : semestre, département et type de bien. Le type de bien se choisit un par un (appartement par défaut), parce que les indicateurs de la conception détaillée sont calculés par type. Deux boutons complètent le volet : « Effacer les filtres » remet tous les filtres à zéro, « Retour » ramène à la page précédente.

## Le modèle de données

Tables lues dans l'entrepôt (schéma `dwh`) :

- `fait_ventes` : une ligne par vente retenue ;
- `dim_commune`, `dim_temps`, `dim_semestre`, `dim_type_bien` : les dimensions ;
- `agg_commune_semestre` et `agg_commune_risque` : les agrégats par commune calculés en SQL ;
- `qualite_millesime` et `qualite_rejets` : les contrôles de chargement.

Tables calculées dans Power BI :

| Table | Rôle |
|---|---|
| `Budget` | Valeurs du filtre de budget de la page Accessibilité, de 100 000 € à 1 000 000 € par pas de 10 000 € |
| `Scénarios choc` | Baisses de 0, 10, 15 et 20 % de la page Risque des garanties |
| `Commune repère` | Liste du filtre « Situer une commune ». Elle n'est reliée à rien : elle colore la commune choisie sur la matrice sans masquer les autres |
| `Code postal` | Un code postal par ligne, relié à sa commune, pour le filtre de la Fiche commune |

Les mesures sont rangées dans la table `Mesures`, en six dossiers : prix et ventes, évolutions, accessibilité, risque des garanties, qualité des données, affichage des cartes. La plupart des mesures portent une description qui renvoie à leur indicateur (K01 à K18) et à leur règle de gestion.

## Règles visibles dans le rapport

- **Seuil de 10 ventes (RG-10).** Un prix n'est affiché que s'il repose sur au moins 10 ventes. Sinon, les cartes indiquent « Données insuffisantes » et les courbes s'interrompent, ce qui arrive souvent pour les maisons dans les petites communes. Une note en bas de chaque page le rappelle.
- **Baisse depuis le pic (RG-19 bis).** L'évolution compare le 2e semestre 2022 au dernier semestre disponible. Chacun des deux prix doit reposer sur au moins 10 ventes dans son propre semestre, sans repli sur une moyenne de 4 semestres.
- **Évolution sur un an.** Elle compare la période choisie à la même période un an plus tôt. Si le filtre Semestre est sur « Tout », elle porte sur le dernier semestre.
- **Garantie fragile (RG-23).** Une commune est fragile si elle fait partie du quart le moins liquide et du quart le plus volatil de son département. Elle apparaît en terracotta sur la matrice.
- **Scénarios de baisse (RG-22).** La baisse retire le même pourcentage du prix partout. La liste des garanties fragiles ne change pas avec le scénario : seules les colonnes « Après choc » bougent.

## Limites à connaître

- **Code postal.** Les ventes sont rattachées à la commune, pas au code postal. Choisir un code postal affiche les chiffres de toute sa commune : le code sert seulement à la retrouver.
- **Zones de la matrice.** Les lignes en pointillés sont les quartiles des communes affichées, alors que la couleur terracotta suit la règle officielle, calculée département par département. Les deux coïncident quand un seul département est sélectionné.
- **Indicateurs de risque.** Ce sont des signaux à l'échelle de la commune. Ils ne donnent pas la valeur d'un bien précis.
- **Bouton « Retour ».** Power BI ne sait pas annuler le dernier filtre : le bouton ramène à la page précédente.
- **Données personnelles.** Le rapport n'affiche que des agrégats par commune ou par département. Aucune vente isolée, aucune adresse et aucune référence cadastrale n'y apparaissent.

## Pistes en dehors du cadrage

Ces deux idées ne font pas partie de la note de cadrage :

- une prévision du prix médian au 2e semestre 2026 par commune, avec un modèle LightGBM comparé à une prévision naïve (le dernier prix connu) ;
- des alertes automatiques avec Power Automate, par exemple quand une commune devient une garantie fragile. Il faudrait d'abord publier le rapport sur le service Power BI, avec une passerelle vers la base PostgreSQL locale.
