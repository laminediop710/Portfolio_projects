-- =====================================================================
-- Projet  : Observatoire des prix immobiliers en Île-de-France (DVF)
-- Fichier : 00_schemas.sql
-- Rôle    : créer les trois schémas de la base et les tables de la couche raw
-- Auteur  : Mouhamadou Lamine Diop
-- Base    : PostgreSQL 18, base observatoire_dvf
--
-- Le script peut être relancé sans risque : « IF NOT EXISTS » laisse en place
-- ce qui existe déjà et n'efface aucune donnée.
-- Référence : 05_conception/conception_detaillee.md, section 3
--
-- Sigles et codes utilisés dans ce script :
--   DVF     = Demandes de valeurs foncières : les ventes immobilières publiées par l'État
--   INSEE   = Institut national de la statistique et des études économiques
--   COG     = Code officiel géographique : la liste officielle des communes, tenue par l'INSEE
--   BI      = Business intelligence : analyse de données pour aider à décider
--   dwh     = Data warehouse : entrepôt de données, la couche lue par Power BI
--   SHA-256 = Secure hash algorithm : calcule l'empreinte d'un fichier
--   S1, S2  = 1er et 2e semestre d'une année
--   EF      = Exigence fonctionnelle : ce que le rapport doit faire
--   ENF     = Exigence non fonctionnelle : rapidité, sécurité, qualité
--   RG      = Règle de gestion : règle de calcul ou de tri des ventes
--   CH      = Règle technique du chargement (couche raw)
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1. Les trois couches
-- ---------------------------------------------------------------------
-- Chaque couche ne lit que la précédente : raw -> staging -> dwh.

CREATE SCHEMA IF NOT EXISTS raw;      -- données telles que publiées, tout en texte
CREATE SCHEMA IF NOT EXISTS staging;  -- données typées, ventes reconstruites, rejets
CREATE SCHEMA IF NOT EXISTS dwh;      -- modèle en étoile, seul schéma lu par Power BI


-- ---------------------------------------------------------------------
-- 2. raw.lancement : une ligne à chaque exécution de la chaîne
-- ---------------------------------------------------------------------
-- Garde l'historique : on sait quand la base a été reconstruite, et si ça a marché.

CREATE TABLE IF NOT EXISTS raw.lancement (
    -- Numéro attribué automatiquement par PostgreSQL : 1, 2, 3...
    id_lancement  integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    -- timestamptz = date et heure avec fuseau horaire ; now() = heure du lancement
    debut         timestamptz NOT NULL DEFAULT now(),
    -- Vide tant que la chaîne tourne
    fin           timestamptz,
    -- CHECK refuse toute autre valeur que ces trois-là
    statut        text NOT NULL CHECK (statut IN ('en cours', 'terminé', 'échec')),
    -- Message d'erreur, rempli seulement en cas d'échec
    message       text
);


-- ---------------------------------------------------------------------
-- 3. raw.journal_chargement : une ligne par fichier chargé
-- ---------------------------------------------------------------------
-- C'est cette table qui empêche de charger deux fois le même fichier (RG-07).

CREATE TABLE IF NOT EXISTS raw.journal_chargement (
    id_chargement     integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    -- REFERENCES = clé étrangère : le lancement doit exister dans raw.lancement
    id_lancement      integer NOT NULL REFERENCES raw.lancement,
    -- Origine du fichier : dvf, cog_communes, cog_mouvements, filosofi, populations ou logements
    source            text NOT NULL,
    -- Nom du fichier, ex. valeursfoncieres-2022.txt.zip
    fichier           text NOT NULL,
    -- DVF : 2021-S2, 2022, ... 2026-S1 ; INSEE : année des données
    millesime         text,
    taille_octets     bigint NOT NULL,
    -- Empreinte SHA-256 : deux fichiers au contenu identique ont la même,
    -- même s'ils portent des noms différents
    empreinte_sha256  char(64) NOT NULL,
    -- Lignes lues dans le fichier (France entière pour DVF)
    lignes_lues       integer NOT NULL,
    -- Lignes écrites dans raw (Île-de-France seulement, sauf pour les deux fichiers des communes)
    lignes_chargees   integer NOT NULL,
    debut             timestamptz NOT NULL,
    fin               timestamptz NOT NULL,
    -- Dans un même lancement, une empreinte ne peut apparaître qu'une fois :
    -- PostgreSQL refuse le second chargement du même fichier (CH-01)
    UNIQUE (id_lancement, empreinte_sha256)
);


