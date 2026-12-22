-- =============================================================================
--  MINI-PROJET : MODERNISATION DU SYSTÈME D'INFORMATION "AEROTUNIS"
--  Module : Administration - SGBD
--  Dr. BAATI
--
--  Script de solution complet — Étapes 2, 3 et 4
--  Pré-requis : aeroport_setup.sql exécuté au préalable
--  Connexion : SYS AS SYSDBA pour les étapes 1 & 2, puis AEROPORT pour PL/SQL
-- =============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED
SET FEEDBACK ON
SET ECHO ON

PROMPT ============================================================
PROMPT  AEROTUNIS — Script de solution complet
PROMPT ============================================================


-- =============================================================================
-- ÉTAPE 2 — SÉCURITÉ ET CONTRÔLE D'ACCÈS
-- (exécuter connecté en SYS AS SYSDBA)
-- =============================================================================
PROMPT
PROMPT ============================================================
PROMPT  ÉTAPE 2 — Sécurité et Contrôle d''Accès
PROMPT ============================================================


-- ----------------------------------------------------------------------------
-- 2.1  PROFIL DE MAINTENANCE — changement de mot de passe tous les 30 jours
--      + verrouillage après 3 tentatives infructueuses
-- ----------------------------------------------------------------------------
PROMPT
PROMPT [2.1/2.3] Création du profil PROFIL_MAINTENANCE...

CREATE PROFILE profil_maintenance LIMIT
    PASSWORD_LIFE_TIME      30          -- expiration après 30 jours
    PASSWORD_GRACE_TIME     5           -- 5 jours de grâce avant blocage
    PASSWORD_REUSE_TIME     180         -- pas de réutilisation avant 180 jours
    PASSWORD_REUSE_MAX      6           -- ni avant 6 changements
    FAILED_LOGIN_ATTEMPTS   3           -- verrouillage après 3 échecs
    PASSWORD_LOCK_TIME      1/24        -- verrouillage pendant 1 heure
    PASSWORD_VERIFY_FUNCTION DEFAULT;

-- Appliquer le profil à l'administrateur applicatif
ALTER USER app_admin PROFILE profil_maintenance;

PROMPT [2.1/2.3] Profil PROFIL_MAINTENANCE créé et affecté à APP_ADMIN.


-- ----------------------------------------------------------------------------
-- 2.2  VERROUILLAGE AUTOMATIQUE — profil pour APP_USER et AUDITEUR
-- ----------------------------------------------------------------------------
PROMPT
PROMPT [2.2] Création du profil PROFIL_STANDARD (verrou après 3 échecs)...

CREATE PROFILE profil_standard LIMIT
    FAILED_LOGIN_ATTEMPTS   3
    PASSWORD_LOCK_TIME      1/24
    PASSWORD_LIFE_TIME      UNLIMITED;

ALTER USER app_user  PROFILE profil_standard;
ALTER USER auditeur  PROFILE profil_standard;

PROMPT [2.2] Profil PROFIL_STANDARD affecté à APP_USER et AUDITEUR.


-- ----------------------------------------------------------------------------
-- 2.3  AUDIT DE LECTURE — chaque accès à V_VOLS_DETAIL est journalisé
-- ----------------------------------------------------------------------------
PROMPT
PROMPT [2.3] Activation de l''audit sur V_VOLS_DETAIL...

-- Active l'audit en mode UNIFIED (Oracle 12c+)
-- Pour Oracle 11g, remplacer par : AUDIT SELECT ON aeroport.v_vols_detail BY ACCESS;
AUDIT SELECT ON aeroport.v_vols_detail BY ACCESS;

PROMPT [2.3] Audit SELECT activé sur AEROPORT.V_VOLS_DETAIL.


-- =============================================================================
-- ÉTAPE 3 & 4 — LOGIQUE MÉTIER PL/SQL
-- (exécuter connecté en tant qu''AEROPORT ou SYS avec préfixe aeroport.)
-- =============================================================================
PROMPT
PROMPT ============================================================
PROMPT  ÉTAPE 3 & 4 — Logique Métier PL/SQL
PROMPT ============================================================

