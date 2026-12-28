-- =====================================================================
-- Projet  : Observatoire des prix immobiliers en Île-de-France (DVF)
-- Fichier : 60_dwh_agregats.sql
-- Rôle    : précalculer les indicateurs par commune et les tables de qualité
-- Auteur  : Mouhamadou Lamine Diop
-- Lit     : dwh.fait_ventes et les dimensions, staging.mutations, staging.rejets, raw.journal_chargement
-- Écrit   : dwh.agg_commune_semestre, dwh.agg_commune_risque,
--           dwh.qualite_millesime, dwh.qualite_rejets
-- Référence : 05_conception/conception_detaillee.md, sections 5.4 à 5.6
--
-- Seuils lus dans le notebook 03_dwh.ipynb : projet.seuil_ventes (10), projet.semestres_repli (4),
-- projet.quartile_risque (0.25), projet.publication_dvf.
--
-- Sigles et codes utilisés dans ce script :
--   DVF     = Demandes de valeurs foncières : les ventes immobilières publiées par l'État
--   dwh     = Data warehouse : entrepôt de données, la couche lue par Power BI
--   DAX     = Data analysis expressions : le langage de calcul de Power BI
--   S1, S2  = 1er et 2e semestre d'une année
--   EF      = Exigence fonctionnelle : ce que le rapport doit faire
--   RG      = Règle de gestion : règle de calcul ou de tri des ventes
--   K01 à K18 = Indicateurs du catalogue
-- =====================================================================

-- Plus de mémoire pour les médianes, pendant ce script seulement
SET LOCAL work_mem = '256MB';


-- ---------------------------------------------------------------------
-- 1. dwh.agg_commune_semestre : le prix « officiel » de chaque commune
-- ---------------------------------------------------------------------
-- Une ligne par commune, semestre et type de bien, même sans vente :
-- le rapport doit pouvoir afficher « Données insuffisantes » (EF-03, EF-42).

CREATE TEMP TABLE ventes_semestre ON COMMIT DROP AS
-- Chaque vente avec l'ordre de son semestre, pour les calculs glissants
SELECT f.code_insee, f.id_type_bien, s.ordre, f.prix_m2
FROM dwh.fait_ventes f
JOIN dwh.dim_temps t USING (date_key)
JOIN dwh.dim_semestre s ON s.semestre = t.semestre;