-- ---------------------------------------------------------------------
-- 4. raw.dvf : les lignes franciliennes des six fichiers DVF
-- ---------------------------------------------------------------------
-- Les 43 colonnes du fichier, dans leur ordre d'origine, toutes en text.
-- Pourquoi text ? Une conversion ratée ferait disparaître une valeur avant
-- qu'on l'ait vue. Les vrais types (date, nombre) arrivent en staging.
--
-- Attention : une ligne n'est pas une vente. Une vente peut occuper plusieurs
-- lignes, et son prix total est répété sur chacune.
--
-- Les colonnes ADRESSE et CADASTRE restent ici : elles ne vont ni en staging,
-- ni dans le dwh, ni dans Power BI (ENF-04).

CREATE TABLE IF NOT EXISTS raw.dvf (
    identifiant_document text,       --  1. toujours vide
    reference_document text,         --  2. toujours vide
    articles_cgi_1 text,             --  3. toujours vide
    articles_cgi_2 text,             --  4. toujours vide
    articles_cgi_3 text,             --  5. toujours vide
    articles_cgi_4 text,             --  6. toujours vide
    articles_cgi_5 text,             --  7. toujours vide
    no_disposition text,             --  8. clé de vente (RG-17), ex. 000001
    date_mutation text,              --  9. date de l'acte, JJ/MM/AAAA
    nature_mutation text,            -- 10. Vente, Echange, Adjudication... (RG-01)
    valeur_fonciere text,            -- 11. prix total de la vente, virgule décimale, ex. 124000,00
    no_voie text,                    -- 12. ADRESSE : ne sort pas de raw
    btq text,                        -- 13. ADRESSE : bis, ter, quater
    type_voie text,                  -- 14. ADRESSE
    code_voie text,                  -- 15. ADRESSE
    voie text,                       -- 16. ADRESSE : nom de la rue
    code_postal text,                -- 17. recherche par code postal (EF-20)
    commune text,                    -- 18. nom de la commune, en majuscules
    code_departement text,           -- 19. 75, 77, 78, 91 à 95 (RG-03)
    code_commune text,               -- 20. sans zéros à gauche, ex. 5 pour 005 (RG-15)
    prefixe_section text,            -- 21. CADASTRE : ne sort pas de raw
    section text,                    -- 22. CADASTRE
    no_plan text,                    -- 23. CADASTRE : numéro de parcelle
    no_volume text,                  -- 24. presque toujours vide
    lot_1 text,                      -- 25. distingue deux logements d'une même vente (RG-18)
    surface_carrez_lot_1 text,       -- 26. contrôle de la surface bâtie
    lot_2 text,                      -- 27. non utilisé
    surface_carrez_lot_2 text,       -- 28. non utilisé
    lot_3 text,                      -- 29. non utilisé
    surface_carrez_lot_3 text,       -- 30. non utilisé
    lot_4 text,                      -- 31. non utilisé
    surface_carrez_lot_4 text,       -- 32. non utilisé
    lot_5 text,                      -- 33. non utilisé
    surface_carrez_lot_5 text,       -- 34. non utilisé
    nombre_lots text,                -- 35. nombre total de lots
    code_type_local text,            -- 36. 1 maison, 2 appartement, 3 dépendance, 4 local commercial
    type_local text,                 -- 37. libellé du code précédent (RG-04) ; vide pour un terrain
    identifiant_local text,          -- 38. toujours vide
    surface_reelle_bati text,        -- 39. en m², sert au prix au m² (RG-06, RG-11)
    nombre_pieces_principales text,  -- 40. classes de pièces (RG-16)
    nature_culture text,             -- 41. type de terrain : S sols, J jardins...
    nature_culture_speciale text,    -- 42. presque toujours vide
    surface_terrain text,            -- 43. en m²

    -- Colonnes techniques, ajoutées au chargement (elles commencent par _)
    _id_chargement integer NOT NULL REFERENCES raw.journal_chargement,  -- fichier d'origine
    _millesime     text    NOT NULL,                                    -- ex. 2022
    _num_ligne     integer NOT NULL,                                    -- n° de ligne dans le fichier national

    -- Un fichier + un numéro de ligne = une seule ligne, retrouvable à la source
    PRIMARY KEY (_id_chargement, _num_ligne)
);


