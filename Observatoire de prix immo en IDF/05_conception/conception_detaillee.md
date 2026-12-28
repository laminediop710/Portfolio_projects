# Conception détaillée

**Observatoire des prix immobiliers en Île-de-France à partir des données DVF**

| Élément | Valeur |
|---|---|
| Projet | Observatoire des prix immobiliers (DVF) |
| Phase | Phase 4 : conception détaillée |
| Documents de référence | [Cahier des charges](../02_specifications/cahier_des_charges.md) v1.4, [dictionnaire de données](../03_exploration/dictionnaire_donnees.xlsx), [document d'architecture](../04_architecture/architecture.md) v1.1 |
| Rédigé par | Mouhamadou Lamine Diop, Data Analyst BI |
| Version | 1.5 |
| Date | 28 décembre 2026 |
| Statut | À valider |

> Ce projet est un cas d'étude réalisé pour un portfolio. Le client est fictif, les données sont réelles et publiques.

### Historique des versions

| Version | Date | Modification |
|---|---|---|
| 0.1 | 27/12/2026 | Couche `raw` : tables, colonnes, clés et règles de chargement |
| 0.2 | 27/12/2026 | Couche `staging` : typage, reconstruction des ventes, règles de gestion, rejets, référentiels |
| 1.0 | 27/12/2026 | Couche `dwh` : modèle en étoile, agrégats, tables de qualité, répartition SQL et DAX des indicateurs, décision sur la carte (PA-1) |
| 1.1 | 27/12/2026 | Script de création de la couche `raw` complété et commenté (section 3.7) |
| 1.2 | 27/12/2026 | Notebooks à la place des scripts Python, comme dans l'architecture v1.1 (sections 3.1, 3.6 et 4.4) ; renvoi à la note de cadrage mise à jour (section 5.8) |
| 1.3 | 27/12/2026 | Fichiers de l'INSEE choisis et chargés (sections 3.1, 3.5, 3.8 et 4.7) ; rattachement des communes fusionnées ; points PO-3, PO-5, PC-1 et PC-2 tranchés ; volumes mesurés |
| 1.4 | 27/12/2026 | Couche `dwh` réalisée (section 5) : volumes mesurés, taux de rotation précisé (5.5), noms des départements, contrôle des médianes avec pandas |
| 1.5 | 28/12/2026 | Phase 6 : 15 tests unitaires ajoutés pour les règles qui n'en avaient pas (sections 4.10, 5.9 et 5.10), dont les trois mesures calculées par Power BI |

### Sigles et codes utilisés

Les sigles et les codes utilisés dans ce document.

| Sigle ou code | Signification |
|---|---|
| DVF | Demandes de valeurs foncières : les ventes immobilières publiées par l'État |
| INSEE | Institut national de la statistique et des études économiques |
| COG | Code officiel géographique : la liste officielle des communes, tenue par l'INSEE |
| Filosofi | Fichier localisé social et fiscal : les revenus par commune, publiés par l'INSEE |
| IGN | Institut national de l'information géographique et forestière |
| CGI | Code général des impôts |
| BI | Business intelligence : analyse de données pour aider à décider |
| SQL | Structured query language : le langage des bases de données |
| DAX | Data analysis expressions : le langage de calcul de Power BI |
| dwh | Data warehouse : entrepôt de données, la couche lue par Power BI |
| SHA-256 | Secure hash algorithm : calcule l'empreinte d'un fichier |
| UTF-8 | Unicode transformation format : encodage qui gère les accents |
| S1, S2 | 1er et 2e semestre d'une année |
| T1 à T4 | Les quatre trimestres d'une année |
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

## 1. Objet du document

Le document d'architecture a fixé le plan général : trois couches dans PostgreSQL (`raw`, `staging`, `dwh`) et cinq étapes. Ce document descend d'un niveau : pour chaque table, il donne ses colonnes, leur type, sa clé et la règle qui la remplit. C'est la base des scripts de la phase 5 et des tests unitaires de la phase 6.

Le document est rédigé couche par couche :

| Section | Couche | État |
|---|---|---|
| 3 | `raw` : les données telles que publiées | Rédigée |
| 4 | `staging` : les données nettoyées et les règles de gestion | Rédigée |
| 5 | `dwh` : le modèle en étoile lu par Power BI | Rédigée |

## 2. Conventions

- **Noms** : tables et colonnes en minuscules, mots séparés par `_`, sans accent (`date_mutation`, `valeur_fonciere`).
- **Couche `raw`** : toutes les colonnes venues des fichiers sont en `text`, vides compris. Aucune conversion à ce stade : une conversion ratée ne doit jamais faire disparaître une valeur avant qu'on l'ait vue.
- **Colonnes techniques** : elles commencent par `_` (`_id_chargement`, `_num_ligne`) pour qu'on les distingue au premier coup d'œil des colonnes du fichier.
- **Clés** : chaque table a une clé primaire. Dans `raw`, c'est toujours le couple (fichier, numéro de ligne), qui identifie une ligne de façon unique et stable.

## 3. Couche `raw`

### 3.1 Vue d'ensemble

| Table | Contenu | Lignes attendues | Rechargée à chaque lancement |
|---|---|---|---|
| `raw.lancement` | Un enregistrement par exécution du chargement (notebook `01_base_et_chargement_raw.ipynb`) | 1 de plus à chaque lancement | Non, historique conservé |
| `raw.journal_chargement` | Un enregistrement par fichier chargé | 11 par lancement (6 DVF, 5 INSEE) | Non, historique conservé |
| `raw.dvf` | Les lignes franciliennes des six fichiers DVF | 2 410 074 | Oui |
| `raw.cog_communes` | Le code officiel géographique 2026 | 37 496 (toute la France) | Oui |
| `raw.cog_mouvements` | Les fusions et changements de nom des communes | 13 734 (toute la France) | Oui |
| `raw.filosofi` | Le niveau de vie médian par commune, année 2023 | 1 286 | Oui |
| `raw.populations` | Les populations de référence 2025 par commune | 3 858 (3 par commune) | Oui |
| `raw.logements` | Le nombre de logements par commune, recensement 2023 | 5 144 (4 par commune) | Oui |

Les deux premières tables gardent l'historique : on peut ainsi savoir quand et avec quels fichiers chaque version de l'entrepôt a été construite (EF-43). Les cinq autres sont vidées puis rechargées à chaque lancement (ENF-01).

### 3.2 `raw.lancement`

Une ligne par exécution de la chaîne.

| Colonne | Type | Obligatoire | Description |
|---|---|---|---|
| `id_lancement` | `integer`, identité | Oui | Clé primaire, numérotée automatiquement |
| `debut` | `timestamptz` | Oui | Début de l'exécution |
| `fin` | `timestamptz` | Non | Fin de l'exécution, vide tant qu'elle tourne |
| `statut` | `text` | Oui | `en cours`, `terminé` ou `échec` |
| `message` | `text` | Non | Message d'erreur en cas d'échec |

### 3.3 `raw.journal_chargement`

Une ligne par fichier chargé. C'est cette table qui empêche de charger deux fois le même fichier (RG-07).

| Colonne | Type | Obligatoire | Description |
|---|---|---|---|
| `id_chargement` | `integer`, identité | Oui | Clé primaire |
| `id_lancement` | `integer` | Oui | Lancement concerné, référence `raw.lancement` |
| `source` | `text` | Oui | `dvf`, `cog`, `filosofi`, `populations` ou `logements` |
| `fichier` | `text` | Oui | Nom du fichier, par exemple `valeursfoncieres-2022.txt.zip` |
| `millesime` | `text` | Non | Pour DVF : `2021-S2`, `2022`… `2026-S1` |
| `taille_octets` | `bigint` | Oui | Taille du fichier |
| `empreinte_sha256` | `char(64)` | Oui | Empreinte du fichier : deux fichiers identiques ont la même |
| `lignes_lues` | `integer` | Oui | Lignes lues dans le fichier (toute la France pour DVF) |
| `lignes_chargees` | `integer` | Oui | Lignes écrites dans la table `raw` (Île-de-France seulement pour DVF) |
| `debut`, `fin` | `timestamptz` | Oui | Horaires du chargement |

**Contrainte** : le couple (`id_lancement`, `empreinte_sha256`) est unique. Si le même fichier apparaît deux fois dans la liste d'un lancement, par exemple sous deux noms différents, le second chargement est refusé avec un message clair (test TI-02).

### 3.4 `raw.dvf`

Une ligne par ligne des fichiers DVF, pour les huit départements franciliens (RG-03 est appliquée dès le chargement, comme décidé dans l'architecture). Les 43 colonnes du fichier sont reprises dans leur ordre d'origine, en `text`, suivies de trois colonnes techniques.

**Clé primaire** : (`_id_chargement`, `_num_ligne`).

**Colonnes techniques**

| Colonne | Type | Description |
|---|---|---|
| `_id_chargement` | `integer` | Chargement d'origine, référence `raw.journal_chargement` |
| `_millesime` | `text` | Millésime du fichier, recopié pour simplifier les requêtes |
| `_num_ligne` | `integer` | Numéro de la ligne dans le fichier national, en comptant à partir de 1 après l'en-tête |

Le numéro de ligne est celui du fichier **national**, avant le filtre sur l'Île-de-France. On peut donc toujours retrouver une ligne dans le fichier d'origine. Il sert aussi, en `staging`, à numéroter les lignes identiques dans un ordre qui ne change jamais d'un lancement à l'autre (RG-07, ENF-02).

**Colonnes du fichier**

| N° | Colonne dans le fichier | Colonne dans `raw.dvf` | Reprise en `staging` |
|---|---|---|---|
| 1 | Identifiant de document | `identifiant_document` | Non (toujours vide) |
| 2 | Reference document | `reference_document` | Non (toujours vide) |
| 3 à 7 | 1 Articles CGI … 5 Articles CGI | `articles_cgi_1` … `articles_cgi_5` | Non (toujours vides) |
| 8 | No disposition | `no_disposition` | Oui, clé de mutation (RG-17) |
| 9 | Date mutation | `date_mutation` | Oui |
| 10 | Nature mutation | `nature_mutation` | Oui (RG-01) |
| 11 | Valeur fonciere | `valeur_fonciere` | Oui (RG-05, RG-11) |
| 12 | No voie | `no_voie` | Non, adresse |
| 13 | B/T/Q | `btq` | Non, adresse |
| 14 | Type de voie | `type_voie` | Non, adresse |
| 15 | Code voie | `code_voie` | Non, adresse |
| 16 | Voie | `voie` | Non, adresse |
| 17 | Code postal | `code_postal` | Oui, recherche par code postal (EF-20) |
| 18 | Commune | `commune` | Oui |
| 19 | Code departement | `code_departement` | Oui |
| 20 | Code commune | `code_commune` | Oui, pour reconstruire le code INSEE (RG-15) |
| 21 | Prefixe de section | `prefixe_section` | Non, référence cadastrale |
| 22 | Section | `section` | Non, référence cadastrale |
| 23 | No plan | `no_plan` | Non, référence cadastrale |
| 24 | No Volume | `no_volume` | Non |
| 25 | 1er lot | `lot_1` | Oui, mais seulement dans `staging` (voir 3.6) |
| 26 | Surface Carrez du 1er lot | `surface_carrez_lot_1` | Oui, contrôle de la surface |
| 27 à 34 | 2eme lot … Surface Carrez du 5eme lot | `lot_2`, `surface_carrez_lot_2` … `lot_5`, `surface_carrez_lot_5` | Non |
| 35 | Nombre de lots | `nombre_lots` | Oui |
| 36 | Code type local | `code_type_local` | Oui |
| 37 | Type local | `type_local` | Oui (RG-04) |
| 38 | Identifiant local | `identifiant_local` | Non (toujours vide) |
| 39 | Surface reelle bati | `surface_reelle_bati` | Oui (RG-06, RG-11) |
| 40 | Nombre pieces principales | `nombre_pieces_principales` | Oui (RG-16) |
| 41 | Nature culture | `nature_culture` | Oui |
| 42 | Nature culture speciale | `nature_culture_speciale` | Non (vide à 97 %) |
| 43 | Surface terrain | `surface_terrain` | Oui |

Les colonnes d'adresse et cadastrales restent dans `raw.dvf`, qui ne quitte jamais le poste local : `raw` garde le fichier tel que publié. Elles s'arrêtent là.

### 3.5 Tables des référentiels INSEE

Elles suivent le même principe que `raw.dvf` : les colonnes du fichier en `text`, dans leur ordre d'origine, puis `_id_chargement` et `_num_ligne`, avec la clé primaire (`_id_chargement`, `_num_ligne`).

Pour `raw.cog_communes`, le fichier des communes du COG 2026 comporte les colonnes `TYPECOM`, `COM`, `REG`, `DEP`, `CTCD`, `ARR`, `TNCC`, `NCC`, `NCCENR`, `LIBELLE`, `CAN` et `COMPARENT`, reprises en minuscules. Il est chargé pour toute la France : le filtre sur l'Île-de-France se fera en `staging`, ce qui permet de vérifier qu'aucune commune de DVF n'est absente du référentiel.

`raw.cog_mouvements` reprend de la même façon le fichier des mouvements de communes depuis 1943 (14 colonnes). Il sert à rattacher les communes fusionnées (PC-2).

Les trois autres fichiers viennent de l'API de l'INSEE. Ils sont en format « long » : une ligne donne une seule valeur, et les autres colonnes disent de quoi il s'agit. On garde les communes (`COM`) et arrondissements (`ARM`) d'Île-de-France, et seulement les lignes utiles :

| Table | Jeu de données INSEE | Lignes gardées |
|---|---|---|
| `raw.filosofi` | `DS_FILOSOFI_CC`, 2023 | `FILOSOFI_MEASURE` = `MED_SL` (niveau de vie médian) |
| `raw.populations` | `DS_POPULATIONS_REFERENCE`, 2025 | Les trois populations : `PMUN` municipale, `PCAP` comptée à part, `PTOT` totale |
| `raw.logements` | `DS_RP_LOGEMENT_PRINC`, 2023 | `RP_MEASURE` = `DWELLINGS`, année 2023, toutes les autres colonnes à `_T` (total) sauf `TDW`, le type de logement |

Chaque fichier donne 1 286 codes : les 1 285 communes et arrondissements du projet, plus la ville de Paris entière (75056), écartée en `staging`.

### 3.6 Règles de chargement

| Id | Règle |
|---|---|
| CH-01 | Avant de charger un fichier, le notebook calcule son empreinte SHA-256. Si la même empreinte existe déjà pour le lancement en cours, la base refuse le fichier (RG-07). |
| CH-02 | L'en-tête de chaque fichier DVF doit contenir exactement les 43 noms de colonnes attendus, dans l'ordre. Sinon, le chargement s'arrête : un changement de format doit être vu, pas absorbé en silence. |
| CH-03 | Le fichier est lu par morceaux de 500 000 lignes, en texte, séparateur `|`, encodage UTF-8, sans transformer les valeurs vides. |
| CH-04 | Seules les lignes dont `code_departement` vaut 75, 77, 78, 91, 92, 93, 94 ou 95 sont écrites dans `raw.dvf` (RG-03). Les autres sont seulement comptées dans `lignes_lues`. |
| CH-05 | Au début de chaque lancement, les tables `raw.dvf` et des référentiels sont vidées. `raw.lancement` et `raw.journal_chargement` ne sont jamais vidées. |
| CH-06 | Un lancement qui échoue passe au statut `échec`, avec le message d'erreur. Les couches `staging` et `dwh` ne sont alors pas reconstruites : Power BI garde les données du dernier lancement réussi. |

**Note sur `lot_1`.** Le numéro du 1er lot n'est pas une adresse, mais il sert à distinguer deux logements d'une même vente (RG-18). Il est donc repris dans `staging` pour cette seule règle, puis abandonné : il n'entre jamais dans le `dwh` ni dans Power BI. Le document d'architecture (section 4.2) sera précisé en ce sens.

### 3.7 Script de création

Le script complet et commenté est dans `07_sql/00_schemas.sql`, publié avec la phase 5. Il crée les trois schémas, les deux tables de suivi et `raw.dvf`. Il crée aussi les cinq tables de l'INSEE. Extrait, la table qui bloque le double chargement :

```sql
CREATE TABLE IF NOT EXISTS raw.journal_chargement (
    id_chargement     integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    -- REFERENCES = clé étrangère : le lancement doit exister dans raw.lancement
    id_lancement      integer NOT NULL REFERENCES raw.lancement,
    -- Origine du fichier : dvf, cog, filosofi, populations ou logements
    source            text NOT NULL,
    -- Nom du fichier, ex. valeursfoncieres-2022.txt.zip
    fichier           text NOT NULL,
    -- Pour DVF seulement : 2021-S2, 2022, ... 2026-S1
    millesime         text,
    taille_octets     bigint NOT NULL,
    -- Empreinte SHA-256 : deux fichiers au contenu identique ont la même,
    -- même s'ils portent des noms différents
    empreinte_sha256  char(64) NOT NULL,
    -- Lignes lues dans le fichier (France entière pour DVF)
    lignes_lues       integer NOT NULL,
    -- Lignes écrites dans raw (Île-de-France seulement pour DVF)
    lignes_chargees   integer NOT NULL,
    debut             timestamptz NOT NULL,
    fin               timestamptz NOT NULL,
    -- Dans un même lancement, une empreinte ne peut apparaître qu'une fois :
    -- PostgreSQL refuse le second chargement du même fichier (CH-01)
    UNIQUE (id_lancement, empreinte_sha256)
);
```

### 3.8 Tests unitaires prévus pour cette couche (phase 6)

| Id | Test | Résultat attendu |
|---|---|---|
| TU-R01 | Nombre de lignes de `raw.dvf` par millésime | Égal aux comptages du profilage (311 530 pour 2021-S2 … 203 570 pour 2026-S1) |
| TU-R02 | Départements présents dans `raw.dvf` | Exactement les 8 départements franciliens |
| TU-R03 | Fichier dont l'en-tête a une colonne en moins | Chargement refusé (CH-02) |
| TU-R04 | Même fichier listé deux fois | Second chargement refusé (CH-01) |
| TU-R05 | Une valeur avec virgule décimale, par exemple `124000,00` | Recopiée à l'identique dans `raw.dvf` |
| TU-R06 | Clé (`_id_chargement`, `_num_ligne`) | Aucun doublon |
| TU-R07 | Nombre de lignes des cinq tables de l'INSEE | Égal aux nombres de la section 3.1 |
| TU-R08 | Arrondissements dans les trois fichiers statistiques | Les 20 arrondissements de Paris |

## 4. Couche `staging`

### 4.1 Vue d'ensemble

La couche `staging` transforme le brut en données propres, dans cet ordre :

1. **typer** chaque ligne DVF : vraies dates, vrais nombres, code INSEE reconstruit (`staging.dvf_lignes`) ;
2. **reconstruire les ventes** : regrouper les lignes en mutations et décrire leur contenu (`staging.mutations`) ;
3. **appliquer les règles de gestion**, une par une, et noter pour chaque mutation la première règle qui l'écarte ;
4. **séparer** les ventes retenues (`staging.ventes_retenues`) et les rejets (`staging.rejets`) ;
5. **préparer les référentiels** : communes, codes postaux, revenus, populations, logements.

| Table | Grain (une ligne =) | Lignes attendues |
|---|---|---|
| `staging.dvf_lignes` | une ligne de `raw.dvf` | 2 410 074 |
| `staging.mutations` | une vente reconstruite | 975 499 |
| `staging.ventes_retenues` | une vente d'un seul logement qui passe toutes les règles | 645 564 |
| `staging.rejets` | une vente écartée | 329 935 |
| `staging.communes` | une commune ou un arrondissement d'Île-de-France | 1 285 |
| `staging.passage_communes` | un ancien code de commune | 2 |
| `staging.codes_postaux` | un couple commune et code postal | 1 313 |
| `staging.revenus` | une commune | 1 271 |
| `staging.populations`, `staging.logements` | une commune | 1 285 |

Toutes ces tables sont vidées et reconstruites à chaque lancement (ENF-01).

### 4.2 `staging.dvf_lignes`

Une ligne par ligne de `raw.dvf` : aucune ligne n'est perdue à cette étape (test TI-03). Seules les colonnes utiles sont reprises, dans leur vrai type. Les colonnes d'adresse et cadastrales ne passent pas (ENF-04).

**Clé primaire** : (`_id_chargement`, `_num_ligne`), la même que dans `raw.dvf`.

| Colonne | Type | Source et règle |
|---|---|---|
| `_id_chargement`, `_num_ligne` | `integer` | Recopiées de `raw.dvf` |
| `millesime` | `text` | `_millesime` |
| `date_mutation` | `date` | `date_mutation`, lue au format JJ/MM/AAAA |
| `nature_mutation` | `text` | Recopiée |
| `valeur_fonciere` | `numeric(15,2)` | Virgule remplacée par un point ; vide devient NULL |
| `no_disposition` | `integer` | `000001` devient 1 |
| `code_departement` | `char(2)` | Recopié |
| `code_commune` | `char(3)` | Complété à gauche par des zéros : `1` devient `001` |
| `code_insee` | `char(5)` | `code_departement` + `code_commune` (RG-15). Paris donne directement les arrondissements, de 75101 à 75120 |
| `commune` | `text` | Libellé du fichier, gardé pour contrôle |
| `code_postal` | `char(5)` | Recopié ; vide devient NULL |
| `type_local` | `text` | Recopié ; vide devient NULL (parcelle sans local) |
| `code_type_local` | `smallint` | Converti |
| `surface_reelle_bati` | `integer` | Converti ; vide devient NULL |
| `nombre_pieces` | `smallint` | `nombre_pieces_principales` converti |
| `lot_1` | `text` | Recopié. Sert seulement à RG-18, n'ira pas plus loin (voir 3.6) |
| `surface_carrez_lot_1` | `numeric(8,2)` | Virgule remplacée par un point |
| `nombre_lots` | `integer` | Converti |
| `nature_culture` | `text` | Recopiée |
| `surface_terrain` | `integer` | Convertie |
| `occurrence` | `integer` | Numéro de la ligne parmi ses jumelles strictement identiques (RG-07), voir ci-dessous |
| `id_mutation` | `bigint` | Identifiant de la vente reconstruite (RG-17), voir ci-dessous |
| `anomalie` | `text` | Liste des conversions qui ont échoué sur la ligne, vide sinon |

**Conversion qui échoue (ST-01).** Si une valeur ne peut pas être convertie (une date impossible, un texte dans un nombre), la colonne reçoit NULL et le nom de la colonne est ajouté à `anomalie`. La ligne est gardée : c'est ensuite une règle de gestion qui l'écartera si besoin, avec son motif. Le profilage n'a trouvé aucun cas de ce genre, mais la règle protège des futures publications.

**Numéro d'occurrence (ST-02, RG-07).** Dans un même fichier, les lignes dont les 43 colonnes sont strictement identiques sont numérotées 1, 2, 3… dans l'ordre de leur `_num_ligne`. Une ligne unique reçoit 1. Comme le numéro de ligne ne change pas, le résultat est le même à chaque lancement (ENF-02).

**Identifiant de mutation (ST-03, RG-17).** Les lignes qui partagent la même date, la même nature, la même valeur foncière, le même code INSEE et le même numéro de disposition forment une mutation. Chaque groupe reçoit un numéro, attribué dans l'ordre de ces cinq colonnes : là encore, le même groupe reçoit le même numéro à chaque lancement. Une valeur foncière vide compte comme une valeur à part entière : les lignes sans prix sont regroupées entre elles, puis écartées par RG-05.

### 4.3 `staging.mutations`

Une ligne par vente reconstruite. Elle décrit ce que contient la vente, puis note la règle qui l'écarte, s'il y en a une.

**Clé primaire** : `id_mutation`.

| Colonne | Type | Calcul |
|---|---|---|
| `id_mutation` | `bigint` | Voir ST-03 |
| `millesime`, `date_mutation`, `nature_mutation`, `valeur_fonciere`, `code_departement`, `code_insee` | | Communs à toutes les lignes de la mutation |
| `nb_lignes` | `integer` | Nombre de lignes de la mutation |
| `nb_logements` | `integer` | Nombre de logements distincts (appartements et maisons), après RG-18 |
| `nb_dependances` | `integer` | Nombre de lignes « Dépendance » |
| `nb_locaux_commerciaux` | `integer` | Nombre de lignes « Local industriel. commercial ou assimilé » |
| `composition` | `text` | Une des cinq catégories du profilage : `un seul logement`, `plusieurs logements`, `logement et local commercial`, `dépendances ou locaux sans logement`, `terrain sans local` |
| `regle_rejet` | `text` | Identifiant de la première règle qui écarte la mutation (voir 4.4), vide si elle est retenue |

**Logements distincts (ST-04, RG-18).** Un logement est identifié, à l'intérieur de sa mutation, par son type, sa surface réelle bâtie, son nombre de pièces, son 1er lot et son numéro d'occurrence. Les lignes qui partagent ces six valeurs décrivent le même logement répété sur plusieurs parcelles : elles ne comptent qu'une fois. Le numéro d'occurrence empêche de fusionner deux logements différents décrits par des lignes identiques.

### 4.4 Application des règles de gestion

Les règles s'appliquent dans l'ordre du tableau. Une mutation écartée par une règle n'est plus testée par les suivantes : elle garde ainsi un seul motif de rejet, et l'entonnoir de la page Qualité des données (EF-41) se lit de haut en bas sans double compte.

| Ordre | Règle | Condition pour rester | Motif noté dans `regle_rejet` |
|---|---|---|---|
| 1 | RG-02 | `date_mutation` entre le 1er juillet 2021 et le 30 juin 2026 (bornes fixées au début du notebook `02_staging.ipynb`) | `RG-02` |
| 2 | RG-01 | `nature_mutation` = « Vente » | `RG-01` |
| 3 | RG-04 | `composition` = « un seul logement » | `RG-04` |
| 4 | RG-05 | `valeur_fonciere` renseignée et strictement positive | `RG-05` |
| 5 | RG-06 | `surface_reelle_bati` du logement d'au moins 9 m² | `RG-06` |
| 6 | RG-08a | prix au m² d'au moins 500 € | `RG-08a` |
| 7 | RG-08b | prix au m² entre le 1er et le 99e centile de son groupe (département, type de bien, millésime), centiles calculés sur les ventes encore retenues après l'étape 6 | `RG-08b` |

RG-03 (Île-de-France) est déjà appliquée au chargement. Le prix au m² vaut `valeur_fonciere / surface_reelle_bati` (RG-11). Les centiles sont calculés avec la fonction `percentile_cont` de PostgreSQL, qui interpole entre deux valeurs, comme pandas dans le notebook.

**Pourquoi deux motifs pour RG-08.** Le plancher de 500 €/m² et les centiles n'écartent pas les mêmes ventes : les premières sont des valeurs manifestement fausses, les secondes des valeurs extrêmes. Les séparer rend l'entonnoir plus parlant.

### 4.5 `staging.ventes_retenues`

Une ligne par vente qui passe toutes les règles. C'est la seule table que lira la couche `dwh` pour les ventes.

**Clé primaire** : `id_mutation`.

| Colonne | Type | Calcul |
|---|---|---|
| `id_mutation` | `bigint` | Clé |
| `millesime` | `text` | |
| `date_mutation` | `date` | |
| `annee` | `smallint` | Année de la date |
| `semestre` | `text` | `2022-S1` pour janvier à juin, `2022-S2` pour juillet à décembre (RG-14) |
| `trimestre` | `text` | `2022-T1` … `2022-T4` (EF-12, EF-22) |
| `code_departement` | `char(2)` | |
| `code_insee` | `char(5)` | Commune actuelle, après rattachement des communes fusionnées (PC-2) |
| `code_insee_dvf` | `char(5)` | Code d'origine dans DVF, gardé pour contrôle |
| `type_local` | `text` | Appartement ou Maison |
| `surface_reelle_bati` | `integer` | Surface du logement |
| `nombre_pieces` | `smallint` | |
| `classe_pieces` | `text` | `1`, `2`, `3`, `4`, `5 et plus` (RG-16) ou `non renseigné` (PC-1) |
| `valeur_fonciere` | `numeric(15,2)` | Prix de la vente |
| `prix_m2` | `numeric(10,2)` | RG-11 |
| `surface_carrez_lot_1` | `numeric(8,2)` | Gardée pour le contrôle de cohérence des surfaces |

Le profilage a retenu 650 993 ventes avec la règle RG-08 sans plancher. Avec le plancher de 500 €/m² décidé ensuite, il en reste **645 564**, mesurées en phase 5. Ce chiffre sert de référence aux tests.

### 4.6 `staging.rejets`

Une ligne par mutation écartée (RG-09).

| Colonne | Type | Description |
|---|---|---|
| `id_mutation` | `bigint` | Clé primaire |
| `regle` | `text` | `RG-02`, `RG-01`, `RG-04`, `RG-05`, `RG-06`, `RG-08a` ou `RG-08b` |
| `millesime`, `code_departement`, `nature_mutation`, `composition` | `text` | Pour analyser les rejets par année, département et type de vente |

**Contrôle d'égalité (TI-04)** : nombre de mutations = ventes retenues + rejets, à l'unité près.

### 4.7 Référentiels

**`staging.communes`**, construite à partir du COG 2026 : une ligne par commune des départements 77 à 95 (type `COM`) et par arrondissement de Paris (type `ARM`, codes 75101 à 75120). La commune « Paris » elle-même (75056) n'est pas reprise, puisque l'analyse se fait par arrondissement (RG-15).

| Colonne | Type | Source |
|---|---|---|
| `code_insee` | `char(5)` | `com`, clé primaire |
| `nom` | `text` | `libelle` |
| `code_departement` | `char(2)` | `dep` (pour Paris : 75) |
| `code_region` | `char(2)` | `reg` (11 pour l'Île-de-France) |

**`staging.codes_postaux`** : les couples (code INSEE, code postal) distincts trouvés dans `staging.dvf_lignes`, avec le code actuel pour les communes fusionnées. Une commune peut avoir plusieurs codes postaux, et un code postal plusieurs communes : cette table permet la recherche par code postal de la fiche commune (EF-20).

**`staging.revenus`, `staging.populations`, `staging.logements`** : une ligne par code INSEE, avec respectivement le niveau de vie médian, la population municipale et le nombre de logements (total, maisons, appartements), plus l'année des données. Une commune absente reste absente : on n'invente pas de valeur, le rapport affichera « non disponible » (EF-44).

**`staging.passage_communes`** : une ligne par ancien code INSEE, avec la commune qui le remplace et la date du changement. Seuls comptent les changements postérieurs au début de la période étudiée. Le rattachement se fait dans `staging.ventes_retenues`, après la reconstruction des ventes : il ne change donc ni les mutations ni les rejets.

### 4.8 Contrôles de la couche

| Id | Contrôle | Comportement |
|---|---|---|
| ST-05 | Chaque `code_insee` de `staging.dvf_lignes` existe dans `staging.communes` | Les codes absents sont listés dans le journal du lancement. Ils ne bloquent pas la chaîne, mais doivent être expliqués (voir PC-2) |
| ST-06 | Aucune ligne de `staging.ventes_retenues` n'a un prix au m² vide ou nul | Le lancement s'arrête en échec |
| ST-07 | Mutations = ventes retenues + rejets | Le lancement s'arrête en échec |

### 4.9 Points ouverts de la couche

| N° | Point | Proposition |
|---|---|---|
| PC-1 | Le nombre de pièces vaut parfois 0 pour un logement, alors que RG-16 ne prévoit que les classes 1 à « 5 et plus » | **Tranché en phase 5** : 340 ventes (0,05 %). Classe « non renseigné », visible dans le tableau par pièces mais exclue du calcul du budget par nombre de pièces (EF-23, EF-31) |
| PC-2 | Des communes ont fusionné entre 2021 et 2026 : les ventes anciennes peuvent porter un code INSEE qui n'existe plus dans le COG 2026 | **Tranché en phase 5** : deux communes, Pierrefitte-sur-Seine (rejoint Saint-Denis en 2025, 615 ventes retenues) et Gouzangrez (rejoint Commeny en 2024, 5 ventes). Elles sont rattachées par `staging.passage_communes` |
| PO-3 | Couverture du revenu Filosofi | **Tranché en phase 5** : 1 271 communes sur 1 285. Les 14 autres sont couvertes par le secret statistique ; elles comptent 20 ventes retenues |
| PO-5 | Fichier du recensement pour le nombre de logements | **Tranché en phase 5** : jeu `DS_RP_LOGEMENT_PRINC`, année 2023, dans le découpage des communes au 1er janvier 2026. Les 1 285 communes sont couvertes |

### 4.10 Tests unitaires prévus pour cette couche (phase 6)

| Id | Test | Résultat attendu |
|---|---|---|
| TU-S01 | `valeur_fonciere` = `124000,00` dans `raw` | 124000.00 en `staging` |
| TU-S02 | `code_departement` = `77`, `code_commune` = `5` | `code_insee` = `77005` |
| TU-S03 | `code_commune` = `115` à Paris | `code_insee` = `75115` |
| TU-S04 | Trois lignes strictement identiques dans un fichier | Occurrences 1, 2 et 3 |
| TU-S05 | Une mutation de quatre lignes : un appartement répété sur deux parcelles, plus une cave | `nb_logements` = 1, `nb_dependances` = 1, composition « un seul logement » |
| TU-S06 | Deux appartements décrits par deux lignes identiques dans une même vente | `nb_logements` = 2, composition « plusieurs logements », rejet RG-04 |
| TU-S07 | Une vente d'un seul logement à 300 €/m² | Rejet RG-08a |
| TU-S08 | Une vente en l'état futur d'achèvement | Rejet RG-01 |
| TU-S09 | Une date au 15 mars 2022 | `semestre` = `2022-S1`, `trimestre` = `2022-T1` |
| TU-S10 | Deux lancements successifs | Mêmes `id_mutation` et mêmes rejets |
| TU-S11 | Une vente à Pierrefitte-sur-Seine (93059) avant la fusion | `code_insee` = `93066`, Saint-Denis |
| TU-S12 | Une vente du 15 juin 2021, avant la période | Rejet RG-02 |
| TU-S13 | Une vente sans prix, puis une vente à 0 € | Rejet RG-05 pour les deux |
| TU-S14 | Un appartement de 8 m² | Rejet RG-06 |
| TU-S15 | 41 ventes de 5 000 à 5 400 €/m² dans une même commune, plus une à 30 000 €/m² | Seules la moins chère et la plus chère sont rejetées (RG-08b) |
| TU-S16 | 50 m² vendus 400 000 € | `prix_m2` = 8 000 (RG-11) |
| TU-S17 | Logements de 0, 1, 3, 5 et 7 pièces | Classes `non renseigné`, `1`, `3`, `5 et plus`, `5 et plus` (RG-16) |
| TU-S18 | Toutes les ventes rejetées des cas précédents | Chacune est dans `staging.rejets`, avec la même règle (RG-09) |

Les tests TU-S12 à TU-S18 ont été ajoutés en phase 6, pour les règles qui n'avaient pas encore de test.

## 5. Couche `dwh`

### 5.1 Le modèle en étoile

Le `dwh` est la seule couche que lit Power BI. Il suit un modèle en étoile : une table de faits au centre, qui contient les ventes et leurs montants, entourée de dimensions qui servent à filtrer (quand, où, quoi). Deux tables d'agrégats précalculent en SQL les indicateurs qui demandent tout l'historique d'une commune, et deux petites tables alimentent la page Qualité des données.

```mermaid
erDiagram
    dim_semestre ||--o{ dim_temps : "regroupe"
    dim_temps ||--o{ fait_ventes : "date"
    dim_commune ||--o{ fait_ventes : "commune"
    dim_type_bien ||--o{ fait_ventes : "type"
    dim_commune ||--o{ agg_commune_semestre : "commune"
    dim_semestre ||--o{ agg_commune_semestre : "semestre"
    dim_type_bien ||--o{ agg_commune_semestre : "type"
    dim_commune ||--o{ agg_commune_risque : "commune"
    dim_type_bien ||--o{ agg_commune_risque : "type"
```

| Table | Rôle | Grain (une ligne =) | Lignes attendues |
|---|---|---|---|
| `dwh.fait_ventes` | Faits | une vente retenue | 645 564 |
| `dwh.dim_temps` | Dimension | un jour | 1 826 (1er juillet 2021 au 30 juin 2026) |
| `dwh.dim_semestre` | Dimension | un semestre | 10 |
| `dwh.dim_commune` | Dimension | une commune ou un arrondissement | 1 285 |
| `dwh.dim_type_bien` | Dimension | un type de bien | 2 |
| `dwh.agg_commune_semestre` | Agrégat | commune × semestre × type de bien | 25 700 (toutes les combinaisons, même sans vente) |
| `dwh.agg_commune_risque` | Agrégat | commune × type de bien | 2 570 |
| `dwh.qualite_millesime` | Qualité | un millésime | 6 |
| `dwh.qualite_rejets` | Qualité | millésime × département × règle | 284 |

Aucune table du `dwh` ne contient d'adresse, de référence cadastrale ni de numéro de lot (EF-06, ENF-04, test TI-09).

### 5.2 `dwh.fait_ventes`

| Colonne | Type | Source |
|---|---|---|
| `id_vente` | `bigint` | `id_mutation`, clé primaire |
| `date_key` | `integer` | Date au format AAAAMMJJ, référence `dim_temps` |
| `code_insee` | `char(5)` | Référence `dim_commune` |
| `id_type_bien` | `smallint` | Référence `dim_type_bien` |
| `classe_pieces` | `text` | RG-16 (et PC-1) |
| `surface_reelle_bati` | `integer` | |
| `valeur_fonciere` | `numeric(15,2)` | Prix de la vente (K06) |
| `prix_m2` | `numeric(10,2)` | RG-11 (K01) |

C'est sur cette table que Power BI calcule les médianes « à la demande », quand l'utilisateur filtre un département, l'Île-de-France entière ou une classe de pièces.

### 5.3 Dimensions

**`dwh.dim_temps`** : une ligne par jour de la période.

| Colonne | Type | Description |
|---|---|---|
| `date_key` | `integer` | Clé primaire, AAAAMMJJ |
| `date` | `date` | |
| `annee`, `mois` | `smallint` | |
| `trimestre` | `text` | `2022-T1` |
| `semestre` | `text` | `2022-S1`, référence `dim_semestre` |

**`dwh.dim_semestre`** : une ligne par semestre. Elle sert à la fois de filtre (EF-01) et de clé pour les agrégats.

| Colonne | Type | Description |
|---|---|---|
| `semestre` | `text` | Clé primaire, `2021-S2` … `2026-S1` |
| `annee` | `smallint` | |
| `numero` | `smallint` | 1 ou 2 |
| `ordre` | `smallint` | 1 à 10, pour trier et pour retrouver le même semestre un an avant (ordre - 2, RG-14) |
| `annee_complete` | `boolean` | Vrai de 2022 à 2025 : seules ces années peuvent être comparées entre elles (RG-14) |
| `est_pic` | `boolean` | Vrai pour 2022-S2 (RG-19) |
| `est_dernier` | `boolean` | Vrai pour le dernier semestre publié, aujourd'hui 2026-S1 |

Le modèle a donc un petit « flocon » : `dim_temps` est reliée à `dim_semestre`. C'est voulu : un seul filtre Semestre agit à la fois sur les ventes détaillées et sur les agrégats.

**`dwh.dim_commune`** : une ligne par commune ou arrondissement.

| Colonne | Type | Source |
|---|---|---|
| `code_insee` | `char(5)` | Clé primaire |
| `nom` | `text` | COG |
| `code_departement`, `nom_departement` | `text` | COG pour le code ; les huit noms sont écrits dans le script, car ils ne changent pas |
| `couronne` | `text` | `Paris`, `Petite couronne` (92, 93, 94) ou `Grande couronne` (77, 78, 91, 95) |
| `codes_postaux` | `text` | Liste des codes postaux de la commune, pour la recherche (EF-20) |
| `niveau_vie_median` | `numeric(10,0)` | Filosofi (K07), vide si absent |
| `population` | `integer` | Populations de référence 2025, population municipale |
| `nb_logements` | `integer` | Recensement (RG-20) |
| `a_des_ventes` | `boolean` | Vrai si la commune a au moins une vente retenue (K13) |

**`dwh.dim_type_bien`** : `id_type_bien` (1 Appartement, 2 Maison) et `libelle`.

### 5.4 `dwh.agg_commune_semestre`

Une ligne par commune, semestre et type de bien. Elle porte le prix « officiel » de chaque commune, avec la règle du seuil de 10 ventes et le repli sur quatre semestres (RG-10), qui serait très lourd à calculer en DAX.

| Colonne | Type | Calcul |
|---|---|---|
| `code_insee`, `semestre`, `id_type_bien` | | Clé primaire composée |
| `nb_ventes` | `integer` | Ventes du semestre (K02) |
| `prix_m2_median` | `numeric(10,2)` | Médiane du semestre |
| `prix_m2_q1`, `prix_m2_q3` | `numeric(10,2)` | 1er et 3e quartiles (K16) |
| `nb_ventes_4s` | `integer` | Ventes des quatre derniers semestres, celui-ci compris. Au début de la période, la fenêtre en compte moins : il n'y a pas de semestre avant 2021-S2 |
| `prix_m2_median_4s` | `numeric(10,2)` | Médiane sur ces quatre semestres |
| `prix_m2_affiche` | `numeric(10,2)` | Le prix à afficher : celui du semestre si `nb_ventes` ≥ 10, sinon celui des quatre semestres si `nb_ventes_4s` ≥ 10, sinon vide |
| `base_prix` | `text` | `semestre`, `4 semestres` ou `insuffisant` : pilote le pictogramme et la mention « Données insuffisantes » (EF-03) |
| `evol_prix_n1` | `numeric(6,4)` | Évolution du prix affiché par rapport au même semestre de l'année précédente, si les deux respectent RG-10 (K03) |

### 5.5 `dwh.agg_commune_risque`

Une ligne par commune et type de bien, pour la page Risque des garanties (Q7).

| Colonne | Type | Calcul |
|---|---|---|
| `code_insee`, `id_type_bien` | | Clé primaire composée |
| `nb_ventes_an` | `integer` | Ventes du type de bien sur les deux derniers semestres |
| `nb_ventes_an_commune` | `integer` | Ventes de la commune sur les deux derniers semestres, appartements et maisons |
| `taux_rotation` | `numeric(6,3)` | `nb_ventes_an_commune` ÷ `nb_logements` × 100 (RG-20, K14) |
| `volatilite` | `numeric(6,4)` | Écart-type des neuf évolutions semestrielles du prix médian, seulement si les dix semestres ont au moins 10 ventes, sinon vide (RG-21, K15) |
| `evol_depuis_pic` | `numeric(6,4)` | Prix affiché du dernier semestre ÷ prix affiché de 2022-S2 - 1 (K05) |
| `garantie_fragile` | `boolean` | Vrai si `taux_rotation` est dans le quart le plus bas et `volatilite` dans le quart le plus haut des communes du même département ; vide si la volatilité n'est pas calculable (RG-23, K18) |

Le taux de rotation se calcule pour l'ensemble des ventes et des logements de la commune, pas par type de bien, comme le demande RG-20 : la même valeur figure sur la ligne Appartement et sur la ligne Maison. Le classement en garantie fragile se fait, lui, par type de bien, puisque la volatilité dépend du type. Le fichier retenu en phase 5 donne aussi les maisons et les appartements séparément : un taux par type de bien reste possible plus tard.

### 5.6 Tables de qualité

**`dwh.qualite_millesime`** : par millésime, le nombre de lignes brutes, de mutations reconstruites, de ventes retenues et de rejets, la date de publication du fichier et la date du dernier chargement réussi (EF-40, EF-43).

**`dwh.qualite_rejets`** : nombre de mutations rejetées par millésime, département et règle (EF-41, K12).

Les deux tables sont créées par le script `60_dwh_agregats.sql`. Le mois de publication des fichiers DVF est un paramètre du notebook `03_dwh.ipynb`.

### 5.7 Où chaque indicateur est calculé

| Indicateur | Calculé en | Pourquoi |
|---|---|---|
| K01 Prix médian au m², K02 Nombre de ventes, K06 Prix médian d'une vente, K10 Part des maisons, K11 Surface médiane | DAX, sur `fait_ventes` | Ils doivent suivre tous les filtres (département, Île-de-France, classe de pièces) |
| K01 au niveau d'une commune, avec repli RG-10 | SQL, `agg_commune_semestre` | Le repli sur quatre semestres glissants est simple en SQL, lourd en DAX |
| K03 Évolution sur un an | SQL pour une commune, DAX pour un département ou l'Île-de-France | Même raison |
| K04 Évolution des ventes sur un an | DAX | Simple comparaison avec le même trimestre un an avant |
| K05 Évolution depuis le pic, K14 Taux de rotation, K15 Volatilité, K18 Garantie fragile | SQL, `agg_commune_risque` | Ils demandent tout l'historique et des classements par département |
| K07 Niveau de vie, K13 Communes sans revenu | `dim_commune` | Valeurs de référence |
| K08 Indice d'accessibilité, K09 En rattrapage | DAX | Combinaison simple de valeurs déjà calculées |
| K12 Taux de rejet | DAX, sur les tables de qualité | |
| K16 Dispersion des prix | DAX | Elle dépend de la période choisie par l'utilisateur |
| K17 Prix après choc | DAX, avec un paramètre de simulation (0, 10, 15, 20 %) | Il dépend du choix de l'utilisateur (EF-53) |

Chaque mesure DAX porte le nom donné dans le catalogue des indicateurs (ENF-05), par exemple `[Prix médian m²]` ou `[Taux rotation %]`.

### 5.8 Décision sur la carte (point PA-1)

Les cartes des pages Vue d'ensemble et Risque des garanties (EF-11, EF-51) colorent chaque commune. Pour cela, Power BI a besoin du contour de chaque commune, relié au code INSEE.

**Proposition** : utiliser le visuel « Carte de formes » (Shape map) de Power BI avec un fichier de contours au format TopoJSON. Le fichier est préparé une seule fois en phase 5 :

1. télécharger les contours des communes et des arrondissements municipaux d'ADMIN EXPRESS (IGN, licence ouverte) ;
2. ne garder que l'Île-de-France, avec Paris découpé en arrondissements ;
3. simplifier les tracés et convertir en TopoJSON, avec le code INSEE comme identifiant ;
4. ranger le fichier dans `08_powerbi/` : c'est une donnée publique et légère, il peut aller sur GitHub.

**Solution de repli** : si la Carte de formes n'est pas disponible dans la version de Power BI installée, une carte à bulles placées au centre de chaque commune, avec la même couleur.

Ce choix remplace l'idée de la note de cadrage, qui prévoyait les coordonnées des DVF géolocalisées d'Etalab : ces données restent réservées aux contrôles (phase 8) et n'entrent pas dans l'entrepôt. La note de cadrage a été mise à jour (version 1.3).

### 5.9 Tests unitaires prévus pour cette couche (phase 6)

| Id | Test | Résultat attendu |
|---|---|---|
| TU-D01 | Nombre de lignes de `fait_ventes` | Égal à celui de `staging.ventes_retenues` |
| TU-D02 | Chaque vente a une date, une commune et un type de bien connus | Aucune clé orpheline (TI-06) |
| TU-D03 | Commune avec 12 ventes sur un semestre | `base_prix` = `semestre` |
| TU-D04 | Commune avec 4 ventes sur le semestre et 15 sur quatre semestres | `base_prix` = `4 semestres` |
| TU-D05 | Commune avec 3 ventes sur quatre semestres | `prix_m2_affiche` vide, `base_prix` = `insuffisant` |
| TU-D06 | Commune avec un semestre à moins de 10 ventes | `volatilite` vide, `garantie_fragile` vide |
| TU-D07 | `dim_semestre` | 10 lignes, `est_pic` vrai pour 2022-S2 seulement |
| TU-D08 | Colonnes du `dwh` | Aucune colonne d'adresse, de parcelle ou de lot |
| TU-D09 | `evol_prix_n1` recalculée avec pandas sur toutes les lignes | Aucun écart (RG-14) |
| TU-D10 | `taux_rotation` recalculé sur toutes les communes | Aucun écart (RG-20) |
| TU-D11 | `volatilite` recalculée sur toutes les communes | Aucun écart ; vide si un semestre a moins de 10 ventes (RG-21) |
| TU-D12 | `garantie_fragile` recalculée avec les quartiles de chaque département | Aucun écart (RG-23) |
| TU-D13 | `evol_depuis_pic` recalculée | Aucun écart ; vide si le pic ou le dernier semestre a moins de 10 ventes (RG-19 bis) |

Les tests TU-D09 à TU-D13 ont été ajoutés en phase 6. Comme TU-D03 à TU-D06, ils vérifient la règle sur toutes les lignes, avec une autre méthode que le SQL.

### 5.10 Tests des mesures Power BI (phase 6)

Trois règles sont calculées en DAX : elles ne peuvent pas être testées depuis la base. Le notebook de la phase 6 calcule en SQL la valeur que Power BI doit afficher pour trois communes de Seine-Saint-Denis, appartements, dernier semestre. La comparaison se fait à l'écran.

| Id | Test | Résultat attendu |
|---|---|---|
| TU-P01 | Indice d'accessibilité de trois communes | Valeur affichée = prix médian × 60 ÷ (niveau de vie × 1,5) (RG-13) |
| TU-P02 | Prix après une baisse de 10 %, 15 % et 20 % | Valeur affichée = prix médian × (1 − baisse) (RG-22) |
| TU-P03 | Indicateur « En rattrapage », dont une commune où il vaut « Oui » | Même réponse que le calcul SQL (RG-12) |
| Contrôle | Médianes de `agg_commune_semestre` recalculées avec pandas | Identiques au centime près |

En phase 5, les tests TU-D03 à TU-D06 sont vérifiés sur toutes les lignes des agrégats, et pas seulement sur un exemple.
