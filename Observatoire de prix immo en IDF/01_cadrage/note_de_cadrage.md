# Note de cadrage

**Observatoire des prix immobiliers en Île-de-France à partir des données DVF**

| Élément | Valeur |
|---|---|
| Projet | Observatoire des prix immobiliers (DVF) |
| Phase | Phase 0 : cadrage |
| Commanditaire | Direction du crédit immobilier d'une banque régionale (client fictif) |
| Rédigé par | Mouhamadou Lamine Diop, Data Analyst BI |
| Version | 1.3 |
| Date | 27 décembre 2026 |
| Statut | À valider par le commanditaire |

> Ce projet est un cas d'étude réalisé pour un portfolio. Le client est fictif, les données sont réelles et publiques.

### Historique des versions

| Version | Date | Modification |
|---|---|---|
| 1.0 | 14/12/2026 | Première version |
| 1.1 | 14/12/2026 | Mise à jour après l'exploration des données (phase 2) : période du 2e semestre 2021 au 1er semestre 2026, analyse par semestre, pic de référence au 2e semestre 2022, sources DVF+ et populations légales ajoutées, rechargement complet à chaque publication |
| 1.2 | 16/12/2026 | Angle « risque des garanties » : distinction valeur vénale et valeur hypothécaire, question Q7 (liquidité, volatilité, scénarios de baisse), cinquième page du rapport, source INSEE sur le parc de logements, pistes d'évolution (DPE, Géorisques, copropriétés) |
| 1.3 | 27/12/2026 | Source du fond de carte : contours des communes de l'IGN à la place des coordonnées des DVF géolocalisées d'Etalab, qui servent seulement aux contrôles (décision PA-1, phase 4) |

### Sigles et codes utilisés

Les sigles et les codes utilisés dans ce document.

| Sigle ou code | Signification |
|---|---|
| DVF | Demandes de valeurs foncières : les ventes immobilières publiées par l'État |
| DGFiP | Direction générale des Finances publiques, qui publie DVF |
| INSEE | Institut national de la statistique et des études économiques |
| COG | Code officiel géographique : la liste officielle des communes, tenue par l'INSEE |
| Filosofi | Fichier localisé social et fiscal : les revenus par commune, publiés par l'INSEE |
| IGN | Institut national de l'information géographique et forestière |
| VEFA | Vente en l'état futur d'achèvement : logement neuf vendu sur plan |
| DPE | Diagnostic de performance énergétique |
| ADEME | Agence de l'environnement et de la maîtrise de l'énergie, aujourd'hui Agence de la transition écologique |
| LTV | Loan to value : montant du prêt divisé par la valeur du bien |
| BI | Business intelligence : analyse de données pour aider à décider |
| ETL | Extract, transform, load : extraire, transformer et charger les données |
| SQL | Structured query language : le langage des bases de données |
| Q1 à Q7 | Questions métier de la note de cadrage |
| PA | Point ouvert de l'architecture |

Le nombre qui suit un code est son numéro : PA-1 est le 1er point ouvert de l'architecture.

## 1. Contexte

Depuis 2022, la hausse des taux d'intérêt a freiné le marché immobilier francilien. Les volumes de ventes ont baissé et les prix ont reculé dans de nombreuses communes, à des rythmes très différents d'un territoire à l'autre.

La direction du crédit immobilier de la banque n'a pas aujourd'hui de vue consolidée du marché commune par commune. Les équipes risques, commerciales et les conseillers en agence s'appuient sur des indices nationaux ou départementaux, trop larges pour décider où prospecter, mesurer la valeur des biens financés ou conseiller un client sur son budget.

Pour une banque, un bien financé est aussi une garantie. La question n'est pas seulement de savoir à quel prix il se vendrait aujourd'hui (valeur vénale), mais combien la banque pourrait en récupérer si elle devait le revendre dans quelques années, sur un marché moins favorable (valeur hypothécaire, plus prudente). Cette valeur dépend de la tendance des prix, de leur volatilité et de la liquidité du marché local : un bien situé dans une commune où les ventes sont nombreuses et les prix stables se revend plus facilement, et vaut donc plus en garantie. La réglementation prudentielle impose en outre de réévaluer régulièrement le portefeuille de garanties.

