-- =====================================================================
-- Projet  : Observatoire des prix immobiliers en Île-de-France (DVF)
-- Fichier : 40_dwh_dimensions.sql
-- Rôle    : créer les quatre dimensions du modèle en étoile
-- Auteur  : Mouhamadou Lamine Diop
-- Lit     : staging.communes, staging.codes_postaux, staging.revenus, staging.populations,
--           staging.logements, staging.ventes_retenues
-- Écrit   : dwh.dim_semestre, dwh.dim_temps, dwh.dim_commune, dwh.dim_type_bien
-- Référence : 05_conception/conception_detaillee.md, section 5.3
--
-- Les dates de la période et le semestre du pic viennent du notebook 03_dwh.ipynb,
-- lus avec current_setting('projet.xxx').
--
-- Sigles et codes utilisés dans ce script :
--   DVF      = Demandes de valeurs foncières : les ventes immobilières publiées par l'État
--   dwh      = Data warehouse : entrepôt de données, la couche lue par Power BI
--   INSEE    = Institut national de la statistique et des études économiques
--   COG      = Code officiel géographique : la liste officielle des communes, tenue par l'INSEE
--   Filosofi = Fichier localisé social et fiscal : les revenus par commune, publiés par l'INSEE
--   S1, S2   = 1er et 2e semestre d'une année
--   T1 à T4  = Les quatre trimestres d'une année
--   EF       = Exigence fonctionnelle : ce que le rapport doit faire
--   RG       = Règle de gestion : règle de calcul ou de tri des ventes
--   K07, K13 = Indicateurs du catalogue : niveau de vie, communes sans revenu
-- =====================================================================


-- ---------------------------------------------------------------------
-- 0. On repart de zéro
-- ---------------------------------------------------------------------
-- Les tables qui dépendent des dimensions sont supprimées d'abord : une clé étrangère
-- empêche de supprimer une dimension tant qu'une table la référence.

DROP TABLE IF EXISTS dwh.agg_commune_risque, dwh.agg_commune_semestre,
                     dwh.qualite_rejets, dwh.qualite_millesime, dwh.fait_ventes;
DROP TABLE IF EXISTS dwh.dim_temps, dwh.dim_semestre, dwh.dim_commune, dwh.dim_type_bien;


-- ---------------------------------------------------------------------
-- 1. dwh.dim_semestre : une ligne par semestre
-- ---------------------------------------------------------------------

CREATE TABLE dwh.dim_semestre AS
-- generate_series donne le premier jour de chaque semestre, tous les 6 mois
WITH debuts AS (
    SELECT d::date AS debut
    FROM generate_series(current_setting('projet.date_debut')::date,
                         current_setting('projet.date_fin')::date, interval '6 months') AS d
)
SELECT
    -- 2022-S1 pour janvier à juin, 2022-S2 pour juillet à décembre (RG-14)
    extract(year FROM debut) || '-S' || CASE WHEN extract(month FROM debut) <= 6 THEN 1 ELSE 2 END AS semestre,
    extract(year FROM debut)::smallint AS annee,
    CASE WHEN extract(month FROM debut) <= 6 THEN 1 ELSE 2 END::smallint AS numero,
    -- 1 pour le premier semestre de la période, 10 pour le dernier
    row_number() OVER (ORDER BY debut)::smallint AS ordre
FROM debuts;

ALTER TABLE dwh.dim_semestre
    ADD PRIMARY KEY (semestre),
    -- Une année complète a ses deux semestres dans la période : 2022 à 2025 (RG-14)
    ADD COLUMN annee_complete boolean,
    -- Semestre du pic des prix (RG-19)
    ADD COLUMN est_pic boolean,
    -- Dernier semestre publié
    ADD COLUMN est_dernier boolean;

UPDATE dwh.dim_semestre s
SET annee_complete = (SELECT count(*) FROM dwh.dim_semestre a WHERE a.annee = s.annee) = 2,
    est_pic        = s.semestre = current_setting('projet.semestre_pic'),
    est_dernier    = s.ordre = (SELECT max(ordre) FROM dwh.dim_semestre);


-- ---------------------------------------------------------------------
-- 2. dwh.dim_temps : une ligne par jour
-- ---------------------------------------------------------------------

