-- =====================================================================
-- Projet  : Observatoire des prix immobiliers en Île-de-France (DVF)
-- Fichier : 30_staging_regles.sql
-- Rôle    : appliquer les règles de gestion, puis séparer ventes retenues et rejets
-- Auteur  : Mouhamadou Lamine Diop
-- Lit     : staging.dvf_lignes, staging.mutations, staging.passage_communes
-- Écrit   : staging.mutations.regle_rejet, staging.ventes_retenues, staging.rejets
-- Référence : 05_conception/conception_detaillee.md, sections 4.4 à 4.6
--
-- Les seuils viennent du notebook 02_staging.ipynb. current_setting('projet.xxx')
-- lit la valeur qu'il a transmise : aucun seuil n'est écrit en dur ici.
--
-- Sigles et codes utilisés dans ce script :
--   DVF     = Demandes de valeurs foncières : les ventes immobilières publiées par l'État
--   VEFA    = Vente en l'état futur d'achèvement : logement neuf vendu sur plan
--   dwh     = Data warehouse : entrepôt de données, la couche lue par Power BI
--   S1, S2  = 1er et 2e semestre d'une année
--   T1 à T4 = Les quatre trimestres d'une année
--   RG      = Règle de gestion : règle de calcul ou de tri des ventes
--   ST      = Règle technique de la couche staging
--   PC      = Point ouvert de la conception détaillée
-- =====================================================================

-- Plus de mémoire pour les tris, pendant ce script seulement
SET LOCAL work_mem = '256MB';


-- ---------------------------------------------------------------------
-- 1. Le logement des ventes d'un seul logement
-- ---------------------------------------------------------------------
-- Table temporaire : elle disparaît à la fin de la transaction.

CREATE TEMP TABLE logement_unique ON COMMIT DROP AS
SELECT
    l.id_mutation,
    -- La vente n'a qu'un logement, donc ses lignes portent toutes les mêmes valeurs : min() en prend une
    min(l.type_local) AS type_local,
    min(l.surface_reelle_bati) AS surface_reelle_bati,
    min(l.nombre_pieces) AS nombre_pieces,
    min(l.surface_carrez_lot_1) AS surface_carrez_lot_1,
    -- Prix au m² = prix de la vente ÷ surface réelle bâtie (RG-11) ; NULLIF évite la division par zéro
    min(m.valeur_fonciere)::double precision / NULLIF(min(l.surface_reelle_bati), 0) AS prix_m2
FROM staging.dvf_lignes l
JOIN staging.mutations m USING (id_mutation)
WHERE m.composition = 'un seul logement'
  AND l.type_local IN ('Appartement', 'Maison')
GROUP BY l.id_mutation;

ALTER TABLE logement_unique ADD PRIMARY KEY (id_mutation);
ANALYZE logement_unique;


-- ---------------------------------------------------------------------
-- 2. Règles RG-02 à RG-08a, dans l'ordre
-- ---------------------------------------------------------------------
-- CASE s'arrête à la première condition vraie : chaque vente a donc un seul motif de rejet.
-- « IS NOT TRUE » écarte aussi les valeurs vides, qui ne sont ni vraies ni fausses.

UPDATE staging.mutations m
SET regle_rejet = CASE
        -- Date hors de la période étudiée, ou absente
        WHEN (m.date_mutation BETWEEN current_setting('projet.date_debut')::date
                                  AND current_setting('projet.date_fin')::date) IS NOT TRUE THEN 'RG-02'
        -- Échange, adjudication, logement neuf (VEFA)...
        WHEN m.nature_mutation <> 'Vente' THEN 'RG-01'
        -- Plusieurs logements, local commercial, dépendance seule ou terrain
        WHEN m.composition <> 'un seul logement' THEN 'RG-04'
        -- Prix absent ou nul
        WHEN (m.valeur_fonciere > 0) IS NOT TRUE THEN 'RG-05'
        -- Surface absente ou trop petite
        WHEN (u.surface_reelle_bati >= current_setting('projet.surface_min')::integer) IS NOT TRUE THEN 'RG-06'
        -- Prix au m² manifestement faux
        WHEN u.prix_m2 < current_setting('projet.plancher_m2')::numeric THEN 'RG-08a'
    END
-- On repart de la table elle-même pour garder aussi les ventes sans logement
FROM staging.mutations m2
LEFT JOIN logement_unique u USING (id_mutation)
WHERE m.id_mutation = m2.id_mutation;


-- ---------------------------------------------------------------------
-- 3. Règle RG-08b : les prix extrêmes
-- ---------------------------------------------------------------------
-- Les bornes sont calculées après le plancher, sinon des prix faux les tireraient vers le bas.