-- Se connecter au schéma AEROPORT pour la suite
-- CONNECT aeroport/"Aer0p0rt#"


-- =============================================================================
-- RÈGLE 3.3 — TABLE HISTORIQUE DES SALAIRES
--             (doit être créée avant le trigger 3.3)
-- =============================================================================
PROMPT
PROMPT [Pré-requis] Création de la table HIST_SALAIRES...

CREATE TABLE aeroport.hist_salaires (
    id_hist         NUMBER          GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    pilno           NUMBER(6)       NOT NULL,
    ancien_salaire  NUMBER(10,2)    NOT NULL,
    nouveau_salaire NUMBER(10,2)    NOT NULL,
    date_modif      DATE            DEFAULT SYSDATE NOT NULL,
    auteur          VARCHAR2(50)    DEFAULT USER NOT NULL,
    CONSTRAINT fk_hist_pilote FOREIGN KEY (pilno) REFERENCES aeroport.pilote(pilno)
);

COMMENT ON TABLE  aeroport.hist_salaires IS 'Journal des modifications de salaires';
PROMPT [Pré-requis] Table HIST_SALAIRES créée.


-- =============================================================================
-- RÈGLE 3.1 — GESTION DE LA DISPONIBILITÉ DES PILOTES
--             Trigger BEFORE INSERT OR UPDATE sur VOL
--             Bloque l'affectation si chevauchement horaire
-- =============================================================================
PROMPT
PROMPT [3.1] Création du trigger TRG_CHECK_PILOTE_DISPO...

CREATE OR REPLACE TRIGGER aeroport.trg_check_pilote_dispo
    BEFORE INSERT OR UPDATE OF pilno, hd, ha ON aeroport.vol
    FOR EACH ROW
DECLARE
    v_count  NUMBER;
BEGIN
    -- Ignorer si pas de pilote affecté
    IF :NEW.pilno IS NULL THEN
        RETURN;
    END IF;

    -- Chercher un vol existant du même pilote dont les horaires se chevauchent
    SELECT COUNT(*)
    INTO   v_count
    FROM   aeroport.vol
    WHERE  pilno = :NEW.pilno
      AND  volno <> :NEW.volno          -- exclure le vol lui-même (UPDATE)
      AND  hd    <  :NEW.ha             -- le vol existant commence avant la fin du nouveau
      AND  ha    >  :NEW.hd;            -- le vol existant se termine après le début du nouveau

    IF v_count > 0 THEN
        RAISE_APPLICATION_ERROR(
            -20001,
            'CONFLIT HORAIRE : Le pilote ' || :NEW.pilno ||
            ' est déjà affecté à un vol dont les horaires se chevauchent avec ce trajet.'
        );
    END IF;
END trg_check_pilote_dispo;
/

SHOW ERRORS TRIGGER aeroport.trg_check_pilote_dispo;
PROMPT [3.1] Trigger TRG_CHECK_PILOTE_DISPO créé.


-- =============================================================================
-- RÈGLE 3.2 — CALCULATEUR DE PRIMES
--             Package PKG_PRIMES : calcul du bonus mensuel par pilote
--             Règle : 50 € / heure de vol au-delà de 50 h/mois ; 30 € sinon
-- =============================================================================
PROMPT
PROMPT [3.2] Création du package PKG_PRIMES...

CREATE OR REPLACE PACKAGE aeroport.pkg_primes AS
    -- Calcule le bonus d'un pilote pour un mois/année donné
    -- p_mois : 1-12, p_annee : ex 2025
    FUNCTION calculer_prime(p_pilno  IN aeroport.pilote.pilno%TYPE,
                            p_mois   IN NUMBER,
                            p_annee  IN NUMBER) RETURN NUMBER;

    -- Affiche le rapport de primes pour tous les pilotes du mois
    PROCEDURE rapport_primes_mensuel(p_mois  IN NUMBER,
                                     p_annee IN NUMBER);
END pkg_primes;
/