CREATE TABLE dwh.agg_commune_semestre AS
-- Étape A : toutes les combinaisons commune × semestre × type
WITH grille AS (
    SELECT c.code_insee, s.semestre, s.ordre, b.id_type_bien
    FROM dwh.dim_commune c CROSS JOIN dwh.dim_semestre s CROSS JOIN dwh.dim_type_bien b
),
-- Étape B : chiffres du semestre seul
du_semestre AS (
    SELECT code_insee, ordre, id_type_bien,
           count(*)::integer AS nb_ventes,
           percentile_cont(0.5)  WITHIN GROUP (ORDER BY prix_m2) AS mediane,
           percentile_cont(0.25) WITHIN GROUP (ORDER BY prix_m2) AS q1,   -- 1er quartile (K16)
           percentile_cont(0.75) WITHIN GROUP (ORDER BY prix_m2) AS q3    -- 3e quartile (K16)
    FROM ventes_semestre
    GROUP BY 1, 2, 3
),
-- Étape C : chiffres des quatre derniers semestres, celui-ci compris (repli de RG-10).
-- Au début de la période, la fenêtre est plus courte : il n'y a pas de semestre avant 2021-S2.
glissant AS (
    SELECT g.code_insee, g.ordre, g.id_type_bien,
           count(v.prix_m2)::integer AS nb_ventes_4s,
           percentile_cont(0.5) WITHIN GROUP (ORDER BY v.prix_m2) AS mediane_4s
    FROM grille g
    JOIN ventes_semestre v
      ON v.code_insee = g.code_insee AND v.id_type_bien = g.id_type_bien
     -- Les semestres d'ordre « ordre - 3 » à « ordre »
     AND v.ordre BETWEEN g.ordre - current_setting('projet.semestres_repli')::integer + 1 AND g.ordre
    GROUP BY 1, 2, 3
),
-- Étape D : assemblage et choix du prix à afficher
prix AS (
    SELECT g.code_insee, g.semestre, g.ordre, g.id_type_bien,
           COALESCE(d.nb_ventes, 0) AS nb_ventes,           -- 0 si aucune vente
           d.mediane, d.q1, d.q3,
           COALESCE(l.nb_ventes_4s, 0) AS nb_ventes_4s,
           l.mediane_4s,
           -- RG-10 : 10 ventes dans le semestre, sinon 10 ventes sur quatre semestres, sinon rien
           CASE WHEN d.nb_ventes >= current_setting('projet.seuil_ventes')::integer THEN 'semestre'
                WHEN l.nb_ventes_4s >= current_setting('projet.seuil_ventes')::integer THEN '4 semestres'
                ELSE 'insuffisant' END AS base_prix
    FROM grille g
    LEFT JOIN du_semestre d USING (code_insee, ordre, id_type_bien)
    LEFT JOIN glissant l USING (code_insee, ordre, id_type_bien)
)
SELECT
    p.code_insee, p.semestre, p.id_type_bien,
    p.nb_ventes,
    p.mediane::numeric(10,2) AS prix_m2_median,
    p.q1::numeric(10,2) AS prix_m2_q1,
    p.q3::numeric(10,2) AS prix_m2_q3,
    p.nb_ventes_4s,
    p.mediane_4s::numeric(10,2) AS prix_m2_median_4s,
    -- Le prix retenu selon la base choisie ; vide si les ventes sont insuffisantes
    (CASE p.base_prix WHEN 'semestre' THEN p.mediane WHEN '4 semestres' THEN p.mediane_4s END)::numeric(10,2) AS prix_m2_affiche,
    p.base_prix,
    p.ordre                                            -- gardé le temps du calcul suivant
FROM prix p;

-- K03 : évolution sur un an, par rapport au même semestre de l'année précédente (ordre - 2, RG-14).
-- Calculée seulement si les deux prix sont affichables (RG-10).
ALTER TABLE dwh.agg_commune_semestre ADD COLUMN evol_prix_n1 numeric(6,4);
UPDATE dwh.agg_commune_semestre a
SET evol_prix_n1 = a.prix_m2_affiche / b.prix_m2_affiche - 1
FROM dwh.agg_commune_semestre b
WHERE b.code_insee = a.code_insee AND b.id_type_bien = a.id_type_bien
  AND b.ordre = a.ordre - 2
  AND a.prix_m2_affiche IS NOT NULL AND b.prix_m2_affiche IS NOT NULL;

ALTER TABLE dwh.agg_commune_semestre
    DROP COLUMN ordre,                               -- l'ordre reste disponible dans dim_semestre
    ADD PRIMARY KEY (code_insee, semestre, id_type_bien),
    ADD FOREIGN KEY (code_insee) REFERENCES dwh.dim_commune,
    ADD FOREIGN KEY (semestre) REFERENCES dwh.dim_semestre,
    ADD FOREIGN KEY (id_type_bien) REFERENCES dwh.dim_type_bien;


-- ---------------------------------------------------------------------
-- 2. dwh.agg_commune_risque : la page Risque des garanties (Q7)
-- ---------------------------------------------------------------------

