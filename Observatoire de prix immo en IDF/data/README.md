# data/

## Sigles utilisés

Les sigles et les codes utilisés dans ce document.

| Sigle ou code | Signification |
|---|---|
| DVF | Demandes de valeurs foncières : les ventes immobilières publiées par l'État |
| DGFiP | Direction générale des Finances publiques, qui publie DVF |
| INSEE | Institut national de la statistique et des études économiques |
| Filosofi | Fichier localisé social et fiscal : les revenus par commune, publiés par l'INSEE |
| PO | Point ouvert du cahier des charges |

Le nombre qui suit un code est son numéro : PO-5 est le 5e point ouvert.

Ce dossier reste vide sur GitHub : les fichiers DVF contiennent des données personnelles et ne sont jamais publiés. Les fichiers bruts sont téléchargés dans `data/raw/` par le notebook de profilage, puis par les scripts de `06_etl/`.

| Source | Rôle dans le projet | Lien |
|---|---|---|
| DVF brut (DGFiP) | Source principale | https://www.data.gouv.fr/datasets/demandes-de-valeurs-foncieres |
| DVF géolocalisées (Etalab) | Contrôle (phase 8) et coordonnées pour la carte | https://www.data.gouv.fr/datasets/demandes-de-valeurs-foncieres-geolocalisees |
| DVF+ open data (Cerema) | Second point de contrôle | https://www.data.gouv.fr/fr/datasets/dvf-open-data/ |
| Filosofi 2023 (INSEE) | Niveau de vie médian par commune | https://www.insee.fr/fr/statistiques/8984752 |
| Code officiel géographique 2026 (INSEE) | Dimension commune | https://www.insee.fr/fr/information/8740222 |
| Populations légales (INSEE) | Population des communes | À préciser en phase 5 |
| Recensement de la population, logements (INSEE) | Nombre de logements par commune, pour le taux de rotation | À préciser en phase 5 (PO-5) |

Fichiers DVF utilisés (publication de décembre 2026) : `valeursfoncieres-2021-s2`, `2022`, `2023`, `2024`, `2025` et `2026-s1`, soit du 1er juillet 2021 au 30 juin 2026.