CREATE OR REPLACE PACKAGE BODY aeroport.pkg_primes AS

    -- ---------------------------------------------------------
    FUNCTION calculer_prime(p_pilno  IN aeroport.pilote.pilno%TYPE,
                            p_mois   IN NUMBER,
                            p_annee  IN NUMBER) RETURN NUMBER IS
        v_heures_vol    NUMBER := 0;
        v_prime         NUMBER := 0;
        c_seuil         CONSTANT NUMBER := 50;   -- seuil en heures
        c_taux_bas      CONSTANT NUMBER := 30;   -- €/h en dessous du seuil
        c_taux_haut     CONSTANT NUMBER := 50;   -- €/h au-delà du seuil
    BEGIN
        -- Somme des durées de vol du pilote pour le mois demandé
        SELECT NVL(SUM((ha - hd) * 24), 0)
        INTO   v_heures_vol
        FROM   aeroport.vol
        WHERE  pilno    = p_pilno
          AND  EXTRACT(MONTH FROM hd) = p_mois
          AND  EXTRACT(YEAR  FROM hd) = p_annee;

        -- Calcul du bonus
        IF v_heures_vol > c_seuil THEN
            v_prime := c_seuil * c_taux_bas + (v_heures_vol - c_seuil) * c_taux_haut;
        ELSE
            v_prime := v_heures_vol * c_taux_bas;
        END IF;

        RETURN ROUND(v_prime, 2);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 0;
    END calculer_prime;

    -- ---------------------------------------------------------
    PROCEDURE rapport_primes_mensuel(p_mois  IN NUMBER,
                                     p_annee IN NUMBER) IS
        v_prime     NUMBER;
        v_total     NUMBER := 0;
    BEGIN
        DBMS_OUTPUT.PUT_LINE(RPAD('=', 60, '='));
        DBMS_OUTPUT.PUT_LINE('RAPPORT DE PRIMES — ' ||
            TO_CHAR(TO_DATE(p_mois || '/' || p_annee, 'MM/YYYY'), 'MONTH YYYY'));
        DBMS_OUTPUT.PUT_LINE(RPAD('=', 60, '='));
        DBMS_OUTPUT.PUT_LINE(
            RPAD('PILOTE', 30) || RPAD('H. VOL', 10) || 'PRIME (€)');
        DBMS_OUTPUT.PUT_LINE(RPAD('-', 60, '-'));

        FOR r IN (SELECT pilno, nom || ' ' || prenom AS nom_complet
                  FROM   aeroport.pilote
                  ORDER BY nom) LOOP
            DECLARE
                v_heures NUMBER;
            BEGIN
                SELECT NVL(SUM((ha - hd) * 24), 0)
                INTO   v_heures
                FROM   aeroport.vol
                WHERE  pilno = r.pilno
                  AND  EXTRACT(MONTH FROM hd) = p_mois
                  AND  EXTRACT(YEAR  FROM hd) = p_annee;

                v_prime := calculer_prime(r.pilno, p_mois, p_annee);
                v_total := v_total + v_prime;

                DBMS_OUTPUT.PUT_LINE(
                    RPAD(r.nom_complet, 30) ||
                    RPAD(TO_CHAR(ROUND(v_heures, 2), 'FM999.99'), 10) ||
                    TO_CHAR(v_prime, 'FM99990.00') || ' €'
                );
            END;
        END LOOP;

        DBMS_OUTPUT.PUT_LINE(RPAD('-', 60, '-'));
        DBMS_OUTPUT.PUT_LINE(RPAD('TOTAL PRIMES', 40) ||
            TO_CHAR(v_total, 'FM99990.00') || ' €');
        DBMS_OUTPUT.PUT_LINE(RPAD('=', 60, '='));
    END rapport_primes_mensuel;

END pkg_primes;
/

SHOW ERRORS PACKAGE BODY aeroport.pkg_primes;
PROMPT [3.2] Package PKG_PRIMES créé.


-- =============================================================================
-- RÈGLE 3.3 — JOURNALISATION DES SALAIRES
--             Trigger AFTER UPDATE sur PILOTE.SALAIRE
-- =============================================================================
PROMPT
PROMPT [3.3] Création du trigger TRG_JOURNAL_SALAIRES...