-- ---------------------------------------------------------------------
-- 5. Les cinq tables des fichiers de l'INSEE
-- ---------------------------------------------------------------------
-- Même principe que raw.dvf : tout en texte, avec le fichier et la ligne d'origine.

-- 5.1 Communes et arrondissements au 1er janvier 2026 (toute la France)
CREATE TABLE IF NOT EXISTS raw.cog_communes (
    typecom text,                    -- COM commune, ARM arrondissement municipal, COMD et COMA anciennes communes
    com text,                        -- code INSEE
    reg text,                        -- région : 11 pour l'Île-de-France
    dep text,                        -- département
    ctcd text,                       -- collectivité départementale, non utilisé
    arr text,                        -- arrondissement administratif, non utilisé
    tncc text,                       -- type d'article devant le nom, non utilisé
    ncc text,                        -- nom en majuscules, non utilisé
    nccenr text,                     -- nom sans article, non utilisé
    libelle text,                    -- nom complet, affiché dans le rapport
    can text,                        -- canton, non utilisé
    comparent text,                  -- commune dont dépend une ancienne commune ou un arrondissement
    _id_chargement integer NOT NULL REFERENCES raw.journal_chargement,  -- fichier d'origine
    _num_ligne     integer NOT NULL,                                    -- n° de ligne dans le fichier
    PRIMARY KEY (_id_chargement, _num_ligne)
);

-- 5.2 Fusions, changements de nom et autres mouvements de communes depuis 1943
CREATE TABLE IF NOT EXISTS raw.cog_mouvements (
    mod text,                        -- type d'événement : 32 = création d'une commune nouvelle
    date_eff text,                   -- date d'effet, AAAA-MM-JJ
    typecom_av text,                 -- type avant l'événement
    com_av text,                     -- code INSEE avant
    tncc_av text,                    -- non utilisé
    ncc_av text,                     -- non utilisé
    nccenr_av text,                  -- non utilisé
    libelle_av text,                 -- nom avant
    typecom_ap text,                 -- type après l'événement
    com_ap text,                     -- code INSEE après
    tncc_ap text,                    -- non utilisé
    ncc_ap text,                     -- non utilisé
    nccenr_ap text,                  -- non utilisé
    libelle_ap text,                 -- nom après
    _id_chargement integer NOT NULL REFERENCES raw.journal_chargement,
    _num_ligne     integer NOT NULL,
    PRIMARY KEY (_id_chargement, _num_ligne)
);

