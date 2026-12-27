# Document d'architecture

**Observatoire des prix immobiliers en Île-de-France à partir des données DVF**

| Élément | Valeur |
|---|---|
| Projet | Observatoire des prix immobiliers (DVF) |
| Phase | Phase 3 : architecture |
| Documents de référence | [Note de cadrage](../01_cadrage/note_de_cadrage.md) v1.3, [cahier des charges](../02_specifications/cahier_des_charges.md) v1.2, [notebook de profilage](../03_exploration/profilage.ipynb) |
| Rédigé par | Mouhamadou Lamine Diop, Data Analyst BI |
| Version | 1.2 |
| Date | 27 décembre 2026 |
| Statut | À valider |

> Ce projet est un cas d'étude réalisé pour un portfolio. Le client est fictif, les données sont réelles et publiques.

### Historique des versions

| Version | Date | Modification |
|---|---|---|
| 1.0 | 23/12/2026 | Première version |
| 1.1 | 27/12/2026 | Notebooks Jupyter à la place des scripts Python et de `run_pipeline.py` (sections 3, 5 et 6) ; fond de carte choisi en phase 4 (PA-1) ; téléchargement à automatiser (PA-3) |
| 1.2 | 27/12/2026 | Notebook `00_telechargement_insee.ipynb` et script `05_staging_insee.sql` ajoutés ; volumes mesurés ; PO-3 et PO-5 tranchés ; PA-3 réglé pour l'INSEE |

### Sigles et codes utilisés

Les sigles et les codes utilisés dans ce document.

| Sigle ou code | Signification |
|---|---|
| DVF | Demandes de valeurs foncières : les ventes immobilières publiées par l'État |
| DGFiP | Direction générale des Finances publiques, qui publie DVF |
| INSEE | Institut national de la statistique et des études économiques |
| Filosofi | Fichier localisé social et fiscal : les revenus par commune, publiés par l'INSEE |
| IGN | Institut national de l'information géographique et forestière |
| IDF | Île-de-France |
| BI | Business intelligence : analyse de données pour aider à décider |
| ETL | Extract, transform, load : extraire, transformer et charger les données |
| SQL | Structured query language : le langage des bases de données |
| DAX | Data analysis expressions : le langage de calcul de Power BI |
| PBIP | Power BI Project : format de rapport fait de fichiers texte |
| dwh | Data warehouse : entrepôt de données, la couche lue par Power BI |
| SHA-256 | Secure hash algorithm : calcule l'empreinte d'un fichier |
| EF | Exigence fonctionnelle : ce que le rapport doit faire |
| ENF | Exigence non fonctionnelle : rapidité, sécurité, qualité |
| RG | Règle de gestion : règle de calcul ou de tri des ventes |
| TI | Test d'intégration : vérifie que les couches s'enchaînent bien |
| PO | Point ouvert du cahier des charges |
| PA | Point ouvert de l'architecture |

Le nombre qui suit un code est son numéro : PO-3 est le 3e point ouvert.

## 1. Objet du document

Le cahier des charges dit **ce que** le rapport doit faire. Ce document dit **comment** les données vont des fichiers publiés par l'État jusqu'au rapport Power BI : les étapes du flux, les outils, l'organisation de la base et du code, et la façon de relancer la chaîne.

Il ne détaille pas encore les tables colonne par colonne ni les requêtes SQL : c'est l'objet de la conception détaillée (phase 4). Dans le cycle en V, ce document sera vérifié par les tests d'intégration (phase 7), listés en section 9.

## 2. Vue d'ensemble du flux

```mermaid
flowchart LR
    A["Sources open data<br/>DVF DGFiP, INSEE"] -->|"1. Téléchargement"| B["data/raw/<br/>fichiers zip"]
    B -->|"2. Chargement<br/>notebook, filtre IDF"| C[("raw<br/>texte brut")]
    C -->|"3. Nettoyage<br/>SQL"| D[("staging<br/>typé, ventes reconstruites")]
    D -->|"règles RG-01 à RG-08"| R[("staging.rejets<br/>motif de rejet")]
    D -->|"4. Modélisation<br/>SQL"| E[("dwh<br/>modèle en étoile")]
    E -->|"5. Import"| F["Power BI<br/>rapport de 5 pages"]
    E -.->|"tests phase 8"| G["Contrôles<br/>Etalab, DVF+"]
```

