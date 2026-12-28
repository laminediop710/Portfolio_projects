-- =====================================================================
-- Projet  : Observatoire des prix immobiliers en Île-de-France (DVF)
-- Fichier : 05_staging_insee.sql
-- Rôle    : préparer les référentiels de l'INSEE : communes, revenus, populations, logements
-- Auteur  : Mouhamadou Lamine Diop
-- Lit     : raw.cog_communes, raw.cog_mouvements, raw.filosofi, raw.populations, raw.logements
-- Écrit   : staging.communes, staging.passage_communes, staging.revenus,
--           staging.populations, staging.logements
-- Référence : 05_conception/conception_detaillee.md, section 4.7
--
-- Sigles et codes utilisés dans ce script :
--   DVF      = Demandes de valeurs foncières : les ventes immobilières publiées par l'État
--   INSEE    = Institut national de la statistique et des études économiques
--   COG      = Code officiel géographique : la liste officielle des communes, tenue par l'INSEE
--   Filosofi = Fichier localisé social et fiscal : les revenus par commune, publiés par l'INSEE
--   COM, ARM = Commune et arrondissement municipal
--   RG       = Règle de gestion : règle de calcul ou de tri des ventes
--   EF       = Exigence fonctionnelle : ce que le rapport doit faire
--   PC       = Point ouvert de la conception détaillée
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1. staging.communes : les communes actuelles d'Île-de-France
-- ---------------------------------------------------------------------
-- Paris est découpée en 20 arrondissements, comme dans DVF (RG-15).

-- La table est reconstruite à chaque lancement
DROP TABLE IF EXISTS staging.communes;

CREATE TABLE staging.communes AS
SELECT
    com::char(5) AS code_insee,          -- ex. 77018, ou 75115 pour Paris 15e
    libelle      AS nom,                 -- nom complet, affiché dans le rapport
    dep::char(2) AS code_departement,    -- ex. 77
    reg::char(2) AS code_region          -- 11 pour l'Île-de-France
FROM raw.cog_communes
WHERE reg = '11'
  -- Les communes, sauf la ville de Paris entière (75056), remplacée par ses arrondissements
  AND ((typecom = 'COM' AND com <> '75056') OR typecom = 'ARM');

-- Un code INSEE = une seule commune
ALTER TABLE staging.communes ADD PRIMARY KEY (code_insee);


-- ---------------------------------------------------------------------
-- 2. staging.passage_communes : anciens codes -> codes actuels (PC-2)
-- ---------------------------------------------------------------------
-- Quand deux communes fusionnent, un code disparaît. Les ventes d'avant la fusion
-- le portent encore : cette table donne la commune actuelle.

DROP TABLE IF EXISTS staging.passage_communes;

CREATE TABLE staging.passage_communes AS
WITH RECURSIVE changements AS (
    -- Les changements de code d'une commune, depuis le début de la période étudiée
    SELECT com_av, libelle_av, com_ap, date_eff::date AS date_effet
    FROM raw.cog_mouvements
    WHERE typecom_av = 'COM' AND typecom_ap = 'COM'
      AND com_av <> com_ap
      AND date_eff::date >= current_setting('projet.date_debut')::date
),
suite AS (
    -- Départ : chaque ancien code, avec le code qui le remplace
    SELECT com_av AS code_ancien, libelle_av AS nom_ancien, com_ap AS code_actuel, date_effet
    FROM changements
    -- UNION retire les doublons, ce qui empêche aussi de tourner en rond
    UNION
    -- Si le remplaçant a lui-même changé plus tard, on suit la chaîne
    SELECT s.code_ancien, s.nom_ancien, c.com_ap, c.date_effet
    FROM suite s
    JOIN changements c ON c.com_av = s.code_actuel AND c.date_effet > s.date_effet
)
-- DISTINCT ON garde une seule ligne par ancien code : le changement le plus récent
SELECT DISTINCT ON (s.code_ancien)
    s.code_ancien::char(5) AS code_ancien,
    s.nom_ancien,
    s.code_actuel::char(5) AS code_actuel,
    n.nom AS nom_actuel,
    s.date_effet