CREATE TABLE dwh.agg_commune_risque AS
-- Étape A : la place de chaque semestre dans la période
WITH s AS (
    SELECT semestre, ordre, est_pic, est_dernier, max(ordre) OVER () AS dernier FROM dwh.dim_semestre
),
-- Étape B : chaque semestre d'une commune, avec l'évolution par rapport au semestre précédent
evolutions AS (
    SELECT a.code_insee, a.id_type_bien, a.nb_ventes,
           -- lag() lit la ligne précédente, dans l'ordre des semestres
           a.prix_m2_median / lag(a.prix_m2_median) OVER (PARTITION BY a.code_insee, a.id_type_bien ORDER BY s.ordre) - 1 AS evolution
    FROM dwh.agg_commune_semestre a JOIN s USING (semestre)
),
-- Étape C : volatilité (RG-21, K15)
volatilite AS (
    SELECT code_insee, id_type_bien,
           -- Calculée seulement si chaque semestre a au moins 10 ventes ; sinon vide
           CASE WHEN bool_and(nb_ventes >= current_setting('projet.seuil_ventes')::integer)
                THEN stddev_samp(evolution) END AS volatilite
    FROM evolutions
    GROUP BY 1, 2
),
-- Étape D : ventes de l'année écoulée, c'est-à-dire des deux derniers semestres
ventes_an AS (
    SELECT a.code_insee, a.id_type_bien, sum(a.nb_ventes)::integer AS nb_ventes_an
    FROM dwh.agg_commune_semestre a JOIN s USING (semestre)
    WHERE s.ordre >= s.dernier - 1
    GROUP BY 1, 2
),
-- Étape E : prix au pic et au dernier semestre (K05)
-- RG-19 bis : chaque prix doit venir de son propre semestre (10 ventes au moins, base « semestre »).
-- Le repli sur quatre semestres est exclu ici : il comparerait deux périodes de longueurs différentes.
pic AS (
    SELECT a.code_insee, a.id_type_bien,
           max(a.prix_m2_affiche) FILTER (WHERE s.est_pic AND a.base_prix = 'semestre') AS prix_pic,          -- prix du pic, s'il repose sur le semestre seul
           max(a.prix_m2_affiche) FILTER (WHERE s.est_dernier AND a.base_prix = 'semestre') AS prix_dernier   -- prix du dernier semestre, même condition
    FROM dwh.agg_commune_semestre a JOIN s USING (semestre)
    GROUP BY 1, 2
)
SELECT
    v.code_insee, v.id_type_bien, c.code_departement,
    n.nb_ventes_an,
    -- RG-20 : toutes les ventes de la commune, appartements et maisons, rapportées à tous ses logements.
    -- La même valeur figure donc sur la ligne Appartement et sur la ligne Maison.
    sum(n.nb_ventes_an) OVER (PARTITION BY v.code_insee)::integer AS nb_ventes_an_commune,
    (100.0 * sum(n.nb_ventes_an) OVER (PARTITION BY v.code_insee) / NULLIF(c.nb_logements, 0))::numeric(6,3) AS taux_rotation,
    v.volatilite::numeric(6,4) AS volatilite,
    (p.prix_dernier / p.prix_pic - 1)::numeric(6,4) AS evol_depuis_pic
FROM volatilite v
JOIN ventes_an n USING (code_insee, id_type_bien)
JOIN pic p USING (code_insee, id_type_bien)
JOIN dwh.dim_commune c USING (code_insee);

-- RG-23 : garantie fragile = rotation dans le quart bas ET volatilité dans le quart haut
-- des communes du même département (et du même type de bien) dont la volatilité est calculable.
ALTER TABLE dwh.agg_commune_risque ADD COLUMN garantie_fragile boolean;
WITH bornes AS (
    SELECT code_departement, id_type_bien,
           percentile_cont(current_setting('projet.quartile_risque')::float8) WITHIN GROUP (ORDER BY taux_rotation) AS rotation_basse,
           percentile_cont(1 - current_setting('projet.quartile_risque')::float8) WITHIN GROUP (ORDER BY volatilite) AS volatilite_haute
    FROM dwh.agg_commune_risque
    WHERE volatilite IS NOT NULL AND taux_rotation IS NOT NULL
    GROUP BY 1, 2
)
UPDATE dwh.agg_commune_risque r
SET garantie_fragile = r.taux_rotation <= b.rotation_basse AND r.volatilite >= b.volatilite_haute
FROM bornes b
WHERE b.code_departement = r.code_departement AND b.id_type_bien = r.id_type_bien
  -- Une commune sans volatilité calculable n'est pas classée : la colonne reste vide
  AND r.volatilite IS NOT NULL AND r.taux_rotation IS NOT NULL;

ALTER TABLE dwh.agg_commune_risque
    DROP COLUMN code_departement,                    -- déjà dans dim_commune
    ADD PRIMARY KEY (code_insee, id_type_bien),
    ADD FOREIGN KEY (code_insee) REFERENCES dwh.dim_commune,
    ADD FOREIGN KEY (id_type_bien) REFERENCES dwh.dim_type_bien;