CREATE TEMP TABLE bornes ON COMMIT DROP AS
SELECT
    m.code_departement, u.type_local, m.millesime,
    -- percentile_cont trie les prix et prend celui placé au rang demandé
    percentile_cont(current_setting('projet.centile_bas')::double precision)  WITHIN GROUP (ORDER BY u.prix_m2) AS borne_basse,
    percentile_cont(current_setting('projet.centile_haut')::double precision) WITHIN GROUP (ORDER BY u.prix_m2) AS borne_haute
FROM staging.mutations m
JOIN logement_unique u USING (id_mutation)
-- Seulement les ventes encore retenues à ce stade
WHERE m.regle_rejet IS NULL
-- Un groupe par département, type de bien et millésime
GROUP BY m.code_departement, u.type_local, m.millesime;

UPDATE staging.mutations m
SET regle_rejet = 'RG-08b'
FROM logement_unique u, bornes b
WHERE u.id_mutation = m.id_mutation
  -- Bornes du groupe auquel appartient la vente
  AND b.code_departement = m.code_departement AND b.type_local = u.type_local AND b.millesime = m.millesime
  -- On ne touche pas aux ventes déjà écartées : leur premier motif reste
  AND m.regle_rejet IS NULL
  AND (u.prix_m2 < b.borne_basse OR u.prix_m2 > b.borne_haute);


-- ---------------------------------------------------------------------
-- 4. staging.ventes_retenues : la seule table de ventes que lira le dwh
-- ---------------------------------------------------------------------

DROP TABLE IF EXISTS staging.ventes_retenues;

CREATE TABLE staging.ventes_retenues AS
SELECT
    m.id_mutation, m.millesime, m.date_mutation,
    extract(year FROM m.date_mutation)::smallint AS annee,
    -- Janvier à juin = S1, juillet à décembre = S2 : 2022-S1 (RG-14)
    extract(year FROM m.date_mutation) || '-S' || CASE WHEN extract(month FROM m.date_mutation) <= 6 THEN 1 ELSE 2 END AS semestre,
    -- Q donne le numéro du trimestre : 2022-T1
    to_char(m.date_mutation, 'YYYY"-T"Q') AS trimestre,
    m.code_departement,
    -- Commune actuelle : une vente faite avant une fusion est rattachée à la nouvelle commune (PC-2)
    COALESCE(p.code_actuel, m.code_insee)::char(5) AS code_insee,
    m.code_insee AS code_insee_dvf,      -- code d'origine, gardé pour contrôle
    u.type_local, u.surface_reelle_bati, u.nombre_pieces,
    -- Classes de pièces (RG-16) ; 0 ou vide = « non renseigné » (PC-1)
    CASE WHEN COALESCE(u.nombre_pieces, 0) = 0 THEN 'non renseigné'
         WHEN u.nombre_pieces >= 5             THEN '5 et plus'
         ELSE u.nombre_pieces::text END AS classe_pieces,
    m.valeur_fonciere,
    u.prix_m2::numeric(10,2) AS prix_m2,
    u.surface_carrez_lot_1
FROM staging.mutations m
JOIN logement_unique u USING (id_mutation)
-- LEFT JOIN garde aussi les communes qui n'ont pas changé
LEFT JOIN staging.passage_communes p ON p.code_ancien = m.code_insee
-- Aucun motif de rejet = vente retenue
WHERE m.regle_rejet IS NULL;

ALTER TABLE staging.ventes_retenues ADD PRIMARY KEY (id_mutation);
-- Contrôle ST-06 : la base refuse un prix au m² vide, nul ou négatif
ALTER TABLE staging.ventes_retenues ALTER COLUMN prix_m2 SET NOT NULL, ADD CHECK (prix_m2 > 0);
ANALYZE staging.ventes_retenues;


-- ---------------------------------------------------------------------
-- 5. staging.rejets : chaque vente écartée, avec son motif (RG-09)
-- ---------------------------------------------------------------------

DROP TABLE IF EXISTS staging.rejets;

CREATE TABLE staging.rejets AS
SELECT id_mutation, regle_rejet AS regle, millesime, code_departement, nature_mutation, composition
FROM staging.mutations
WHERE regle_rejet IS NOT NULL;

ALTER TABLE staging.rejets ADD PRIMARY KEY (id_mutation);
ANALYZE staging.rejets;


-- ---------------------------------------------------------------------
-- 6. Descriptions, visibles dans pgAdmin
-- ---------------------------------------------------------------------
COMMENT ON TABLE staging.ventes_retenues IS 'Ventes d''un seul logement qui passent toutes les règles RG-01 à RG-08';
COMMENT ON COLUMN staging.ventes_retenues.classe_pieces IS '1, 2, 3, 4, 5 et plus, ou non renseigné (RG-16, PC-1)';
COMMENT ON TABLE staging.rejets IS 'Ventes écartées, avec l''identifiant de la règle (RG-09)';