FROM suite s
-- Le code d'arrivée doit être une commune actuelle d'Île-de-France
JOIN staging.communes n ON n.code_insee = s.code_actuel
-- Un code encore en service n'a pas besoin d'être remplacé
WHERE NOT EXISTS (SELECT 1 FROM staging.communes a WHERE a.code_insee = s.code_ancien)
ORDER BY s.code_ancien, s.date_effet DESC;

ALTER TABLE staging.passage_communes ADD PRIMARY KEY (code_ancien);


-- ---------------------------------------------------------------------
-- 3. staging.revenus : niveau de vie médian par commune (EF-24, RG-13)
-- ---------------------------------------------------------------------
-- Une commune dont le revenu est secret n'a pas de ligne : on n'invente pas de valeur (EF-44).

DROP TABLE IF EXISTS staging.revenus;

CREATE TABLE staging.revenus AS
SELECT
    f.geo::char(5) AS code_insee,
    f.time_period::smallint AS annee,                      -- année des revenus
    f.obs_value::numeric(10,0) AS niveau_vie_median        -- en euros par an et par unité de consommation
FROM raw.filosofi f
-- La jointure ne garde que les communes de la liste, donc pas la ville de Paris entière
JOIN staging.communes c ON c.code_insee = f.geo
WHERE f.filosofi_measure = 'MED_SL'                        -- médiane du niveau de vie
  AND f.obs_value <> '';                                   -- vide = secret statistique

ALTER TABLE staging.revenus ADD PRIMARY KEY (code_insee);


-- ---------------------------------------------------------------------
-- 4. staging.populations : habitants par commune
-- ---------------------------------------------------------------------

DROP TABLE IF EXISTS staging.populations;

CREATE TABLE staging.populations AS
SELECT
    p.geo::char(5) AS code_insee,
    p.time_period::smallint AS annee,
    p.obs_value::integer AS population                     -- population municipale
FROM raw.populations p
JOIN staging.communes c ON c.code_insee = p.geo
-- PMUN compte chaque habitant une seule fois ; PTOT compterait deux fois certains étudiants
WHERE p.popref_measure = 'PMUN';

ALTER TABLE staging.populations ADD PRIMARY KEY (code_insee);


-- ---------------------------------------------------------------------
-- 5. staging.logements : nombre de logements par commune (RG-20)
-- ---------------------------------------------------------------------
-- Le recensement est une estimation : ses nombres ont des décimales, on les arrondit.

DROP TABLE IF EXISTS staging.logements;

CREATE TABLE staging.logements AS
SELECT
    l.geo::char(5) AS code_insee,
    min(l.time_period)::smallint AS annee,
    -- Le fichier a une ligne par type : max(...) FILTER met chaque type dans sa colonne
    round(max(l.obs_value::numeric) FILTER (WHERE l.tdw = '_T'))::integer AS nb_logements,
    round(max(l.obs_value::numeric) FILTER (WHERE l.tdw = '1'))::integer  AS nb_maisons,
    round(max(l.obs_value::numeric) FILTER (WHERE l.tdw = '2'))::integer  AS nb_appartements
FROM raw.logements l
JOIN staging.communes c ON c.code_insee = l.geo
GROUP BY l.geo;

ALTER TABLE staging.logements ADD PRIMARY KEY (code_insee);


-- ---------------------------------------------------------------------
-- 6. Descriptions, visibles dans pgAdmin
-- ---------------------------------------------------------------------
COMMENT ON TABLE staging.communes         IS 'Communes d''Île-de-France et arrondissements de Paris au 1er janvier 2026';
COMMENT ON TABLE staging.passage_communes IS 'Anciens codes INSEE des communes fusionnées, avec leur commune actuelle (PC-2)';
COMMENT ON TABLE staging.revenus          IS 'Niveau de vie médian par commune ; pas de ligne si la valeur est secrète';
COMMENT ON TABLE staging.populations      IS 'Population municipale par commune';
COMMENT ON TABLE staging.logements        IS 'Nombre de logements par commune, dont maisons et appartements';
COMMENT ON COLUMN staging.logements.nb_logements IS 'Total : maisons, appartements et autres logements (foyers, chambres d''hôtel...)';