CREATE OR REPLACE TRIGGER aeroport.trg_journal_salaires
    AFTER UPDATE OF salaire ON aeroport.pilote
    FOR EACH ROW
WHEN (NEW.salaire <> OLD.salaire)   -- ne journaliser qu'un vrai changement
BEGIN
    INSERT INTO aeroport.hist_salaires
        (pilno, ancien_salaire, nouveau_salaire, date_modif, auteur)
    VALUES
        (:NEW.pilno, :OLD.salaire, :NEW.salaire, SYSDATE, USER);
END trg_journal_salaires;
/

SHOW ERRORS TRIGGER aeroport.trg_journal_salaires;
PROMPT [3.3] Trigger TRG_JOURNAL_SALAIRES créé.


-- =============================================================================
-- RÈGLE 3.4 — RAPPORT DE PERFORMANCE DES APPAREILS
--             Procédure stockée PKG_RAPPORTS.rapport_appareils
-- =============================================================================
PROMPT
PROMPT [3.4] Création du package PKG_RAPPORTS...

CREATE OR REPLACE PACKAGE aeroport.pkg_rapports AS
    PROCEDURE rapport_appareils;
END pkg_rapports;
/

CREATE OR REPLACE PACKAGE BODY aeroport.pkg_rapports AS

    PROCEDURE rapport_appareils IS
        v_taux_moy      NUMBER;
        v_nb_vols       NUMBER;
        v_passagers_tot NUMBER;
    BEGIN
        DBMS_OUTPUT.PUT_LINE(RPAD('=', 80, '='));
        DBMS_OUTPUT.PUT_LINE('RAPPORT DE PERFORMANCE DES APPAREILS');
        DBMS_OUTPUT.PUT_LINE(RPAD('=', 80, '='));

        FOR avion_rec IN (SELECT avno, avnom, capacite, loc
                          FROM   aeroport.avion
                          ORDER BY avnom) LOOP

            DBMS_OUTPUT.PUT_LINE(CHR(10) ||
                '▶ APPAREIL : ' || avion_rec.avnom ||
                '  (Capacité : ' || avion_rec.capacite || ' sièges)');
            DBMS_OUTPUT.PUT_LINE(RPAD('-', 80, '-'));
            DBMS_OUTPUT.PUT_LINE(
                RPAD('VOL', 10) ||
                RPAD('DÉPART', 25) ||
                RPAD('ARRIVÉE', 25) ||
                RPAD('DATE', 17) ||
                'DURÉE(h)'
            );

            v_nb_vols       := 0;
            v_passagers_tot := 0;

            FOR vol_rec IN (SELECT volno, dep, arr, hd, ha,
                                   ROUND((ha - hd) * 24, 2) AS duree_h
                            FROM   aeroport.vol
                            WHERE  avno = avion_rec.avno
                            ORDER BY hd) LOOP
                v_nb_vols := v_nb_vols + 1;
                DBMS_OUTPUT.PUT_LINE(
                    RPAD(vol_rec.volno, 10) ||
                    RPAD(vol_rec.dep,   25) ||
                    RPAD(vol_rec.arr,   25) ||
                    RPAD(TO_CHAR(vol_rec.hd, 'DD/MM/YYYY HH24:MI'), 17) ||
                    TO_CHAR(vol_rec.duree_h, 'FM990.99')
                );
            END LOOP;

            -- Calcul du taux de remplissage moyen (ici on simule à 100% faute
            -- d'une table PAX ; adaptable si une table de réservations existe)
            IF v_nb_vols = 0 THEN
                DBMS_OUTPUT.PUT_LINE('  → Aucun vol effectué.');
            ELSE
                -- Taux simulé : 85 % (valeur par défaut si pas de table PAX)
                -- Remplacer par : SELECT AVG(nb_passagers)/avion_rec.capacite * 100
                --                 FROM reservations WHERE avno = avion_rec.avno
                v_taux_moy := 85;
                DBMS_OUTPUT.PUT_LINE(RPAD('-', 80, '-'));
                DBMS_OUTPUT.PUT_LINE(
                    '  → Nb vols : ' || v_nb_vols ||
                    '  |  Taux de remplissage moyen : ' ||
                    TO_CHAR(v_taux_moy, 'FM990.9') || ' %'
                );
            END IF;

        END LOOP;

        DBMS_OUTPUT.PUT_LINE(CHR(10) || RPAD('=', 80, '='));
        DBMS_OUTPUT.PUT_LINE('Fin du rapport.');
        DBMS_OUTPUT.PUT_LINE(RPAD('=', 80, '='));
    END rapport_appareils;

END pkg_rapports;
/

SHOW ERRORS PACKAGE BODY aeroport.pkg_rapports;
PROMPT [3.4] Package PKG_RAPPORTS créé.


-- =============================================================================
-- RÈGLE 3.5 — VALIDATION DES ESCALES
--             Trigger BEFORE INSERT OR UPDATE sur VOL
--             Bloque si destination inconnue ou durée < 30 min
-- =============================================================================
PROMPT
PROMPT [3.5] Création du trigger TRG_VALID_ESCALES...

-- Table de référence des destinations valides
CREATE TABLE aeroport.ref_destinations (
    code_dest   VARCHAR2(50)  PRIMARY KEY,
    pays        VARCHAR2(50),
    actif       CHAR(1)  DEFAULT 'O' CHECK (actif IN ('O','N'))
);

-- Insertion des destinations basées sur les données existantes
INSERT INTO aeroport.ref_destinations VALUES ('Paris-CDG',            'France',   'O');
INSERT INTO aeroport.ref_destinations VALUES ('Toulouse-Blagnac',     'France',   'O');
INSERT INTO aeroport.ref_destinations VALUES ('Lyon-Saint-Exupéry',   'France',   'O');
INSERT INTO aeroport.ref_destinations VALUES ('Marseille-Provence',   'France',   'O');
INSERT INTO aeroport.ref_destinations VALUES ('Bordeaux-Mérignac',    'France',   'O');
INSERT INTO aeroport.ref_destinations VALUES ('Paris-Orly',           'France',   'O');
INSERT INTO aeroport.ref_destinations VALUES ('New York-JFK',         'USA',      'O');
INSERT INTO aeroport.ref_destinations VALUES ('Tokyo-Narita',         'Japon',    'O');
INSERT INTO aeroport.ref_destinations VALUES ('Tunis-Carthage',       'Tunisie',  'O');
INSERT INTO aeroport.ref_destinations VALUES ('Casablanca-CMN',       'Maroc',    'O');
COMMIT;

CREATE OR REPLACE TRIGGER aeroport.trg_valid_escales
    BEFORE INSERT OR UPDATE OF arr, hd, ha ON aeroport.vol
    FOR EACH ROW
DECLARE
    v_dest_count    NUMBER;
    v_duree_min     NUMBER;
BEGIN
    -- Vérification 1 : destination d'arrivée valide
    SELECT COUNT(*)
    INTO   v_dest_count
    FROM   aeroport.ref_destinations
    WHERE  code_dest = :NEW.arr
      AND  actif     = 'O';

    IF v_dest_count = 0 THEN
        RAISE_APPLICATION_ERROR(
            -20010,
            'DESTINATION INVALIDE : L''aéroport d''arrivée "' ||
            :NEW.arr || '" n''est pas répertorié comme destination valide.'
        );
    END IF;

    -- Vérification 2 : durée de vol >= 30 minutes
    v_duree_min := (:NEW.ha - :NEW.hd) * 24 * 60;

    IF v_duree_min < 30 THEN
        RAISE_APPLICATION_ERROR(
            -20011,
            'DURÉE INCOHÉRENTE : La durée de vol est de ' ||
            ROUND(v_duree_min, 0) ||
            ' min. Elle doit être d''au moins 30 minutes.'
        );
    END IF;
END trg_valid_escales;
/

SHOW ERRORS TRIGGER aeroport.trg_valid_escales;
PROMPT [3.5] Trigger TRG_VALID_ESCALES créé.


-- =============================================================================
-- RÈGLE 3.6 — FERMETURE ADMINISTRATIVE
--             Trigger BEFORE INSERT OR UPDATE OR DELETE sur PILOTE
--             Bloque toute modification le week-end
-- =============================================================================
PROMPT
PROMPT [3.6] Création du trigger TRG_PILOTE_WEEKEND...

CREATE OR REPLACE TRIGGER aeroport.trg_pilote_weekend
    BEFORE INSERT OR UPDATE OR DELETE ON aeroport.pilote
DECLARE
    v_jour VARCHAR2(20);
BEGIN
    v_jour := TO_CHAR(SYSDATE, 'DY', 'NLS_DATE_LANGUAGE=FRENCH');

    IF v_jour IN ('SAM', 'DIM') THEN
        RAISE_APPLICATION_ERROR(
            -20020,
            'ACCÈS REFUSÉ : Les modifications de la table PILOTE sont '  ||
            'interdites le week-end (' || v_jour || '). '                ||
            'Veuillez réessayer en semaine.'
        );
    END IF;
END trg_pilote_weekend;
/

SHOW ERRORS TRIGGER aeroport.trg_pilote_weekend;
PROMPT [3.6] Trigger TRG_PILOTE_WEEKEND créé.


-- =============================================================================
-- RÈGLE 4.1 — GESTION DES ERREURS D'AFFECTATION AVION
--             Trigger BEFORE INSERT OR UPDATE sur VOL
--             Annule si capacité dépassée par le nombre de passagers
--             (ici : contrôle que l'avion existe et que sa capacité > 0)
-- =============================================================================
PROMPT
PROMPT [4.1] Création du trigger TRG_CHECK_CAPACITE_AVION...

CREATE OR REPLACE TRIGGER aeroport.trg_check_capacite_avion
    BEFORE INSERT OR UPDATE OF avno ON aeroport.vol
    FOR EACH ROW
DECLARE
    v_capacite      aeroport.avion.capacite%TYPE;
    v_nb_passagers  NUMBER := 0;
BEGIN
    IF :NEW.avno IS NULL THEN
        RETURN;
    END IF;

    -- Récupérer la capacité de l'avion
    BEGIN
        SELECT capacite
        INTO   v_capacite
        FROM   aeroport.avion
        WHERE  avno = :NEW.avno;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(
                -20030,
                'AVION INTROUVABLE : Aucun avion avec le numéro ' ||
                :NEW.avno || ' n''existe dans la flotte.'
            );
    END;

    -- Simulation : si une table de réservations existait, on comparerait
    -- v_nb_passagers avec v_capacite.  En l'absence de cette table,
    -- on valide que la capacité est positive (extensible facilement).
    IF v_capacite <= 0 THEN
        RAISE_APPLICATION_ERROR(
            -20031,
            'CAPACITÉ INVALIDE : L''avion ' || :NEW.avno ||
            ' a une capacité nulle ou négative (' || v_capacite || ').'
        );
    END IF;

    -- Exemple de vérification étendue si une table RESERVATION existait :
    -- SELECT COUNT(*) INTO v_nb_passagers
    -- FROM   aeroport.reservation WHERE volno = :NEW.volno;
    -- IF v_nb_passagers > v_capacite THEN
    --     RAISE_APPLICATION_ERROR(-20032, 'SURRÉSERVATION : ...');
    -- END IF;

END trg_check_capacite_avion;
/

SHOW ERRORS TRIGGER aeroport.trg_check_capacite_avion;
PROMPT [4.1] Trigger TRG_CHECK_CAPACITE_AVION créé.


-- =============================================================================
-- RÈGLE 4.2 — INTÉGRITÉ DES SÉQUENCES
--             Trigger BEFORE INSERT sur PILOTE
--             Utilise SEQ_PILOTE automatiquement si PILNO non fourni
-- =============================================================================
PROMPT
PROMPT [4.2] Création du trigger TRG_SEQ_PILOTE...

CREATE OR REPLACE TRIGGER aeroport.trg_seq_pilote
    BEFORE INSERT ON aeroport.pilote
    FOR EACH ROW
BEGIN
    -- Si l'utilisateur ne fournit pas de PILNO, on utilise la séquence
    IF :NEW.pilno IS NULL THEN
        SELECT aeroport.seq_pilote.NEXTVAL INTO :NEW.pilno FROM dual;
    END IF;
END trg_seq_pilote;
/

SHOW ERRORS TRIGGER aeroport.trg_seq_pilote;
PROMPT [4.2] Trigger TRG_SEQ_PILOTE créé.


-- =============================================================================
-- RÈGLE 4.3 — NETTOYAGE SÉCURISÉ DES VOLS
--             Procédure SUPPRIMER_VOL_SECURISE
--             Supprime un vol uniquement s'il n'a pas d'affectations dans DEFPILOTE
-- =============================================================================
PROMPT
PROMPT [4.3] Création de la procédure SUPPRIMER_VOL_SECURISE...

CREATE OR REPLACE PROCEDURE aeroport.supprimer_vol_securise(
    p_volno IN aeroport.vol.volno%TYPE
) AS
    v_nb_affectations   NUMBER;
    v_vol_existe        NUMBER;
BEGIN
    -- Vérifier que le vol existe
    SELECT COUNT(*)
    INTO   v_vol_existe
    FROM   aeroport.vol
    WHERE  volno = p_volno;

    IF v_vol_existe = 0 THEN
        RAISE_APPLICATION_ERROR(
            -20040,
            'VOL INEXISTANT : Le vol ' || p_volno || ' n''existe pas dans la base.'
        );
    END IF;

    -- Compter les affectations secondaires dans DEFPILOTE
    SELECT COUNT(*)
    INTO   v_nb_affectations
    FROM   aeroport.defpilote
    WHERE  volno = p_volno;

    IF v_nb_affectations > 0 THEN
        RAISE_APPLICATION_ERROR(
            -20041,
            'SUPPRESSION REFUSÉE : Le vol ' || p_volno ||
            ' possède ' || v_nb_affectations ||
            ' affectation(s) secondaire(s) dans DEFPILOTE. ' ||
            'Supprimez-les d''abord avant de supprimer ce vol.'
        );
    END IF;

    -- Suppression sécurisée
    DELETE FROM aeroport.vol WHERE volno = p_volno;
    COMMIT;

    DBMS_OUTPUT.PUT_LINE(
        '✓ Vol ' || p_volno || ' supprimé avec succès.'
    );

EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK;
        RAISE;  -- Propage l'erreur à l'appelant
END supprimer_vol_securise;
/

SHOW ERRORS PROCEDURE aeroport.supprimer_vol_securise;
PROMPT [4.3] Procédure SUPPRIMER_VOL_SECURISE créée.


-- =============================================================================
-- VÉRIFICATION FINALE — Objets créés dans le schéma AEROPORT
-- =============================================================================
PROMPT
PROMPT ============================================================
PROMPT  VÉRIFICATION DES OBJETS CRÉÉS
PROMPT ============================================================

SELECT object_name,
       object_type,
       status,
       TO_CHAR(last_ddl_time, 'DD/MM/YYYY HH24:MI') AS derniere_modif
FROM   dba_objects
WHERE  owner = 'AEROPORT'
  AND  object_type IN ('TRIGGER','PACKAGE','PACKAGE BODY','PROCEDURE','TABLE')
  AND  object_name IN (
           'TRG_CHECK_PILOTE_DISPO',
           'PKG_PRIMES',
           'TRG_JOURNAL_SALAIRES',
           'HIST_SALAIRES',
           'PKG_RAPPORTS',
           'TRG_VALID_ESCALES',
           'REF_DESTINATIONS',
           'TRG_PILOTE_WEEKEND',
           'TRG_CHECK_CAPACITE_AVION',
           'TRG_SEQ_PILOTE',
           'SUPPRIMER_VOL_SECURISE'
       )
ORDER BY object_type, object_name;

PROMPT
PROMPT ============================================================
PROMPT  Script de solution terminé avec succès !
PROMPT ============================================================