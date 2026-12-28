-- =====================================================================
-- Projet  : Observatoire des prix immobiliers en Île-de-France (DVF)
-- Fichier : 10_staging_lignes.sql
-- Rôle    : donner leur vrai type aux colonnes de raw.dvf
-- Auteur  : Mouhamadou Lamine Diop
-- Lit     : raw.dvf, staging.passage_communes
-- Écrit   : staging.dvf_lignes, staging.codes_postaux
-- Référence : 05_conception/conception_detaillee.md, sections 4.2 et 4.7
--
-- Sigles et codes utilisés dans ce script :
--   DVF = Demandes de valeurs foncières : les ventes immobilières publiées par l'État
--   md5 = Message digest 5 : calcule l'empreinte d'un texte
--   EF  = Exigence fonctionnelle : ce que le rapport doit faire
--   ENF = Exigence non fonctionnelle : rapidité, sécurité, qualité
--   RG  = Règle de gestion : règle de calcul ou de tri des ventes
--   ST  = Règle technique de la couche staging
-- =====================================================================

-- Plus de mémoire pour les tris, pendant ce script seulement
SET LOCAL work_mem = '256MB';


-- ---------------------------------------------------------------------
-- 1. Fonctions de conversion (règle ST-01)
-- ---------------------------------------------------------------------
-- Une valeur impossible à convertir devient NULL au lieu d'arrêter le script.

-- Texte vers nombre décimal : '124000,00' devient 124000.00
CREATE OR REPLACE FUNCTION staging.vers_decimal(t text) RETURNS numeric LANGUAGE sql STABLE AS $$
    -- On remplace la virgule par un point, puis on convertit si le résultat est un nombre
    SELECT CASE WHEN pg_input_is_valid(replace(t, ',', '.'), 'numeric') THEN replace(t, ',', '.')::numeric END
$$;

-- Texte vers nombre entier : '000001' devient 1
CREATE OR REPLACE FUNCTION staging.vers_entier(t text) RETURNS integer LANGUAGE sql STABLE AS $$
    SELECT CASE WHEN pg_input_is_valid(t, 'integer') THEN t::integer END
$$;

-- Texte JJ/MM/AAAA vers date : '15/03/2022' devient 2022-03-15
CREATE OR REPLACE FUNCTION staging.vers_date(t text) RETURNS date LANGUAGE sql STABLE AS $$
    -- On vérifie d'abord la forme, puis on remet la date dans l'ordre année-mois-jour
    SELECT CASE WHEN t ~ '^\d{2}/\d{2}/\d{4}$'
                 -- Refuse une date qui n'existe pas, comme le 31 février
                 AND pg_input_is_valid(concat_ws('-', right(t, 4), substr(t, 4, 2), left(t, 2)), 'date')
                THEN concat_ws('-', right(t, 4), substr(t, 4, 2), left(t, 2))::date END
$$;


-- ---------------------------------------------------------------------
-- 2. staging.dvf_lignes : une ligne par ligne de raw.dvf
-- ---------------------------------------------------------------------

-- La table est reconstruite à chaque lancement (ENF-01)
DROP TABLE IF EXISTS staging.dvf_lignes;

