# Observatoire des prix immobiliers en Île-de-France (DVF)

Entrepôt PostgreSQL et rapport Power BI construits à partir des fichiers bruts DVF de la DGFiP. Ils montrent l'évolution des prix au m² et l'accessibilité des communes d'Île-de-France entre le 2e semestre 2021 et le 1er semestre 2026.

**Client fictif** : la direction du crédit immobilier d'une banque régionale. Elle veut savoir où les prix montent ou baissent, quelles communes restent accessibles pour un ménage au revenu médian, et où un bien financé serait une garantie fragile (marché peu liquide ou prix volatils).

> Projet en cours : phases 0 à 5 terminées, phase 6 (tests unitaires) faite. Ce README sera complété en phase 10 (architecture, captures, résultats, procédure de relance).

## Sigles et codes utilisés

Les sigles et les codes utilisés dans les documents du projet.

| Sigle ou code | Signification |
|---|---|
| DVF | Demandes de valeurs foncières : les ventes immobilières publiées par l'État |
| DGFiP | Direction générale des Finances publiques, qui publie DVF |
| BI | Business intelligence : analyse de données pour aider à décider |
| KPI | Key performance indicator : indicateur clé |
| SQL | Structured query language : le langage des bases de données |
| PBIP | Power BI Project : format de rapport fait de fichiers texte |
| dwh | Data warehouse : entrepôt de données, la couche lue par Power BI |
| Q1 à Q7 | Questions métier de la note de cadrage |
| K01 à K18 | Indicateurs du catalogue |
| EF | Exigence fonctionnelle : ce que le rapport doit faire |
| ENF | Exigence non fonctionnelle : rapidité, sécurité, qualité |
| RG | Règle de gestion : règle de calcul ou de tri des ventes |
| CH | Règle technique du chargement (couche raw) |
| ST | Règle technique de la couche staging |
| TU | Test unitaire : vérifie une seule règle sur un petit cas. La lettre donne la couche : R pour raw, S pour staging, D pour dwh, P pour les mesures de Power BI |
| TI | Test d'intégration : vérifie que les couches s'enchaînent bien |
| PO | Point ouvert du cahier des charges |
| PA | Point ouvert de l'architecture |
| PC | Point ouvert de la conception détaillée |

Le nombre qui suit un code est son numéro : TU-S04 est le 4e test unitaire de la couche staging.

## Premiers chiffres de l'exploration

- 2 410 074 lignes DVF brutes en Île-de-France, regroupées en 975 499 mutations.
- 650 993 ventes d'un seul logement retenues après les règles de gestion (66,7 % des mutations).
- Prix médian des appartements franciliens : pic à 5 940 €/m² au 2e semestre 2022, creux à 5 421 €/m² au 2e semestre 2024, 5 667 €/m² au 1er semestre 2026.

Ces chiffres sont provisoires : ils seront recalculés dans l'entrepôt et contrôlés contre les DVF géolocalisées d'Etalab (phase 8).

## Organisation du dépôt

| Dossier | Phase | Contenu | État |
|---|---|---|---|
| [`01_cadrage/`](01_cadrage/) | 0 | [Note de cadrage](01_cadrage/note_de_cadrage.md) | Fait |
| [`02_specifications/`](02_specifications/) | 1 | [Cahier des charges](02_specifications/cahier_des_charges.md), [catalogue des KPI](02_specifications/catalogue_kpi.xlsx), [maquettes](02_specifications/maquettes/) | Fait |
| [`03_exploration/`](03_exploration/) | 2 | [Notebook de profilage](03_exploration/profilage.ipynb), [dictionnaire de données](03_exploration/dictionnaire_donnees.xlsx) | Fait |
| [`04_architecture/`](04_architecture/) | 3 | [Document d'architecture](04_architecture/architecture.md) : schéma du flux, choix techniques, organisation de la base | Fait |
| [`05_conception/`](05_conception/) | 4 | [Conception détaillée](05_conception/conception_detaillee.md) : tables, règles de gestion et tests ; [schéma du modèle en étoile](05_conception/modele_etoile_dwh.png) | Fait |
| [`06_etl/`](06_etl/) | 5 | Notebooks de téléchargement et de chargement, couche par couche (raw, staging, dwh) et contours des communes | Fait |
| [`07_sql/`](07_sql/) | 5 | Transformations SQL raw → staging → dwh | Fait |
| [`08_powerbi/`](08_powerbi/) | 5 | [Rapport Power BI](08_powerbi/README.md) au format PBIP : cinq pages et une infobulle | Fait |
| [`09_tests/`](09_tests/) | 6 à 8 | [Tests unitaires](09_tests/README.md) : 42 tests, chaque règle de gestion couverte ; tests d'intégration et de validation à venir | Phase 6 faite |
| `10_recette/` | 9 | Cahier de recette | À faire |
| `data/` | | Vide sur GitHub (voir [data/README.md](data/README.md)) | |

## Données personnelles

DVF contient des données personnelles. Le rapport n'affiche que des agrégats (commune, département), jamais une vente isolée, et les fichiers bruts ne sont pas publiés. Aucune adresse, aucun nom de rue ni aucune référence cadastrale n'apparaît dans le dépôt : ces colonnes sont profilées sans exemple de valeur, puis abandonnées dès la couche de nettoyage.
