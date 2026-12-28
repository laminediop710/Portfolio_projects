# Cahier des charges fonctionnel

**Observatoire des prix immobiliers en Île-de-France à partir des données DVF**

| Élément | Valeur |
|---|---|
| Projet | Observatoire des prix immobiliers (DVF) |
| Phase | Phase 1 : spécifications fonctionnelles |
| Document de référence | Note de cadrage, version 1.3 du 27 décembre 2026 |
| Documents associés | [Catalogue des indicateurs](catalogue_kpi.xlsx), [maquettes du rapport](maquettes/) |
| Rédigé par | Mouhamadou Lamine Diop, Data Analyst BI |
| Version | 1.4 |
| Date | 28 décembre 2026 |
| Statut | À valider par le commanditaire |

> Ce projet est un cas d'étude réalisé pour un portfolio. Le client est fictif, les données sont réelles et publiques.

### Historique des versions

| Version | Date | Modification |
|---|---|---|
| 1.0 | 14/12/2026 | Première version |
| 1.1 | 14/12/2026 | Décisions issues de l'exploration (phase 2) : période et granularité semestrielle (RG-02, RG-14), lignes identiques conservées (RG-07), plancher de 500 €/m² (RG-08), repli sur quatre semestres (RG-10), identifiant de mutation reconstruit (RG-17), rechargement complet (ENF-01). Points ouverts PO-1, PO-2 et PO-4 tranchés. |
| 1.2 | 16/12/2026 | Question Q7 et page « Risque des garanties » (EF-50 à EF-55) : liquidité, volatilité, dispersion des prix et scénarios de baisse (RG-20 à RG-23). Point ouvert PO-5 sur le parc de logements. |
| 1.3 | 27/12/2026 | Points ouverts PO-3 et PO-5 tranchés après le chargement des fichiers de l'INSEE (phase 5). Renvoi à la note de cadrage v1.3. |
| 1.4 | 28/12/2026 | Règle RG-19 bis écrite : elle était appliquée dans le SQL et dans Power BI depuis la phase 5, sans figurer dans ce document. |

### Sigles et codes utilisés

Les sigles et les codes utilisés dans ce document.

| Sigle ou code | Signification |
|---|---|
| DVF | Demandes de valeurs foncières : les ventes immobilières publiées par l'État |
| INSEE | Institut national de la statistique et des études économiques |
| COG | Code officiel géographique : la liste officielle des communes, tenue par l'INSEE |
| Filosofi | Fichier localisé social et fiscal : les revenus par commune, publiés par l'INSEE |
| VEFA | Vente en l'état futur d'achèvement : logement neuf vendu sur plan |
| BI | Business intelligence : analyse de données pour aider à décider |
| DAX | Data analysis expressions : le langage de calcul de Power BI |
| Q1 à Q7 | Questions métier de la note de cadrage |
| K01 à K18 | Indicateurs du catalogue |
| EF | Exigence fonctionnelle : ce que le rapport doit faire |
| ENF | Exigence non fonctionnelle : rapidité, sécurité, qualité |
| RG | Règle de gestion : règle de calcul ou de tri des ventes |
| PO | Point ouvert du cahier des charges |

Le nombre qui suit un code est son numéro : RG-04 est la 4e règle de gestion.

## 1. Objet du document

Ce cahier des charges décrit ce que le rapport Power BI doit faire : les pages, les indicateurs, les filtres et les règles de calcul. Il traduit les sept questions métier de la note de cadrage en exigences vérifiables. Il ne décrit pas la solution technique, qui fera l'objet du document d'architecture (phase 3).

Chaque exigence porte un identifiant (EF pour les exigences fonctionnelles, RG pour les règles de gestion, ENF pour les exigences non fonctionnelles). Ces identifiants seront repris dans les tests de validation et le cahier de recette.

## 2. Rappel du besoin

La direction du crédit immobilier veut suivre le marché immobilier francilien commune par commune, pour mesurer ses risques, cibler sa prospection et conseiller ses clients. Le périmètre couvre les ventes d'appartements et de maisons en Île-de-France du 1er juillet 2021 au 30 juin 2026.

