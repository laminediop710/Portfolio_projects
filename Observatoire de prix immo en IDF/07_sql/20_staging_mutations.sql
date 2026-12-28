-- =====================================================================
-- Projet  : Observatoire des prix immobiliers en Île-de-France (DVF)
-- Fichier : 20_staging_mutations.sql
-- Rôle    : reconstruire les ventes et décrire ce que chacune contient
-- Auteur  : Mouhamadou Lamine Diop
-- Lit     : staging.dvf_lignes
-- Écrit   : staging.mutations (une ligne par vente)
-- Référence : 05_conception/conception_detaillee.md, section 4.3
--
-- Sigles et codes utilisés dans ce script :
--   DVF = Demandes de valeurs foncières : les ventes immobilières publiées par l'État
--   RG  = Règle de gestion : règle de calcul ou de tri des ventes
-- =====================================================================

-- Plus de mémoire pour les regroupements, pendant ce script seulement
SET LOCAL work_mem = '256MB';

-- La table est reconstruite à chaque lancement
DROP TABLE IF EXISTS staging.mutations;

CREATE TABLE staging.mutations AS
-- Étape A : les logements distincts de chaque vente (RG-18).
-- Un logement à cheval sur deux parcelles occupe deux lignes : DISTINCT n'en garde qu'une.
-- Le numéro d'occurrence évite de confondre deux logements différents décrits par des lignes identiques.
WITH logements AS (
    SELECT DISTINCT id_mutation, type_local, surface_reelle_bati, nombre_pieces, lot_1, occurrence
    FROM staging.dvf_lignes
    WHERE type_local IN ('Appartement', 'Maison')
),
-- Étape B : combien de logements distincts dans chaque vente
nb AS (
    SELECT id_mutation, count(*)::integer AS nb_logements
    FROM logements
    GROUP BY id_mutation
),
-- Étape C : une ligne par vente, avec le compte des autres locaux
ventes AS (
    SELECT
        id_mutation,
        -- Ces valeurs sont les mêmes sur toutes les lignes de la vente : min() en prend une
        min(millesime) AS millesime,
        min(date_mutation) AS date_mutation,
        min(nature_mutation) AS nature_mutation,
        -- Le prix est répété sur chaque ligne : on le prend une fois, on ne l'additionne jamais
        min(valeur_fonciere) AS valeur_fonciere,
        min(code_departement)::char(2) AS code_departement,
        min(code_insee)::char(5) AS code_insee,
        count(*)::integer AS nb_lignes,
        -- FILTER compte seulement les lignes du type demandé
        count(*) FILTER (WHERE type_local = 'Dépendance')::integer AS nb_dependances,
        count(*) FILTER (WHERE type_local = 'Local industriel. commercial ou assimilé')::integer AS nb_locaux_commerciaux
    FROM staging.dvf_lignes
    GROUP BY id_mutation
)
-- Étape D : assemblage et classement
SELECT
    v.id_mutation, v.millesime, v.date_mutation, v.nature_mutation, v.valeur_fonciere,
    v.code_departement, v.code_insee, v.nb_lignes,
    -- Une vente sans logement n'est pas dans nb : COALESCE met alors 0
    COALESCE(nb.nb_logements, 0) AS nb_logements,
    v.nb_dependances, v.nb_locaux_commerciaux,
    -- Les cinq catégories du profilage ; la première condition vraie l'emporte
    CASE
        WHEN nb.nb_logements = 1 AND v.nb_locaux_commerciaux = 0 THEN 'un seul logement'
        WHEN nb.nb_logements > 1                                 THEN 'plusieurs logements'
        WHEN nb.nb_logements = 1                                 THEN 'logement et local commercial'
        WHEN v.nb_dependances + v.nb_locaux_commerciaux > 0      THEN 'dépendances ou locaux sans logement'
        ELSE 'terrain sans local'
    END AS composition,
    -- Rempli par le script suivant : la première règle qui écarte la vente
    NULL::text AS regle_rejet
FROM ventes v
-- LEFT JOIN garde aussi les ventes sans logement
LEFT JOIN nb USING (id_mutation);

ALTER TABLE staging.mutations ADD PRIMARY KEY (id_mutation);
ANALYZE staging.mutations;

-- Descriptions, visibles dans pgAdmin
COMMENT ON TABLE staging.mutations IS 'Une ligne par vente reconstruite, avec son contenu et son éventuel motif de rejet';
COMMENT ON COLUMN staging.mutations.nb_logements IS 'Logements distincts, après fusion des lignes répétées (RG-18)';
COMMENT ON COLUMN staging.mutations.regle_rejet IS 'Première règle qui écarte la vente ; vide si elle est retenue';