CREATE TABLE dwh.dim_temps AS
SELECT
    to_char(d, 'YYYYMMDD')::integer AS date_key,        -- 2022-03-15 devient 20220315
    d::date AS date,
    extract(year FROM d)::smallint AS annee,
    extract(month FROM d)::smallint AS mois,
    to_char(d, 'YYYY"-T"Q') AS trimestre,               -- Q = numéro du trimestre : 2022-T1
    extract(year FROM d) || '-S' || CASE WHEN extract(month FROM d) <= 6 THEN 1 ELSE 2 END AS semestre
-- Un jour après l'autre, du premier au dernier jour de la période
FROM generate_series(current_setting('projet.date_debut')::date,
                     current_setting('projet.date_fin')::date, interval '1 day') AS d;

ALTER TABLE dwh.dim_temps
    ADD PRIMARY KEY (date_key),
    -- Chaque jour appartient à un semestre de dim_semestre (le petit « flocon » du modèle)
    ADD FOREIGN KEY (semestre) REFERENCES dwh.dim_semestre;


-- ---------------------------------------------------------------------
-- 3. dwh.dim_type_bien : appartement ou maison
-- ---------------------------------------------------------------------

CREATE TABLE dwh.dim_type_bien (
    id_type_bien smallint PRIMARY KEY,   -- 1 ou 2
    libelle      text NOT NULL UNIQUE    -- texte écrit dans DVF
);
INSERT INTO dwh.dim_type_bien VALUES (1, 'Appartement'), (2, 'Maison');


-- ---------------------------------------------------------------------
-- 4. dwh.dim_commune : une ligne par commune ou arrondissement
-- ---------------------------------------------------------------------

CREATE TABLE dwh.dim_commune AS
-- Nom des huit départements : ils ne changent pas, on les écrit ici
WITH departements (code_departement, nom_departement) AS (
    VALUES ('75', 'Paris'), ('77', 'Seine-et-Marne'), ('78', 'Yvelines'), ('91', 'Essonne'),
           ('92', 'Hauts-de-Seine'), ('93', 'Seine-Saint-Denis'), ('94', 'Val-de-Marne'), ('95', 'Val-d''Oise')
),
-- Tous les codes postaux d'une commune sur une seule ligne, pour la recherche (EF-20)
postaux AS (
    SELECT code_insee, string_agg(code_postal, ', ' ORDER BY code_postal) AS codes_postaux
    FROM staging.codes_postaux
    GROUP BY code_insee
)
SELECT
    c.code_insee,
    c.nom,
    c.code_departement::text AS code_departement,
    d.nom_departement,
    -- Paris, petite couronne ou grande couronne
    CASE WHEN c.code_departement = '75' THEN 'Paris'
         WHEN c.code_departement IN ('92', '93', '94') THEN 'Petite couronne'
         ELSE 'Grande couronne' END AS couronne,
    p.codes_postaux,
    r.niveau_vie_median,                 -- vide si le revenu est secret (K07)
    pop.population,
    l.nb_logements,
    -- Vrai si la commune a au moins une vente retenue (K13)
    EXISTS (SELECT 1 FROM staging.ventes_retenues v WHERE v.code_insee = c.code_insee) AS a_des_ventes
FROM staging.communes c
JOIN departements d USING (code_departement)
-- LEFT JOIN : une commune sans code postal ou sans revenu reste dans la liste
LEFT JOIN postaux p USING (code_insee)
LEFT JOIN staging.revenus r USING (code_insee)
LEFT JOIN staging.populations pop USING (code_insee)
LEFT JOIN staging.logements l USING (code_insee);

ALTER TABLE dwh.dim_commune ADD PRIMARY KEY (code_insee);


-- ---------------------------------------------------------------------
-- 5. Descriptions, visibles dans pgAdmin
-- ---------------------------------------------------------------------
COMMENT ON SCHEMA dwh IS 'Modèle en étoile lu par Power BI';
COMMENT ON TABLE dwh.dim_semestre  IS 'Une ligne par semestre ; filtre Semestre du rapport et clé des agrégats';
COMMENT ON TABLE dwh.dim_temps     IS 'Une ligne par jour de la période, reliée à son semestre';
COMMENT ON TABLE dwh.dim_type_bien IS 'Appartement ou maison';
COMMENT ON TABLE dwh.dim_commune   IS 'Une ligne par commune ou arrondissement de Paris, avec ses données INSEE';
COMMENT ON COLUMN dwh.dim_semestre.ordre IS '1 à 10 ; le même semestre un an avant a ordre - 2';
COMMENT ON COLUMN dwh.dim_commune.niveau_vie_median IS 'Filosofi 2023, en euros par an et par unité de consommation ; vide si secret';