| N° | Question métier | Page qui y répond |
|---|---|---|
| Q1 | Où les prix au m² ont-ils le plus baissé depuis le pic du 2e semestre 2022 ? | Vue d'ensemble, Fiche commune |
| Q2 | Le marché redémarre-t-il, et où ? | Vue d'ensemble |
| Q3 | Combien d'années de revenu faut-il pour acheter 60 m² dans chaque commune ? | Accessibilité |
| Q4 | Quelles communes sont encore abordables mais commencent à monter ? | Accessibilité |
| Q5 | Appartements ou maisons : où se situe la demande ? | Vue d'ensemble, Fiche commune |
| Q6 | Quel budget faut-il pour acheter un logement type dans chaque commune ? | Fiche commune, Accessibilité |
| Q7 | Dans quelles communes un bien est-il une garantie fragile, et que vaudraient les garanties si les prix baissaient de 10, 15 ou 20 % ? | Risque des garanties |

## 3. Exigences communes à toutes les pages

| Id | Exigence |
|---|---|
| EF-01 | Chaque page propose les filtres Semestre, Département et Type de bien (Appartement, Maison). Le filtre Semestre permet aussi de choisir une année complète (2022 à 2025). Les filtres sont synchronisés entre les pages. |
| EF-02 | Les prix sont des médianes, jamais des moyennes. Le nom de l'indicateur le précise (« prix médian »). |
| EF-03 | Un prix n'est affiché que s'il repose sur au moins 10 ventes (règle RG-10). Sinon, il est calculé sur les quatre derniers semestres et signalé par un pictogramme ; s'il reste sous 10 ventes, la mention « Données insuffisantes » s'affiche. |
| EF-04 | L'infobulle de chaque prix indique le nombre de ventes et la période sur lesquels il est calculé. |
| EF-05 | Chaque page indique la date de la dernière publication DVF intégrée et la source des données. |
| EF-06 | Aucune vente n'est affichée à l'adresse ou à la parcelle. Le niveau le plus fin est la commune (ou l'arrondissement pour Paris). |

## 4. Description des pages

Les maquettes de chaque page sont dans le dossier [maquettes](maquettes/).

### 4.1 Vue d'ensemble

Utilisateurs : commanditaire, direction commerciale, équipe risques. Questions : Q1, Q2, Q5.

| Id | Exigence |
|---|---|
| EF-10 | Quatre cartes d'indicateurs en haut de page : prix médian au m², évolution du prix sur un an, nombre de ventes, évolution du nombre de ventes sur un an. |
| EF-11 | Une carte de l'Île-de-France colorée par commune selon l'évolution du prix médian au m² entre le 2e semestre 2022 et le dernier semestre disponible (Q1). |
| EF-12 | Une courbe du nombre de ventes par trimestre, du 3e trimestre 2021 au 2e trimestre 2026, une ligne par département (Q2). |
| EF-13 | Un histogramme du prix médian au m² par département, séparé entre appartements et maisons (Q5). |
| EF-14 | Un tableau des 10 communes où le prix a le plus baissé depuis le 2e semestre 2022, avec le nombre de ventes (Q1). |

### 4.2 Fiche commune

Utilisateurs : conseillers en agence, équipe risques, responsables produits. Questions : Q1, Q5, Q6.

| Id | Exigence |
|---|---|
| EF-20 | Un sélecteur de commune avec recherche par nom ou code postal. |
| EF-21 | L'évolution du prix médian au m² de la commune par semestre, du 2e semestre 2021 au 1er semestre 2026, comparée à celle de son département. |
| EF-22 | Le nombre de ventes par trimestre et la part des maisons dans les ventes (Q5). |
| EF-23 | Un tableau du prix médian d'une vente par nombre de pièces (1, 2, 3, 4, 5 et plus), pour la période sélectionnée (Q6). |
| EF-24 | Le niveau de vie médian de la commune et son indice d'accessibilité (Q3). |

### 4.3 Accessibilité

Utilisateurs : conseillers en agence, direction commerciale. Questions : Q3, Q4, Q6.

| Id | Exigence |
|---|---|
| EF-30 | Un classement des communes selon l'indice d'accessibilité (nombre d'années de revenu pour acheter 60 m²), de la plus accessible à la moins accessible (Q3). |
| EF-31 | Un curseur « Budget » (de 100 000 € à 1 000 000 €, par pas de 10 000 €) et un sélecteur de nombre de pièces. Seules les communes où le prix médian correspondant est inférieur ou égal au budget restent affichées (Q6). |
| EF-32 | Un nuage de points : prix médian au m² en abscisse, évolution sur un an en ordonnée, une bulle par commune. Les communes en rattrapage (RG-12) sont mises en évidence (Q4). |
| EF-33 | Une liste des communes en rattrapage, exportable vers Excel. |

### 4.4 Risque des garanties

Utilisateurs : équipe risques, commanditaire. Question : Q7.

Cette page ne donne pas la valeur d'un bien précis. Elle signale, commune par commune, les marchés où une garantie immobilière se revendrait moins facilement ou à un prix moins sûr, pour orienter la décote prudente appliquée par l'équipe risques.

| Id | Exigence |
|---|---|
| EF-50 | Quatre cartes d'indicateurs en haut de page : taux de rotation des logements, volatilité du prix, dispersion des prix, baisse depuis le pic (K05). |
| EF-51 | Une carte de l'Île-de-France colorée par commune selon le taux de rotation des logements (RG-20). |
| EF-52 | Une matrice de risque : volatilité du prix en abscisse, taux de rotation en ordonnée, une bulle par commune. Le quart « volatile et peu liquide » est mis en évidence (RG-23). |
| EF-53 | Un sélecteur de scénario de baisse (0 %, 10 %, 15 %, 20 %) qui recalcule le prix médian au m² et le prix médian d'une vente de chaque commune après le choc (RG-22). |
| EF-54 | Un tableau des communes classées « garantie fragile » (RG-23), avec leur nombre de ventes, exportable vers Excel. |
| EF-55 | Un rappel visible : les indicateurs sont des signaux à l'échelle de la commune, pas une estimation de la valeur d'un bien. |

### 4.5 Qualité des données

Utilisateurs : commanditaire, équipe data. Cette page permet de vérifier que les chiffres sont fiables.

| Id | Exigence |
|---|---|
| EF-40 | Le nombre de lignes brutes chargées, de mutations reconstruites, de ventes retenues et de lignes rejetées, par millésime. |
| EF-41 | La répartition des mutations rejetées par motif (une règle de gestion par motif), sous forme d'entonnoir. |
| EF-42 | La liste des communes dont certains prix sont calculés sur quatre semestres ou ne sont pas affichés faute de ventes suffisantes. |
| EF-43 | La date de chaque publication DVF intégrée et la date du dernier chargement. |
| EF-44 | Le nombre de communes sans niveau de vie Filosofi, donc sans indice d'accessibilité. |

## 5. Règles de gestion

Ces règles déterminent quelles ventes entrent dans les calculs et comment les indicateurs sont calculés. La version 1.1 intègre les résultats de l'exploration des fichiers bruts (phase 2, [notebook de profilage](../03_exploration/profilage.ipynb)).

### 5.1 Reconstruction des ventes

| Id | Règle |
|---|---|
| RG-17 | Le fichier brut n'a pas d'identifiant de mutation. Une mutation regroupe les lignes qui partagent la date de mutation, la nature de mutation, la valeur foncière, le code département, le code commune et le numéro de disposition. |
| RG-18 | À l'intérieur d'une mutation, un logement répété sur plusieurs lignes (même type, même surface réelle bâtie, même nombre de pièces, même 1er lot) parce qu'il porte sur plusieurs parcelles ou natures de culture n'est compté qu'une fois. Les lignes strictement identiques ne sont pas fusionnées (voir RG-07). |

### 5.2 Sélection des ventes

| Id | Règle |
|---|---|
| RG-01 | Seules les mutations de nature « Vente » sont retenues. Les ventes en l'état futur d'achèvement (VEFA) portent une nature distincte et sont donc écartées. |
| RG-02 | Seules les mutations datées du 1er juillet 2021 au 30 juin 2026 sont retenues. Ces bornes suivent la fenêtre publiée et sont paramétrées. |
| RG-03 | Seules les communes des départements 75, 77, 78, 91, 92, 93, 94 et 95 sont retenues. |
| RG-04 | Une mutation est retenue si elle porte sur exactement un local de type Appartement ou Maison (après RG-18). Les dépendances (garage, cave) vendues avec le logement sont acceptées ; les mutations comprenant plusieurs logements ou un local commercial sont rejetées. |
| RG-05 | La valeur foncière doit être renseignée et strictement positive. |
| RG-06 | La surface réelle bâtie du logement doit être supérieure ou égale à 9 m². |
| RG-07 | Les lignes strictement identiques sont **conservées** : ce sont des biens distincts vendus ensemble sans numéro de lot (12,9 % des lignes). Chacune reçoit un numéro d'occurrence. Le seul doublon interdit est le chargement d'un même fichier deux fois : il est bloqué au chargement. |
| RG-08 | Le prix au m² d'une vente doit être supérieur ou égal à 500 €/m². Les ventes restantes doivent ensuite être comprises entre le 1er et le 99e centile des prix au m² de leur département, de leur type de bien et de leur millésime. En dehors, la vente est rejetée comme valeur aberrante. |
| RG-09 | Toute ligne rejetée est conservée dans une table de rejets avec l'identifiant de la règle qui l'a écartée. |

### 5.3 Calcul des indicateurs

| Id | Règle |
|---|---|
| RG-10 | Un indicateur de prix n'est affiché pour une commune et une période que s'il repose sur au moins 10 ventes. Sous ce seuil, il est calculé sur les quatre derniers semestres glissants et signalé. S'il reste sous 10 ventes, il n'est pas affiché. |
| RG-11 | Prix au m² d'une vente = valeur foncière ÷ surface réelle bâtie. Le prix médian au m² est la médiane de ces valeurs sur le périmètre filtré. |
| RG-12 | Une commune est « en rattrapage » pour une période si son prix médian au m² est inférieur à celui de son département et si l'évolution de ce prix sur un an (RG-14) est supérieure à celle de son département. Les deux périodes comparées doivent respecter RG-10. |
| RG-13 | Indice d'accessibilité = (prix médian au m² × 60) ÷ (médiane du niveau de vie de la commune × 1,5). Le niveau de vie INSEE est exprimé par unité de consommation ; le facteur 1,5 correspond à un couple sans enfant. L'indice se lit en années de revenu du ménage. |
| RG-14 | Les évolutions sur un an comparent un semestre (ou un trimestre) au même semestre (ou trimestre) de l'année précédente. Les comparaisons d'année à année ne portent que sur les années complètes (2022 à 2025). |
| RG-15 | Pour Paris, l'analyse se fait par arrondissement (codes INSEE 75101 à 75120). |
| RG-16 | Le nombre de pièces est regroupé en 5 classes : 1, 2, 3, 4, 5 et plus. |
| RG-19 | Le pic de référence de Q1 est le 2e semestre 2022, semestre où le prix médian au m² des appartements franciliens est le plus haut de la période (5 940 €/m²). |
| RG-19 bis | La baisse depuis le pic compare le prix du 2e semestre 2022 à celui du dernier semestre disponible. Chacun des deux prix doit reposer sur au moins 10 ventes dans son propre semestre : le repli sur quatre semestres de RG-10 ne s'applique pas ici, car il comparerait deux périodes de longueurs différentes. Sinon, la baisse n'est pas affichée. |
| RG-20 | Taux de rotation des logements d'une commune = nombre de ventes retenues sur les deux derniers semestres (un an) ÷ nombre de logements de la commune (recensement INSEE) × 100. Il mesure la liquidité du marché : plus il est élevé, plus un bien se revend facilement. |
| RG-21 | Volatilité du prix d'une commune = écart-type des évolutions semestrielles du prix médian au m² sur la période. Elle n'est calculée que si chaque semestre respecte RG-10 ; sinon, elle n'est pas affichée. Dispersion des prix = (3e quartile - 1er quartile) ÷ médiane des prix au m² de la période sélectionnée, soumise à RG-10. |
| RG-22 | Prix après choc = prix médian × (1 - choc). Le choc est un paramètre choisi parmi 0 %, 10 %, 15 % et 20 %. |
| RG-23 | Une commune est une « garantie fragile » si son taux de rotation est dans le quart le plus bas des communes de son département et si sa volatilité est dans le quart le plus haut. Les communes sans volatilité calculable ne sont pas classées. |

## 6. Exigences non fonctionnelles

| Id | Exigence |
|---|---|
| ENF-01 | Mise à jour : à chaque publication DVF (deux fois par an), la chaîne recharge l'ensemble des fichiers publiés, car chaque publication retire le semestre le plus ancien et peut corriger les précédents. Aucune modification manuelle n'est nécessaire. |
| ENF-02 | Rejouabilité : relancer la chaîne deux fois de suite donne exactement le même résultat. |
| ENF-03 | Performance : chaque page du rapport s'affiche en moins de 5 secondes après un changement de filtre. |
| ENF-04 | Données personnelles : conformément aux conditions d'utilisation de DVF, aucune information permettant d'identifier un vendeur ou un acheteur n'est affichée ni publiée. |
| ENF-05 | Documentation : chaque indicateur est décrit dans le catalogue des indicateurs, et chaque mesure DAX porte le même nom que l'indicateur. |
| ENF-06 | Lisibilité : formats français (séparateur de milliers par espace, virgule décimale, symbole € après le montant). |

## 7. Critères d'acceptation

Le rapport sera accepté si :

- chaque exigence EF de ce document est couverte par au moins un cas de test du cahier de recette, avec un statut OK ;
- les sept questions métier trouvent une réponse lisible dans le rapport ;
- les volumes de ventes s'écartent de moins de 3 % de ceux des DVF géolocalisées d'Etalab sur un échantillon de dix communes ;
- les exigences non fonctionnelles ENF-01 à ENF-06 sont vérifiées.

## 8. Points ouverts et décisions

| N° | Point | Constat de l'exploration (phase 2) | Décision |
|---|---|---|---|
| PO-1 | Le seuil de 10 ventes (RG-10) laisse-t-il assez de communes affichées ? | Paris et la petite couronne sont couverts à plus de 90 %. En grande couronne, seules 15 % (77) à 40 % (91) des communes atteignent 10 ventes d'appartements par an. | Garder 10 ventes, avec repli sur quatre semestres glissants (RG-10). |
| PO-2 | Les centiles 1 et 99 (RG-08) écartent-ils trop ou pas assez de ventes ? | Seuls, ils laissent passer des prix absurdes : à Paris, le 1er centile est sous 100 €/m². | Plancher de 500 €/m² avant les centiles. Le 1er centile parisien remonte à environ 2 400 €/m², pour 2,8 % de ventes écartées. |
| PO-3 | Le revenu Filosofi est-il disponible pour toutes les communes ? | Non vérifiable avec DVF seul. 1 285 communes ou arrondissements ont des ventes retenues. Mesuré en phase 5 : 1 271 ont un revenu Filosofi 2023 ; les 14 autres sont couvertes par le secret statistique et comptent 20 ventes retenues. | **Tranché** : ces 14 communes affichent « non disponible » (EF-44). Leurs ventes restent comptées dans tous les autres indicateurs. |
| PO-4 | Les ventes de logements neufs (VEFA) ont-elles une nature distincte ? | Oui : « Vente en l'état futur d'achèvement », 42 010 ventes d'un seul logement sur la période. | Exclusion confirmée par RG-01. |
| PO-5 | Quel fichier du recensement donne le nombre de logements par commune et arrondissement, dans quelle géographie ? | Mesuré en phase 5 : le recensement 2023 de l'INSEE donne le nombre de logements des 1 285 communes et arrondissements, dans le découpage des communes au 1er janvier 2026, le même que le COG 2026. Il sépare aussi maisons et appartements. | **Tranché** : recensement 2023, dernier millésime disponible par commune, utilisé pour le taux de rotation (RG-20). |