-- ---------------------------------------------------------------------
-- 3. dwh.qualite_millesime : les volumes de chaque fichier DVF (EF-40, EF-43)
-- ---------------------------------------------------------------------

CREATE TABLE dwh.qualite_millesime AS
-- Fichiers DVF du dernier chargement réussi
WITH fichiers AS (
    SELECT j.millesime, j.fichier, j.lignes_lues, j.lignes_chargees, j.fin
    FROM raw.journal_chargement j
    WHERE j.source = 'dvf'
      AND j.id_lancement = (SELECT max(id_lancement) FROM raw.lancement WHERE statut = 'terminé')
),
-- Mutations, ventes retenues et rejets de chaque millésime
ventes AS (
    SELECT m.millesime,
           count(*)::integer AS mutations,
           count(*) FILTER (WHERE m.regle_rejet IS NULL)::integer AS ventes_retenues,
           count(*) FILTER (WHERE m.regle_rejet IS NOT NULL)::integer AS mutations_rejetees,
           sum(m.nb_lignes) FILTER (WHERE m.regle_rejet IS NOT NULL)::integer AS lignes_rejetees
    FROM staging.mutations m
    GROUP BY 1
)
SELECT f.millesime, f.fichier,
       f.lignes_lues AS lignes_france,                -- lignes du fichier national
       f.lignes_chargees AS lignes_idf,               -- lignes d'Île-de-France chargées
       v.mutations, v.ventes_retenues, v.mutations_rejetees, v.lignes_rejetees,
       current_setting('projet.publication_dvf') AS publication_dvf,   -- mois de publication DVF
       f.fin AS date_chargement                       -- fin du dernier chargement réussi
FROM fichiers f
JOIN ventes v USING (millesime);

ALTER TABLE dwh.qualite_millesime ADD PRIMARY KEY (millesime);


-- ---------------------------------------------------------------------
-- 4. dwh.qualite_rejets : l'entonnoir des rejets (EF-41, K12)
-- ---------------------------------------------------------------------

CREATE TABLE dwh.qualite_rejets AS
SELECT millesime, code_departement::text AS code_departement, regle,
       count(*)::integer AS mutations_rejetees
FROM staging.rejets
GROUP BY 1, 2, 3;

ALTER TABLE dwh.qualite_rejets ADD PRIMARY KEY (millesime, code_departement, regle);


-- ---------------------------------------------------------------------
-- 5. Descriptions, visibles dans pgAdmin
-- ---------------------------------------------------------------------
COMMENT ON TABLE dwh.agg_commune_semestre IS 'Prix par commune, semestre et type, avec le seuil de 10 ventes et le repli sur 4 semestres (RG-10)';
COMMENT ON COLUMN dwh.agg_commune_semestre.base_prix IS 'semestre, 4 semestres ou insuffisant : pilote le pictogramme du rapport (EF-03)';
COMMENT ON COLUMN dwh.agg_commune_semestre.evol_prix_n1 IS 'Évolution sur un an du prix affiché (K03) ; 0,05 = +5 %';
COMMENT ON TABLE dwh.agg_commune_risque IS 'Indicateurs de risque par commune et type de bien (Q7)';
COMMENT ON COLUMN dwh.agg_commune_risque.taux_rotation IS 'Ventes de la commune sur un an pour 100 logements, tous types confondus (RG-20)';
COMMENT ON COLUMN dwh.agg_commune_risque.volatilite IS 'Écart-type des 9 évolutions semestrielles du prix médian ; vide si un semestre a moins de 10 ventes (RG-21)';
COMMENT ON COLUMN dwh.agg_commune_risque.garantie_fragile IS 'Vrai si rotation dans le quart bas et volatilité dans le quart haut du département ; vide si non classable (RG-23)';
COMMENT ON TABLE dwh.qualite_millesime IS 'Volumes par fichier DVF, du fichier national aux ventes retenues (EF-40, EF-43)';
COMMENT ON TABLE dwh.qualite_rejets IS 'Mutations rejetées par millésime, département et règle (EF-41)';
