-- =====================================================================
-- Projet  : Observatoire des prix immobiliers en Île-de-France (DVF)
-- Fichier : 50_dwh_faits.sql
-- Rôle    : créer la table de faits, une ligne par vente retenue
-- Auteur  : Mouhamadou Lamine Diop
-- Lit     : staging.ventes_retenues
-- Écrit   : dwh.fait_ventes
-- Référence : 05_conception/conception_detaillee.md, section 5.2
--
-- Sigles et codes utilisés dans ce script :
--   DVF     = Demandes de valeurs foncières : les ventes immobilières publiées par l'État
--   dwh     = Data warehouse : entrepôt de données, la couche lue par Power BI
--   INSEE   = Institut national de la statistique et des études économiques
--   RG      = Règle de gestion : règle de calcul ou de tri des ventes
--   PC      = Point ouvert de la conception détaillée
--   K01, K06 = Indicateurs du catalogue : prix médian au m², prix médian d'une vente
--   ENF     = Exigence non fonctionnelle : rapidité, sécurité, qualité
-- =====================================================================

CREATE TABLE dwh.fait_ventes AS
SELECT
    v.id_mutation AS id_vente,
    to_char(v.date_mutation, 'YYYYMMDD')::integer AS date_key,   -- lien vers dim_temps
    v.code_insee,                                                 -- commune actuelle (PC-2)
    t.id_type_bien,                                               -- 1 appartement, 2 maison
    v.classe_pieces,                                              -- RG-16 et PC-1
    v.surface_reelle_bati,
    v.valeur_fonciere,                                            -- prix de la vente (K06)
    v.prix_m2                                                     -- prix au m² (RG-11, K01)
FROM staging.ventes_retenues v
-- Remplace le texte « Appartement » ou « Maison » par son numéro
JOIN dwh.dim_type_bien t ON t.libelle = v.type_local;

-- Clé primaire, puis une clé étrangère vers chaque dimension :
-- la base refuse une vente dont la date, la commune ou le type est inconnu (TI-06)
ALTER TABLE dwh.fait_ventes
    ADD PRIMARY KEY (id_vente),
    ADD FOREIGN KEY (date_key) REFERENCES dwh.dim_temps,
    ADD FOREIGN KEY (code_insee) REFERENCES dwh.dim_commune,
    ADD FOREIGN KEY (id_type_bien) REFERENCES dwh.dim_type_bien,
    ALTER COLUMN prix_m2 SET NOT NULL;

-- Index sur les colonnes qui servent de filtre, pour les agrégats du script suivant
CREATE INDEX fait_ventes_commune ON dwh.fait_ventes (code_insee, id_type_bien);
ANALYZE dwh.fait_ventes;

COMMENT ON TABLE dwh.fait_ventes IS 'Une ligne par vente retenue ; aucune adresse, parcelle ni numéro de lot (ENF-04)';