-- 5.3 Niveau de vie médian 2023 (communes d'Île-de-France)
CREATE TABLE IF NOT EXISTS raw.filosofi (
    geo text,                        -- code INSEE
    geo_object text,                 -- COM commune, ARM arrondissement
    filosofi_measure text,           -- MED_SL = niveau de vie médian
    unit_measure text,               -- EUR_YR = euros par an
    unit_mult text,                  -- non utilisé
    conf_status text,                -- F diffusé, C caché par le secret statistique
    obs_status text,                 -- non utilisé
    time_period text,                -- année des revenus
    obs_value text,                  -- valeur, vide si elle est secrète
    _id_chargement integer NOT NULL REFERENCES raw.journal_chargement,
    _num_ligne     integer NOT NULL,
    PRIMARY KEY (_id_chargement, _num_ligne)
);

-- 5.4 Populations de référence 2025 (communes d'Île-de-France)
CREATE TABLE IF NOT EXISTS raw.populations (
    geo text,                        -- code INSEE
    geo_object text,                 -- COM commune, ARM arrondissement
    freq text,                       -- non utilisé
    popref_measure text,             -- PMUN municipale, PCAP comptée à part, PTOT totale
    time_period text,                -- année de la population
    obs_value text,                  -- nombre d'habitants
    _id_chargement integer NOT NULL REFERENCES raw.journal_chargement,
    _num_ligne     integer NOT NULL,
    PRIMARY KEY (_id_chargement, _num_ligne)
);

-- 5.5 Logements au recensement 2023 (communes d'Île-de-France)
-- Dans ce fichier, _T veut dire « total » : la colonne n'est pas détaillée.
CREATE TABLE IF NOT EXISTS raw.logements (
    geo text,                        -- code INSEE
    geo_object text,                 -- COM commune, ARM arrondissement
    ocs text,                        -- résidence principale, secondaire ou vacante
    l_stay text,                     -- ancienneté dans le logement
    tdw text,                        -- 1 maison, 2 appartement, 3T6 autre, _T total
    cars text,                       -- nombre de voitures
    rp_measure text,                 -- DWELLINGS = nombre de logements
    carpark text,                    -- place de stationnement
    nor text,                        -- nombre de pièces
    tsh text,                        -- propriétaire ou locataire
    build_end text,                  -- période de construction
    nrg_src text,                    -- énergie de chauffage
    freq text,                       -- non utilisé
    obs_status text,                 -- non utilisé
    time_period text,                -- année du recensement
    obs_value text,                  -- nombre de logements
    _id_chargement integer NOT NULL REFERENCES raw.journal_chargement,
    _num_ligne     integer NOT NULL,
    PRIMARY KEY (_id_chargement, _num_ligne)
);


-- ---------------------------------------------------------------------
-- 6. Descriptions enregistrées dans la base
-- ---------------------------------------------------------------------
-- Les commentaires « -- » ne vivent que dans ce fichier. COMMENT ON les range
-- dans PostgreSQL : on les retrouve dans pgAdmin, dans les propriétés de la table.

COMMENT ON SCHEMA raw     IS 'Données telles que publiées, tout en texte';
COMMENT ON SCHEMA staging IS 'Données typées, ventes reconstruites, règles de gestion et rejets';
COMMENT ON SCHEMA dwh     IS 'Modèle en étoile lu par Power BI';

COMMENT ON TABLE raw.lancement          IS 'Une ligne par exécution de la chaîne';
COMMENT ON TABLE raw.journal_chargement IS 'Une ligne par fichier chargé ; bloque le double chargement (RG-07)';
COMMENT ON TABLE raw.dvf                IS 'Lignes DVF d''Île-de-France, sans transformation. Une ligne n''est pas une vente';

COMMENT ON COLUMN raw.dvf.valeur_fonciere IS 'Prix total de la vente, répété sur chacune de ses lignes : ne jamais l''additionner';
COMMENT ON COLUMN raw.dvf._num_ligne      IS 'Numéro de la ligne dans le fichier national, à partir de 1 après l''en-tête';

COMMENT ON TABLE raw.cog_communes   IS 'INSEE : communes et arrondissements au 1er janvier 2026, France entière';
COMMENT ON TABLE raw.cog_mouvements IS 'INSEE : fusions et changements de nom des communes depuis 1943';
COMMENT ON TABLE raw.filosofi       IS 'INSEE : niveau de vie médian 2023 des communes d''Île-de-France';
COMMENT ON TABLE raw.populations    IS 'INSEE : populations de référence 2025 des communes d''Île-de-France';
COMMENT ON TABLE raw.logements      IS 'INSEE : nombre de logements 2023 des communes d''Île-de-France, par type';
