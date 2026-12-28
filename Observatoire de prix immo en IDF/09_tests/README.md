# Tests

Ce dossier contient les tests du projet. La phase 6 porte sur les tests unitaires. Les tests d'intégration (phase 7) et de validation (phase 8) seront ajoutés ensuite.

## Sigles et codes utilisés

| Sigle ou code | Signification |
|---|---|
| DVF | Demandes de valeurs foncières : les ventes immobilières publiées par l'État |
| RG | Règle de gestion : règle de calcul ou de tri des ventes, définie dans le cahier des charges |
| TU | Test unitaire : vérifie une seule règle sur un petit cas. La lettre donne la couche : R pour raw, S pour staging, D pour dwh, P pour les mesures de Power BI |
| TI | Test d'intégration : vérifie que les couches s'enchaînent bien (phase 7) |
| CH | Règle technique du chargement des fichiers (conception détaillée, section 3.6) |
| ENF | Exigence non fonctionnelle du cahier des charges, par exemple la rejouabilité (ENF-02) |
| PC | Point de la conception détaillée, par exemple le rattachement des communes fusionnées (PC-2) |
| raw, staging, dwh | Les trois couches de la base : données brutes, données nettoyées, entrepôt lu par Power BI |
| dwh | Data warehouse : entrepôt de données |
| DAX | Data analysis expressions : le langage de calcul de Power BI |
| SQL | Structured query language : le langage des bases de données |

Le nombre qui suit un code est son numéro : TU-S12 est le 12e test unitaire de la couche staging.

## Contenu

| Fichier | Contenu |
|---|---|
| [`01_tests_unitaires.ipynb`](01_tests_unitaires.ipynb) | Les 42 tests unitaires du projet, et la règle de gestion vérifiée par chacun |

## Phase 6 : tests unitaires

La conception détaillée prévoyait 27 tests unitaires. Ils tournent à la fin des notebooks de la phase 5, et tous passent. En reliant chaque test à une règle du cahier des charges, il restait des règles sans aucun test : RG-02, RG-05, RG-06, RG-08b, RG-09, RG-11, RG-12, RG-13, RG-16, RG-19 bis, RG-20, RG-22 et RG-23. Quinze tests ont donc été ajoutés.

| Couche | Tests | Méthode |
|---|---|---|
| raw | TU-R01 à TU-R08 | Phase 5, notebook `01_base_et_chargement_raw` |
| staging | TU-S01 à TU-S11 | Phase 5, notebook `02_staging` : ventes inventées dans un schéma provisoire |
| staging | TU-S12 à TU-S18 | Ajoutés en phase 6, même méthode |
| dwh | TU-D01 à TU-D08 | Phase 5, notebook `03_dwh` |
| dwh | TU-D09 à TU-D13 | Ajoutés en phase 6 : chaque règle est recalculée avec pandas sur toutes les lignes, puis comparée au SQL |
| Power BI | TU-P01 à TU-P03 | Ajoutés en phase 6 : valeurs attendues calculées en SQL, à comparer à l'écran |

Chaque règle de gestion, de RG-01 à RG-23 avec RG-08a, RG-08b et RG-19 bis, est vérifiée par au moins un test. Le notebook affiche ce tableau de couverture à la fin.

## Lancer les tests

1. Faire tourner les notebooks de la phase 5 (`06_etl/01` à `03`), qui remplissent la base.
2. Ouvrir `01_tests_unitaires.ipynb` et tout exécuter. Il lit le même fichier `.env` que la phase 5 et ne modifie aucune table : les ventes inventées vont dans un schéma provisoire, effacé à la fin.
3. Pour TU-P01 à TU-P03, ouvrir le rapport Power BI avec les réglages indiqués dans le notebook, comparer les valeurs affichées au tableau attendu, puis noter le résultat dans la cellule `VERIFIE_DANS_POWER_BI`.

## Limites

- Les 27 tests de la phase 5 ne sont pas relancés : le notebook relit leur dernier résultat enregistré. Les relancer reconstruit les couches, ce qui prend plusieurs minutes. Pour cela, il faut réexécuter le notebook de la phase 5 concerné.
- Les trois tests Power BI se vérifient à la main, à l'écran. La comparaison automatique des totaux de Power BI et du SQL est prévue en phase 7 (TI-08).