CREATE TABLE staging.dvf_lignes AS
-- Étape A : conversion des types. Les adresses et le cadastre ne sont pas repris (ENF-04).
WITH converties AS (
    SELECT
        _id_chargement,                                                  -- fichier d'origine
        _num_ligne,                                                      -- numéro de ligne dans ce fichier
        _millesime AS millesime,
        staging.vers_date(date_mutation) AS date_mutation,
        nature_mutation,
        staging.vers_decimal(valeur_fonciere)::numeric(15,2) AS valeur_fonciere,
        staging.vers_entier(no_disposition) AS no_disposition,
        code_departement::char(2) AS code_departement,
        lpad(code_commune, 3, '0')::char(3) AS code_commune,             -- '5' devient '005'
        (code_departement || lpad(code_commune, 3, '0'))::char(5) AS code_insee,   -- '77' + '005' (RG-15)
        commune,
        NULLIF(code_postal, '')::char(5) AS code_postal,                 -- vide devient NULL
        NULLIF(type_local, '') AS type_local,                            -- NULL pour un terrain sans local
        staging.vers_entier(code_type_local)::smallint AS code_type_local,
        staging.vers_entier(surface_reelle_bati) AS surface_reelle_bati,
        staging.vers_entier(nombre_pieces_principales)::smallint AS nombre_pieces,
        lot_1,                                                           -- sert seulement à RG-18
        staging.vers_decimal(surface_carrez_lot_1)::numeric(8,2) AS surface_carrez_lot_1,
        staging.vers_entier(nombre_lots) AS nombre_lots,
        nature_culture,
        staging.vers_entier(surface_terrain) AS surface_terrain,

        -- Textes d'origine, gardés le temps de repérer les conversions ratées
        date_mutation AS t_date, valeur_fonciere AS t_valeur, no_disposition AS t_disposition,
        surface_reelle_bati AS t_surface, nombre_pieces_principales AS t_pieces,
        surface_carrez_lot_1 AS t_carrez, surface_terrain AS t_terrain,

        -- Empreinte des 43 colonnes : deux lignes identiques ont la même.
        -- Le séparateur | ne peut pas se trouver dans une valeur, puisqu'il sépare les colonnes du fichier.
        md5(concat_ws('|', identifiant_document, reference_document,
            articles_cgi_1, articles_cgi_2, articles_cgi_3, articles_cgi_4, articles_cgi_5,
            no_disposition, date_mutation, nature_mutation, valeur_fonciere,
            no_voie, btq, type_voie, code_voie, voie, code_postal, commune, code_departement, code_commune,
            prefixe_section, section, no_plan, no_volume,
            lot_1, surface_carrez_lot_1, lot_2, surface_carrez_lot_2, lot_3, surface_carrez_lot_3,
            lot_4, surface_carrez_lot_4, lot_5, surface_carrez_lot_5, nombre_lots,
            code_type_local, type_local, identifiant_local, surface_reelle_bati, nombre_pieces_principales,
            nature_culture, nature_culture_speciale, surface_terrain)) AS empreinte_ligne
    FROM raw.dvf
)
-- Étape B : numéro d'occurrence, identifiant de vente et anomalies
SELECT
    _id_chargement, _num_ligne, millesime, date_mutation, nature_mutation, valeur_fonciere, no_disposition,
    code_departement, code_commune, code_insee, commune, code_postal, type_local, code_type_local,
    surface_reelle_bati, nombre_pieces, lot_1, surface_carrez_lot_1, nombre_lots, nature_culture, surface_terrain,

    -- Lignes strictement identiques d'un même fichier : numérotées 1, 2, 3... et jamais supprimées (RG-07)
    row_number() OVER (PARTITION BY _id_chargement, empreinte_ligne ORDER BY _num_ligne)::integer AS occurrence,

    -- Même date, même nature, même prix, même commune, même disposition = même vente (RG-17).
    -- dense_rank donne le même numéro aux lignes égales, dans un ordre qui ne change pas d'un lancement à l'autre.
    dense_rank() OVER (ORDER BY date_mutation, nature_mutation, valeur_fonciere, code_insee, no_disposition)
        AS id_mutation,

    -- Nom des colonnes dont le texte n'était pas vide mais n'a pas pu être converti ; NULL si tout va bien
    NULLIF(concat_ws(', ',
        CASE WHEN t_date        <> '' AND date_mutation        IS NULL THEN 'date_mutation' END,
        CASE WHEN t_valeur      <> '' AND valeur_fonciere      IS NULL THEN 'valeur_fonciere' END,
        CASE WHEN t_disposition <> '' AND no_disposition       IS NULL THEN 'no_disposition' END,
        CASE WHEN t_surface     <> '' AND surface_reelle_bati  IS NULL THEN 'surface_reelle_bati' END,
        CASE WHEN t_pieces      <> '' AND nombre_pieces        IS NULL THEN 'nombre_pieces' END,
        CASE WHEN t_carrez      <> '' AND surface_carrez_lot_1 IS NULL THEN 'surface_carrez_lot_1' END,
        CASE WHEN t_terrain     <> '' AND surface_terrain      IS NULL THEN 'surface_terrain' END), '') AS anomalie
FROM converties;

-- Même clé que raw.dvf : chaque ligne reste retrouvable à la source
ALTER TABLE staging.dvf_lignes ADD PRIMARY KEY (_id_chargement, _num_ligne);
-- Index pour retrouver vite toutes les lignes d'une vente
CREATE INDEX dvf_lignes_mutation ON staging.dvf_lignes (id_mutation);
-- Statistiques à jour, pour que les scripts suivants soient rapides
ANALYZE staging.dvf_lignes;


-- ---------------------------------------------------------------------
-- 3. staging.codes_postaux : les codes postaux de chaque commune
-- ---------------------------------------------------------------------
-- Une commune peut avoir plusieurs codes postaux, et l'inverse (EF-20).

DROP TABLE IF EXISTS staging.codes_postaux;

CREATE TABLE staging.codes_postaux AS
-- DISTINCT garde chaque couple une seule fois.
-- COALESCE prend le code actuel si la commune a fusionné, sinon le code d'origine.
SELECT DISTINCT COALESCE(p.code_actuel, l.code_insee) AS code_insee, l.code_postal
FROM staging.dvf_lignes l
LEFT JOIN staging.passage_communes p ON p.code_ancien = l.code_insee
WHERE l.code_postal IS NOT NULL;

ALTER TABLE staging.codes_postaux ADD PRIMARY KEY (code_insee, code_postal);


-- ---------------------------------------------------------------------
-- 4. Descriptions, visibles dans pgAdmin
-- ---------------------------------------------------------------------
COMMENT ON TABLE staging.dvf_lignes IS 'Lignes DVF typées, sans adresse ni cadastre. Une ligne n''est pas une vente';
COMMENT ON COLUMN staging.dvf_lignes.occurrence IS 'Numéro parmi les lignes strictement identiques du même fichier (RG-07)';
COMMENT ON COLUMN staging.dvf_lignes.id_mutation IS 'Identifiant de la vente reconstruite (RG-17)';
COMMENT ON COLUMN staging.dvf_lignes.anomalie IS 'Colonnes dont la conversion a échoué (ST-01)';
COMMENT ON TABLE staging.codes_postaux IS 'Couples commune et code postal trouvés dans DVF (EF-20)';