La chaîne compte cinq étapes, toujours exécutées dans le même ordre :

| Étape | Ce qui se passe | Outil | Résultat |
|---|---|---|---|
| 1. Téléchargement | Récupération des six fichiers DVF et des fichiers INSEE | Notebook Python pour l'INSEE ; à la main pour DVF pour l'instant (PA-3) | Fichiers zip et csv dans `data/raw/` |
| 2. Chargement | Lecture des fichiers en texte, sans conversion ; seules les lignes des 8 départements franciliens sont gardées | Notebook Python | Schéma `raw` de PostgreSQL |
| 3. Nettoyage | Conversion des types, code INSEE, reconstruction des ventes, application des règles de gestion | SQL | Schéma `staging`, avec la table des rejets |
| 4. Modélisation | Construction des tables de faits et de dimensions | SQL | Schéma `dwh` |
| 5. Restitution | Import des tables du `dwh` dans Power BI, calcul des indicateurs en DAX | Power BI | Rapport de cinq pages |

## 3. Choix techniques

| Besoin | Choix | Pourquoi | Option écartée |
|---|---|---|---|
| Stocker et transformer les données | PostgreSQL, installé en local | Gratuit, standard en entreprise, gère sans difficulté 2,4 millions de lignes. Les transformations restent lisibles en SQL. | Tout faire dans Power Query : les règles seraient dispersées dans le rapport et difficiles à tester |
| Charger les fichiers | Notebook Python (pandas pour la lecture par morceaux, psycopg pour l'écriture dans PostgreSQL) | La lecture par morceaux de 500 000 lignes a déjà été validée dans le notebook de profilage | Charger les fichiers nationaux complets : 20 millions de lignes, dont 88 % hors périmètre |
| Nettoyer et modéliser | Scripts SQL numérotés, exécutés dans l'ordre | Chaque règle de gestion devient une requête qu'on peut lire, tester et relier à son identifiant RG | Un outil ETL graphique comme Talend : plus lourd à installer et moins lisible sur GitHub |
| Lancer la chaîne | Un notebook par couche, numéroté, lancé avec « Exécuter tout » | Le code, les explications et les résultats des contrôles se lisent au même endroit. Chaque notebook reconstruit sa couche de zéro (ENF-01, ENF-02) | Un script Python unique : une seule commande, mais on ne voit ni les étapes ni les résultats sur GitHub. Un orchestrateur comme Airflow : disproportionné pour deux mises à jour par an |
| Restituer | Power BI Desktop, mode Import, enregistré au format PBIP | L'import garantit des pages rapides (ENF-03) ; le format PBIP est fait de fichiers texte qu'on peut versionner sur GitHub | Le mode DirectQuery : chaque clic interrogerait PostgreSQL, pages plus lentes |
| Versionner | Git et GitHub | Code, SQL et rapport versionnés ; données exclues par `.gitignore` | |

## 4. Organisation de la base PostgreSQL

La base `observatoire_dvf` est découpée en trois schémas, un par couche. Chaque couche ne lit que la couche précédente.

### 4.1 Couche `raw` : les données telles que publiées

- Une table `raw.dvf` qui reçoit les lignes franciliennes des six fichiers, **toutes les colonnes en texte**, sans aucune transformation. On y ajoute seulement le nom du fichier d'origine et un numéro de ligne.
- Une table par référentiel INSEE : `raw.cog_communes`, `raw.cog_mouvements`, `raw.filosofi`, `raw.populations`, `raw.logements`.
- Une table `raw.journal_chargement` qui garde, pour chaque fichier chargé, son nom, sa taille, son empreinte (hash SHA-256), son nombre de lignes et la date de chargement.

Garder le brut intact permet de rejouer toute la suite sans retélécharger, et de prouver d'où vient chaque chiffre.

### 4.2 Couche `staging` : les données nettoyées

- `staging.dvf_lignes` : les colonnes utiles converties dans leur type (dates, montants avec virgule décimale, surfaces), le code INSEE reconstruit (RG-15) et le numéro d'occurrence des lignes identiques (RG-07). Les colonnes d'adresse et cadastrales ne sont pas reprises (ENF-04).
- `staging.mutations` : une ligne par vente reconstruite (RG-17), avec sa composition (nombre de logements, de dépendances, de locaux commerciaux) après fusion des logements répétés (RG-18).
- `staging.ventes_retenues` : les ventes qui passent toutes les règles RG-01 à RG-08, avec leur prix au m² (RG-11).
- `staging.rejets` : chaque vente écartée, avec l'identifiant de la règle qui l'a écartée (RG-09). Elle alimente l'entonnoir de la page Qualité des données (EF-41).
- Les référentiels INSEE typés et contrôlés.

### 4.3 Couche `dwh` : l'entrepôt lu par Power BI

Un modèle en étoile, dont le détail sera fixé en phase 4 :

- une table de faits **ventes** (une ligne par vente retenue : prix, surface, prix au m², nombre de pièces) ;
- une dimension **commune** (code INSEE, nom, département, niveau de vie Filosofi, population, nombre de logements) ;
- une dimension **temps** (date, trimestre, semestre, année) ;
- une dimension **type de bien** (appartement, maison) ;
- une table d'agrégats **commune × semestre × type de bien** pour les calculs qui demandent un historique complet : repli sur quatre semestres (RG-10), volatilité (RG-21), taux de rotation (RG-20), garantie fragile (RG-23) ;
- une table **qualité** pour la page Qualité des données (volumes par millésime, dates des publications).

La table de faits ne contient ni adresse, ni parcelle, ni lot : le grain le plus fin visible dans le rapport reste la commune (EF-06).

## 5. Organisation du code dans le dépôt

```
06_etl/
    00_telechargement_insee.ipynb     étape 1 pour les fichiers de l'INSEE
    01_base_et_chargement_raw.ipynb   création de la base, étape 2 et tests de la couche raw
    02_staging.ipynb                  étape 3 et tests de la couche staging
    03_dwh.ipynb                      étape 4 et tests de la couche dwh
07_sql/
    00_schemas.sql         création des schémas raw, staging, dwh
    05_staging_insee.sql   communes, communes fusionnées, revenus, populations, logements
    10_staging_lignes.sql
    20_staging_mutations.sql
    30_staging_regles.sql  RG-01 à RG-09
    40_dwh_dimensions.sql
    50_dwh_faits.sql
    60_dwh_agregats.sql
08_powerbi/
    Observatoire_DVF.pbip  rapport au format projet
.env.exemple               modèle de fichier de connexion, sans mot de passe
```

Les transformations restent dans les scripts SQL. Chaque notebook exécute ceux de sa couche, dans l'ordre des numéros, puis affiche ses contrôles. La liste des fichiers et les paramètres sont au début du premier notebook. Le mot de passe de la base reste dans un fichier `.env` exclu de Git ; seul un modèle vide est publié.

## 6. Mise à jour et rejouabilité

**Rechargement complet (ENF-01).** Chaque publication DVF retire le semestre le plus ancien et peut corriger les précédents. À chaque mise à jour, la chaîne vide les trois couches et recharge tous les fichiers publiés. Avec 2,4 millions de lignes, ce rechargement complet reste court et évite toute erreur d'ajout partiel.

**Même résultat à chaque relance (ENF-02).** Les scripts ne dépendent ni de l'ordre de lecture des lignes, ni de la date du jour. Les bornes de période (RG-02) et la liste des fichiers sont des paramètres, regroupés au début des notebooks.

**Pas de double chargement (RG-07).** Avant de charger un fichier, le notebook inscrit son empreinte au journal de chargement. La base refuse une empreinte déjà vue dans le même lancement. Les lignes identiques à l'intérieur d'un fichier, elles, sont conservées.

**Procédure de mise à jour** (deux fois par an) :

1. télécharger les nouveaux fichiers dans `data/raw/` ;
2. mettre à jour la liste des fichiers, les nombres de lignes attendus et les bornes de période au début des notebooks ;
3. exécuter en entier les notebooks 01, 02 puis 03 ;
4. actualiser le rapport dans Power BI Desktop.

## 7. Données personnelles et sécurité

- Les fichiers bruts et la base restent sur le poste local ; ils ne sont jamais publiés (ENF-04).
- Les colonnes d'adresse et cadastrales sont abandonnées dès la couche `staging` : elles n'atteignent ni l'entrepôt ni Power BI.
- Le rapport n'affiche que des agrégats à la commune ou au département.
- Les identifiants de connexion sont stockés dans `.env`, exclu de Git.

## 8. Volumétrie attendue

D'après le profilage (phase 2) :

| Table | Lignes attendues |
|---|---|
| `raw.dvf` | 2 410 074 |
| `staging.mutations` | 975 499 |
| `staging.ventes_retenues` | 645 564 |
| `staging.rejets` | 329 935 |
| `dwh` dimension commune | 1 285 communes et arrondissements |

Ces volumes serviront de valeurs de référence aux tests d'intégration.

## 9. Tests d'intégration prévus (phase 7)

Chaque test vérifie qu'une étape transmet correctement les données à la suivante.

| Id | Test | Résultat attendu |
|---|---|---|
| TI-01 | Nombre de lignes de `raw.dvf` par fichier | Égal au nombre de lignes franciliennes du fichier source |
| TI-02 | Rechargement d'un fichier déjà chargé | Refusé, avec un message clair |
| TI-03 | Lignes `raw` → `staging.dvf_lignes` | Aucune ligne perdue |
| TI-04 | Mutations = ventes retenues + rejets | L'égalité est exacte |
| TI-05 | Chaque rejet porte un identifiant de règle | Aucun rejet sans motif |
| TI-06 | Chaque vente du `dwh` trouve sa commune et son semestre | Aucune clé orpheline |
| TI-07 | Deux exécutions successives des trois notebooks | Contenu des tables identique (ENF-02) |
| TI-08 | Totaux Power BI comparés aux totaux SQL du `dwh` | Écart nul |
| TI-09 | Absence des colonnes d'adresse dans `dwh` et dans Power BI | Aucune colonne sensible (ENF-04) |

## 10. Points ouverts

| N° | Point | Décision attendue |
|---|---|---|
| PA-1 | Contours des communes pour la carte (EF-11, EF-51) : Power BI a besoin d'un fond de carte par code INSEE | **Tranché en phase 4** : contours ADMIN EXPRESS de l'IGN, convertis en TopoJSON (conception détaillée, section 5.8) |
| PA-2 | Version de PostgreSQL et de Python installées sur le poste | À noter dans le README en phase 10 |
| PA-3 | Les fichiers sont téléchargés à la main, alors que la note de cadrage demande une chaîne relancée de zéro sans intervention manuelle | **Fait pour l'INSEE** (`00_telechargement_insee.ipynb`). À faire pour les six fichiers DVF avant la fin de la phase 5 |
| PO-3 | Couverture du revenu Filosofi (repris du cahier des charges) | **Tranché en phase 5** : 1 271 communes sur 1 285 (conception détaillée, section 4.9) |
| PO-5 | Fichier du recensement pour le nombre de logements (repris du cahier des charges) | **Tranché en phase 5** : recensement 2023, toutes les communes couvertes (conception détaillée, section 4.9) |

## 11. Validation

| Rôle | Nom | Date et visa |
|---|---|---|
| Commanditaire | Responsable du marché du crédit immobilier | |
| Data Analyst BI | Mouhamadou Lamine Diop | |