L'État publie en open data les fichiers DVF (Demandes de valeurs foncières), qui recensent les ventes immobilières des cinq dernières années à partir des actes notariés. Ces données permettent de construire cette vue, à condition de les nettoyer et de les structurer.

## 2. Commanditaire et utilisateurs

Le commanditaire est le responsable du marché du crédit immobilier. Il porte la demande, arbitre les priorités et prononce la recette finale.

| Utilisateur | Ce qu'il doit décider | Questions concernées |
|---|---|---|
| Équipe risques | Suivre la valeur des biens qui garantissent les prêts et appliquer une décote prudente là où le marché est fragile | Q1, Q7 |
| Direction commerciale | Choisir où concentrer la prospection | Q2, Q4 |
| Responsables produits | Adapter les offres de prêt selon le type de bien | Q5 |
| Conseillers en agence | Dire à un client ce qui est réaliste avec son budget | Q3, Q6 |

## 3. Objectifs

Le besoin, tel que formulé par le commanditaire : « Nous voulons un tableau de bord, mis à jour à chaque nouvelle publication des données DVF, qui nous montre l'état du marché immobilier francilien commune par commune, pour mieux mesurer nos risques, cibler notre prospection et conseiller nos clients. »

Le projet devra :

- construire une base de données fiable des ventes de logements en Île-de-France, du 1er juillet 2021 au 30 juin 2026, à partir des fichiers bruts ;
- calculer des indicateurs de prix, de volume, d'accessibilité et de risque (liquidité, volatilité, scénarios de baisse) à l'échelle de la commune ;
- les mettre à disposition dans un rapport Power BI adapté à chaque type d'utilisateur ;
- permettre une mise à jour simple à chaque nouvelle publication des données (deux fois par an).

## 4. Questions métier

Les sept questions ci-dessous ont été recueillies auprès des utilisateurs. Le rapport final devra répondre à chacune ; elles serviront de base au cahier de recette.

| N° | Question | Utilisateur | Indicateur prévu |
|---|---|---|---|
| Q1 | Où les prix au m² ont-ils le plus baissé depuis le pic du 2e semestre 2022 ? | Équipe risques | Prix médian au m² par commune, 2e semestre 2022 et dernier semestre disponible, écart en % |
| Q2 | Le marché redémarre-t-il, et où ? | Direction commerciale | Nombre de ventes par trimestre et par département, évolution sur un an |
| Q3 | Combien d'années de revenu faut-il pour acheter 60 m² dans chaque commune ? | Conseillers | (Prix médian au m² × 60) ÷ revenu annuel d'un couple au niveau de vie médian de la commune |
| Q4 | Quelles communes sont encore abordables mais commencent à monter ? | Direction commerciale | Prix au m² sous la médiane du département et hausse sur un an supérieure à celle du département |
| Q5 | Appartements ou maisons : où se situe la demande ? | Responsables produits | Prix médian et nombre de ventes par type de bien et par département |
| Q6 | Quel budget faut-il pour acheter un logement type dans chaque commune ? | Conseillers | Prix médian d'une vente par commune et par nombre de pièces, avec filtre par budget |
| Q7 | Dans quelles communes un bien est-il une garantie fragile, et que vaudraient les garanties si les prix baissaient de 10, 15 ou 20 % ? | Équipe risques | Taux de rotation des logements (liquidité), volatilité et dispersion des prix, prix médian après un choc de baisse |

## 5. Périmètre

### Inclus

- **Territoire** : les 8 départements d'Île-de-France (75, 77, 78, 91, 92, 93, 94, 95), à l'échelle de la commune et des arrondissements de Paris.
- **Période** : ventes signées du 1er juillet 2021 au 30 juin 2026, soit dix semestres complets. C'est la fenêtre publiée par la DGFiP en décembre 2026 : l'année 2021 n'est couverte que pour son second semestre, et 2026 pour son premier.
- **Granularité temporelle** : le semestre (et le trimestre pour les volumes). Les comparaisons annuelles ne portent que sur les années complètes, de 2022 à 2025.
- **Biens** : appartements et maisons.
- **Transactions** : ventes classiques portant sur un seul logement.

### Exclu

- les terrains, locaux commerciaux, dépendances seules et biens agricoles ;
- les échanges, adjudications, expropriations et ventes en l'état futur d'achèvement (VEFA) ;
- l'Alsace, la Moselle et Mayotte, absents de DVF (et de toute façon hors périmètre) ;
- l'analyse à l'adresse ou à la parcelle : le rapport reste au niveau de la commune ;
- la prévision des prix futurs, et l'estimation automatique de la valeur d'un bien précis ;
- les données propres aux emprunteurs (revenus, apport, taux d'effort, LTV des prêts), qui ne sont pas publiques.

### Pistes d'évolution

Un banquier regarde aussi des critères que DVF ne contient pas. Ils pourront enrichir une version ultérieure, à l'échelle de la commune :

- la performance énergétique (base DPE de l'ADEME), qui pèse sur la valeur des logements classés F et G ;
- les risques naturels (Géorisques) : zones inondables, retrait-gonflement des argiles, anciennes carrières ;
- l'état des copropriétés (Registre national des copropriétés) ;
- la proximité des gares, dont celles du Grand Paris Express.

## 6. Sources de données

| Source | Producteur | Usage dans le projet |
|---|---|---|
| DVF, fichiers bruts | DGFiP, sur data.gouv.fr | Source principale : les ventes immobilières |
| DVF géolocalisées | Etalab, sur data.gouv.fr | Contrôle des résultats (tests de validation) |
| DVF+ open data | Cerema, sur data.gouv.fr | Second point de contrôle des résultats |
| Filosofi 2023 | INSEE | Niveau de vie médian par commune (Q3) |
| Code officiel géographique 2026 | INSEE | Référentiel des communes, départements et régions |
| Contours des communes, ADMIN EXPRESS | IGN | Fond de carte du rapport : une couleur par commune et par arrondissement de Paris |
| Populations légales | INSEE | Population des communes (dimension commune) |
| Recensement de la population, logements | INSEE | Nombre de logements par commune, pour mesurer la liquidité du marché (Q7) |

Les sources de contrôle ne sont jamais chargées dans l'entrepôt : elles servent uniquement à vérifier que la chaîne de traitement donne des résultats cohérents.

## 7. Livrables

- la présente note de cadrage ;
- un cahier des charges avec le catalogue des indicateurs et les maquettes du rapport ;
- un notebook de profilage et un dictionnaire de données ;
- une base PostgreSQL en trois couches (données brutes, données nettoyées, entrepôt) ;
- les scripts ETL et SQL, documentés et rejouables ;
- un rapport Power BI de cinq pages : vue d'ensemble, fiche commune, accessibilité, risque des garanties, qualité des données ;
- les plans et résultats de tests, et un cahier de recette ;
- un dépôt GitHub avec un README qui permet de relancer le projet.

## 8. Démarche et planning

Le projet suit un cycle en V : chaque étape de conception a son étape de test correspondante. Une phase d'exploration des données est ajoutée avant la conception, car les règles de gestion dépendent de la structure réelle des fichiers.

| Phase | Contenu | Durée | Validée par |
|---|---|---|---|
| 0 | Cadrage | 2 à 3 jours | Recette (phase 9) |
| 1 | Spécifications fonctionnelles | 3 jours | Tests de validation (phase 8) |
| 2 | Exploration des données brutes | 3 à 4 jours | Dictionnaire de données |
| 3 | Architecture | 1 à 2 jours | Tests d'intégration (phase 7) |
| 4 | Conception détaillée et règles de gestion | 3 jours | Tests unitaires (phase 6) |
| 5 | Réalisation (ETL, SQL, Power BI) | 2 semaines | |
| 6 à 9 | Tests unitaires, d'intégration, de validation, recette | 1 semaine | |
| 10 | Documentation et mise en ligne | 2 jours | |

Durée totale estimée : 5 à 6 semaines à temps partiel.

## 9. Contraintes

**Données personnelles.** Les fichiers DVF sont issus d'actes notariés. Les conditions d'utilisation interdisent toute ré-identification des personnes, même indirecte. Le rapport n'affiche donc que des agrégats (commune, département) et aucune vente isolée avec son adresse. Les fichiers bruts ne sont pas publiés sur GitHub.

**Mise à jour des données.** DVF est publié deux fois par an, sur cinq années glissantes. Chaque publication retire le semestre le plus ancien, en ajoute un nouveau et peut corriger les semestres déjà publiés. La chaîne recharge donc tous les fichiers à chaque publication, plutôt que d'ajouter seulement le dernier.

**Outils.** PostgreSQL, Python pour l'ETL, SQL, Power BI, Excel pour la documentation et la recette.

## 10. Risques

| Risque | Impact | Parade |
|---|---|---|
| Ventes de plusieurs biens à un prix global qui faussent le prix au m² | Élevé | Ne garder que les ventes d'un seul logement ; documenter la règle |
| Valeurs aberrantes (prix symboliques, parts de biens, erreurs de saisie) | Élevé | Plancher de 500 €/m², puis exclusion hors des centiles 1 et 99 par département, type de bien et millésime ; tracer chaque rejet |
| Lignes strictement identiques prises à tort pour des doublons (12,9 % des lignes) | Élevé | Ne pas les supprimer : ce sont des biens distincts vendus ensemble. Les numéroter, et empêcher seulement le double chargement d'un fichier |
| Aucun identifiant de mutation dans le fichier brut | Moyen | Reconstruire la mutation avec la date, la nature, la valeur foncière, la commune et le numéro de disposition |
| Clé de jointure commune différente entre DVF et l'INSEE | Moyen | Reconstruire le code INSEE ; tests unitaires dédiés (Corse, arrondissements de Paris) |
| Fenêtre glissante : 2021 et 2026 ne sont couverts qu'à moitié | Moyen | Analyse par semestre ; comparaisons annuelles limitées aux années complètes |
| Petites communes avec très peu de ventes (grande couronne) | Moyen | Seuil de 10 ventes ; sous ce seuil, calcul sur les quatre derniers semestres, signalé dans le rapport |
| Revenu Filosofi absent pour certaines communes (secret statistique, géographie différente du COG 2026) | Moyen | Contrôle de couverture en phase 5 ; afficher « non disponible » plutôt qu'une valeur nulle |
| Indicateurs de risque mal interprétés comme une estimation de la valeur d'un bien précis | Moyen | Les présenter comme des signaux à l'échelle de la commune ; le rapport le rappelle sur la page Risque |
| Volatilité calculée sur trop peu de ventes (petites communes) | Moyen | Ne la calculer que pour les communes qui atteignent 10 ventes sur chaque semestre de la période |
| Revenus Filosofi (2023) décalés par rapport aux prix de 2025 et 2026 | Faible | Le signaler dans le rapport ; l'indicateur reste comparable entre communes |

## 11. Critères de réussite

- le rapport répond aux sept questions métier, vérifié dans le cahier de recette ;
- les volumes de ventes s'écartent de moins de 3 % des données Etalab sur un échantillon de dix communes ;
- toute la chaîne se relance de zéro sans intervention manuelle et donne le même résultat ;
- chaque ligne exclue des calculs est tracée avec son motif.

## 12. Validation

La note de cadrage est validée lorsque le commanditaire a confirmé le périmètre, les questions métier et les critères de réussite.

| Rôle | Nom | Date et visa |
|---|---|---|
| Commanditaire | Responsable du marché du crédit immobilier | |
| Data Analyst BI | Mouhamadou Lamine Diop | |
