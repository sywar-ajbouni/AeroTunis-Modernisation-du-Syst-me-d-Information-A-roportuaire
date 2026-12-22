-- =============================================================================
--  MINI-PROJET AEROTUNIS — JOURNAL DE TESTS
--  Étapes 3 & 4 : Validation de chaque règle de gestion
--
--  Instructions :
--    1. Exécuter aeroport_setup.sql
--    2. Exécuter aerotunis_solution.sql
--    3. Exécuter ce script et vérifier les résultats attendus
--
--  Convention :
--    [OK]   = résultat attendu (succès ou erreur intentionnelle)
--    [FAIL] = dysfonctionnement à corriger
-- =============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED
SET FEEDBACK ON

PROMPT ============================================================
PROMPT  JOURNAL DE TESTS — AEROTUNIS
PROMPT ============================================================


-- =============================================================================
-- TEST 3.1 — DISPONIBILITÉ DES PILOTES (TRG_CHECK_PILOTE_DISPO)
-- =============================================================================
PROMPT
PROMPT ============================================================
PROMPT  TEST 3.1 — Disponibilité des Pilotes
PROMPT ============================================================

-- ── Test 3.1.A : DOIT RÉUSSIR — pilote libre sur ce créneau ─────────────────
PROMPT
PROMPT [Test 3.1.A] Insertion d''un vol sans conflit horaire — DOIT RÉUSSIR
BEGIN
    INSERT INTO aeroport.vol VALUES (
        'TEST001',
        'Tunis-Carthage', 'Paris-CDG',
        TO_DATE('2025-07-01 06:00','YYYY-MM-DD HH24:MI'),
        TO_DATE('2025-07-01 08:30','YYYY-MM-DD HH24:MI'),
        (SELECT avno FROM aeroport.avion WHERE avnom = 'ATR 72-600'),
        (SELECT pilno FROM aeroport.pilote WHERE nom = 'Albaric')
    );
    DBMS_OUTPUT.PUT_LINE('[OK] Vol TEST001 inséré — Pilote Albaric disponible.');
    ROLLBACK;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('[FAIL] Erreur inattendue : ' || SQLERRM);
        ROLLBACK;
END;
/

-- ── Test 3.1.B : DOIT ÉCHOUER — même pilote, horaires qui se chevauchent ────
-- Laroche est déjà sur AF101 : 15/06/2025 08:00 → 09:10
PROMPT
PROMPT [Test 3.1.B] Chevauchement horaire pour le pilote Laroche — DOIT ÉCHOUER (-20001)
BEGIN
    INSERT INTO aeroport.vol VALUES (
        'TEST002',
        'Tunis-Carthage', 'Paris-CDG',
        TO_DATE('2025-06-15 08:30','YYYY-MM-DD HH24:MI'),
        TO_DATE('2025-06-15 11:00','YYYY-MM-DD HH24:MI'),
        (SELECT avno FROM aeroport.avion WHERE avnom = 'ATR 72-600'),
        (SELECT pilno FROM aeroport.pilote WHERE nom = 'Laroche')
    );
    DBMS_OUTPUT.PUT_LINE('[FAIL] Le trigger n''a pas bloqué le conflit !');
    ROLLBACK;
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -20001 THEN
            DBMS_OUTPUT.PUT_LINE('[OK] Conflit détecté et bloqué : ' || SQLERRM);
        ELSE
            DBMS_OUTPUT.PUT_LINE('[FAIL] Erreur inattendue : ' || SQLERRM);
        END IF;
        ROLLBACK;
END;
/


-- =============================================================================
-- TEST 3.2 — CALCULATEUR DE PRIMES (PKG_PRIMES)
-- =============================================================================
PROMPT
PROMPT ============================================================
PROMPT  TEST 3.2 — Calculateur de Primes
PROMPT ============================================================

-- ── Test 3.2.A : Prime d'un pilote avec vols en juin 2025 ───────────────────
PROMPT
PROMPT [Test 3.2.A] Calcul de prime pour le pilote Ferrand (juin 2025)
DECLARE
    v_prime NUMBER;
    v_pilno aeroport.pilote.pilno%TYPE;
BEGIN
    SELECT pilno INTO v_pilno
    FROM   aeroport.pilote WHERE nom = 'Ferrand';

    v_prime := aeroport.pkg_primes.calculer_prime(v_pilno, 6, 2025);
    DBMS_OUTPUT.PUT_LINE('[OK] Prime Ferrand (juin 2025) = ' ||
        TO_CHAR(v_prime, 'FM99990.00') || ' €  (vol AF305 : 8h30)');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('[FAIL] ' || SQLERRM);
END;
/

-- ── Test 3.2.B : Rapport complet de primes ───────────────────────────────────
PROMPT
PROMPT [Test 3.2.B] Rapport mensuel de primes (juin 2025)
BEGIN
    aeroport.pkg_primes.rapport_primes_mensuel(6, 2025);
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('[FAIL] ' || SQLERRM);
END;
/

-- ── Test 3.2.C : Prime zéro pour un pilote sans vol ─────────────────────────
PROMPT
PROMPT [Test 3.2.C] Prime nulle pour pilote sans vol en juillet 2025
DECLARE
    v_prime NUMBER;
    v_pilno aeroport.pilote.pilno%TYPE;
BEGIN
    SELECT pilno INTO v_pilno
    FROM   aeroport.pilote WHERE nom = 'Laroche';

    v_prime := aeroport.pkg_primes.calculer_prime(v_pilno, 7, 2025);
    IF v_prime = 0 THEN
        DBMS_OUTPUT.PUT_LINE('[OK] Prime = 0 € — aucun vol en juillet 2025.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('[FAIL] Prime inattendue : ' || v_prime);
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('[FAIL] ' || SQLERRM);
END;
/


-- =============================================================================
-- TEST 3.3 — JOURNALISATION DES SALAIRES (TRG_JOURNAL_SALAIRES)
-- =============================================================================
PROMPT
PROMPT ============================================================
PROMPT  TEST 3.3 — Journalisation des Salaires
PROMPT ============================================================

-- ── Test 3.3.A : Modification de salaire — trace créée ──────────────────────
PROMPT
PROMPT [Test 3.3.A] Modification du salaire de Martin — trace attendue dans HIST_SALAIRES
DECLARE
    v_pilno  aeroport.pilote.pilno%TYPE;
    v_count  NUMBER;
BEGIN
    SELECT pilno INTO v_pilno
    FROM   aeroport.pilote WHERE nom = 'Martin';

    -- Sauvegarde du nombre de lignes avant
    SELECT COUNT(*) INTO v_count FROM aeroport.hist_salaires WHERE pilno = v_pilno;

    UPDATE aeroport.pilote SET salaire = 5200 WHERE pilno = v_pilno;

    DECLARE
        v_count_apres NUMBER;
    BEGIN
        SELECT COUNT(*) INTO v_count_apres
        FROM   aeroport.hist_salaires WHERE pilno = v_pilno;

        IF v_count_apres = v_count + 1 THEN
            DBMS_OUTPUT.PUT_LINE('[OK] Trace créée dans HIST_SALAIRES.');
        ELSE
            DBMS_OUTPUT.PUT_LINE('[FAIL] Aucune trace ajoutée.');
        END IF;
    END;
    ROLLBACK;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('[FAIL] ' || SQLERRM);
        ROLLBACK;
END;
/

-- ── Test 3.3.B : Pas de trace si salaire inchangé ───────────────────────────
PROMPT
PROMPT [Test 3.3.B] Mise à jour sans changement de salaire — PAS de trace
DECLARE
    v_pilno  aeroport.pilote.pilno%TYPE;
    v_sal    aeroport.pilote.salaire%TYPE;
    v_count  NUMBER;
BEGIN
    SELECT pilno, salaire INTO v_pilno, v_sal
    FROM   aeroport.pilote WHERE nom = 'Nguyen';

    SELECT COUNT(*) INTO v_count FROM aeroport.hist_salaires WHERE pilno = v_pilno;

    UPDATE aeroport.pilote SET salaire = v_sal WHERE pilno = v_pilno;

    DECLARE
        v_count_apres NUMBER;
    BEGIN
        SELECT COUNT(*) INTO v_count_apres
        FROM   aeroport.hist_salaires WHERE pilno = v_pilno;

        IF v_count_apres = v_count THEN
            DBMS_OUTPUT.PUT_LINE('[OK] Pas de trace — salaire identique.');
        ELSE
            DBMS_OUTPUT.PUT_LINE('[FAIL] Trace créée à tort.');
        END IF;
    END;
    ROLLBACK;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('[FAIL] ' || SQLERRM);
        ROLLBACK;
END;
/


-- =============================================================================
-- TEST 3.4 — RAPPORT DE PERFORMANCE DES APPAREILS (PKG_RAPPORTS)
-- =============================================================================
PROMPT
PROMPT ============================================================
PROMPT  TEST 3.4 — Rapport de Performance des Appareils
PROMPT ============================================================

PROMPT
PROMPT [Test 3.4.A] Exécution du rapport appareils
BEGIN
    aeroport.pkg_rapports.rapport_appareils;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('[FAIL] ' || SQLERRM);
END;
/


-- =============================================================================
-- TEST 3.5 — VALIDATION DES ESCALES (TRG_VALID_ESCALES)
-- =============================================================================
PROMPT
PROMPT ============================================================
PROMPT  TEST 3.5 — Validation des Escales
PROMPT ============================================================

-- ── Test 3.5.A : DOIT RÉUSSIR — destination valide, durée > 30 min ──────────
PROMPT
PROMPT [Test 3.5.A] Vol valide (destination connue, durée 90 min) — DOIT RÉUSSIR
BEGIN
    INSERT INTO aeroport.vol VALUES (
        'TEST003',
        'Paris-CDG', 'Tunis-Carthage',
        TO_DATE('2025-07-10 09:00','YYYY-MM-DD HH24:MI'),
        TO_DATE('2025-07-10 10:30','YYYY-MM-DD HH24:MI'),
        (SELECT avno FROM aeroport.avion WHERE avnom = 'Airbus A320'),
        (SELECT pilno FROM aeroport.pilote WHERE nom = 'Labat')
    );
    DBMS_OUTPUT.PUT_LINE('[OK] Vol TEST003 accepté.');
    ROLLBACK;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('[FAIL] Erreur inattendue : ' || SQLERRM);
        ROLLBACK;
END;
/

-- ── Test 3.5.B : DOIT ÉCHOUER — destination inconnue ────────────────────────
PROMPT
PROMPT [Test 3.5.B] Destination invalide ''VILLE_INCONNUE'' — DOIT ÉCHOUER (-20010)
BEGIN
    INSERT INTO aeroport.vol VALUES (
        'TEST004',
        'Paris-CDG', 'VILLE_INCONNUE',
        TO_DATE('2025-07-10 09:00','YYYY-MM-DD HH24:MI'),
        TO_DATE('2025-07-10 10:30','YYYY-MM-DD HH24:MI'),
        (SELECT avno FROM aeroport.avion WHERE avnom = 'Airbus A320'),
        (SELECT pilno FROM aeroport.pilote WHERE nom = 'Labat')
    );
    DBMS_OUTPUT.PUT_LINE('[FAIL] Le trigger n''a pas bloqué la destination invalide !');
    ROLLBACK;
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -20010 THEN
            DBMS_OUTPUT.PUT_LINE('[OK] Destination invalide bloquée : ' || SQLERRM);
        ELSE
            DBMS_OUTPUT.PUT_LINE('[FAIL] Erreur inattendue : ' || SQLERRM);
        END IF;
        ROLLBACK;
END;
/

-- ── Test 3.5.C : DOIT ÉCHOUER — durée de vol < 30 minutes ───────────────────
PROMPT
PROMPT [Test 3.5.C] Durée de vol = 10 min — DOIT ÉCHOUER (-20011)
BEGIN
    INSERT INTO aeroport.vol VALUES (
        'TEST005',
        'Paris-CDG', 'Paris-Orly',
        TO_DATE('2025-07-10 09:00','YYYY-MM-DD HH24:MI'),
        TO_DATE('2025-07-10 09:10','YYYY-MM-DD HH24:MI'),
        (SELECT avno FROM aeroport.avion WHERE avnom = 'Airbus A320'),
        (SELECT pilno FROM aeroport.pilote WHERE nom = 'Labat')
    );
    DBMS_OUTPUT.PUT_LINE('[FAIL] Le trigger n''a pas bloqué la durée incohérente !');
    ROLLBACK;
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -20011 THEN
            DBMS_OUTPUT.PUT_LINE('[OK] Durée incohérente bloquée : ' || SQLERRM);
        ELSE
            DBMS_OUTPUT.PUT_LINE('[FAIL] Erreur inattendue : ' || SQLERRM);
        END IF;
        ROLLBACK;
END;
/


-- =============================================================================
-- TEST 3.6 — FERMETURE ADMINISTRATIVE WEEK-END (TRG_PILOTE_WEEKEND)
-- =============================================================================
PROMPT
PROMPT ============================================================
PROMPT  TEST 3.6 — Fermeture Administrative Week-End
PROMPT ============================================================

-- ── Test 3.6.A : Simulation d''un INSERT (résultat dépend du jour réel) ──────
PROMPT
PROMPT [Test 3.6.A] Tentative de modification de PILOTE
DECLARE
    v_jour VARCHAR2(20);
BEGIN
    v_jour := TO_CHAR(SYSDATE, 'DY', 'NLS_DATE_LANGUAGE=FRENCH');
    DBMS_OUTPUT.PUT_LINE('Jour actuel : ' || v_jour);

    BEGIN
        INSERT INTO aeroport.pilote (pilno, nom, prenom, age, salaire)
        VALUES (aeroport.seq_pilote.NEXTVAL, 'TestWE', 'Test', 30, 4000);

        IF v_jour IN ('SAM', 'DIM') THEN
            DBMS_OUTPUT.PUT_LINE('[FAIL] L''insertion aurait dû être bloquée le week-end !');
        ELSE
            DBMS_OUTPUT.PUT_LINE('[OK] Insertion acceptée en semaine.');
        END IF;
        ROLLBACK;
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = -20020 THEN
                IF v_jour IN ('SAM', 'DIM') THEN
                    DBMS_OUTPUT.PUT_LINE('[OK] Modification bloquée le week-end : ' || SQLERRM);
                ELSE
                    DBMS_OUTPUT.PUT_LINE('[FAIL] Blocage inattendu en semaine : ' || SQLERRM);
                END IF;
            ELSE
                DBMS_OUTPUT.PUT_LINE('[FAIL] Erreur inattendue : ' || SQLERRM);
            END IF;
            ROLLBACK;
    END;
END;
/


-- =============================================================================
-- TEST 4.1 — GESTION DES ERREURS D'AFFECTATION AVION (TRG_CHECK_CAPACITE_AVION)
-- =============================================================================
PROMPT
PROMPT ============================================================
PROMPT  TEST 4.1 — Vérification de la Capacité Avion
PROMPT ============================================================

-- ── Test 4.1.A : DOIT RÉUSSIR — avion valide ─────────────────────────────────
PROMPT
PROMPT [Test 4.1.A] Affectation avec avion valide — DOIT RÉUSSIR
BEGIN
    INSERT INTO aeroport.vol VALUES (
        'TEST006',
        'Tunis-Carthage', 'Casablanca-CMN',
        TO_DATE('2025-07-15 08:00','YYYY-MM-DD HH24:MI'),
        TO_DATE('2025-07-15 10:00','YYYY-MM-DD HH24:MI'),
        (SELECT avno FROM aeroport.avion WHERE avnom = 'Airbus A350-900'),
        (SELECT pilno FROM aeroport.pilote WHERE nom = 'Nguyen')
    );
    DBMS_OUTPUT.PUT_LINE('[OK] Vol TEST006 inséré avec avion valide.');
    ROLLBACK;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('[FAIL] Erreur inattendue : ' || SQLERRM);
        ROLLBACK;
END;
/

-- ── Test 4.1.B : DOIT ÉCHOUER — avion inexistant ────────────────────────────
PROMPT
PROMPT [Test 4.1.B] Avion inexistant (avno=9999) — DOIT ÉCHOUER (-20030)
BEGIN
    INSERT INTO aeroport.vol VALUES (
        'TEST007',
        'Tunis-Carthage', 'Paris-CDG',
        TO_DATE('2025-07-15 08:00','YYYY-MM-DD HH24:MI'),
        TO_DATE('2025-07-15 10:30','YYYY-MM-DD HH24:MI'),
        9999,  -- avion inexistant
        (SELECT pilno FROM aeroport.pilote WHERE nom = 'Nguyen')
    );
    DBMS_OUTPUT.PUT_LINE('[FAIL] Le trigger n''a pas bloqué l''avion inexistant !');
    ROLLBACK;
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE IN (-20030, -2291) THEN  -- -2291 = ORA FK violation
            DBMS_OUTPUT.PUT_LINE('[OK] Avion inexistant bloqué : ' || SQLERRM);
        ELSE
            DBMS_OUTPUT.PUT_LINE('[INFO] Code erreur : ' || SQLCODE || ' — ' || SQLERRM);
        END IF;
        ROLLBACK;
END;
/


-- =============================================================================
-- TEST 4.2 — INTÉGRITÉ DES SÉQUENCES (TRG_SEQ_PILOTE)
-- =============================================================================
PROMPT
PROMPT ============================================================
PROMPT  TEST 4.2 — Intégrité des Séquences
PROMPT ============================================================

-- ── Test 4.2.A : INSERT sans fournir PILNO — séquence utilisée automatiquement
PROMPT
PROMPT [Test 4.2.A] Insertion pilote sans PILNO — séquence auto
DECLARE
    v_pilno_avant  NUMBER;
    v_pilno_insere NUMBER;
BEGIN
    SELECT last_number INTO v_pilno_avant
    FROM   user_sequences WHERE sequence_name = 'SEQ_PILOTE';

    INSERT INTO aeroport.pilote (nom, prenom, age, salaire)
    VALUES ('Dupuis', 'Luc', 35, 4600)
    RETURNING pilno INTO v_pilno_insere;

    DBMS_OUTPUT.PUT_LINE('[OK] Pilote inséré avec PILNO = ' ||
        v_pilno_insere || ' (séquence utilisée automatiquement).');
    ROLLBACK;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('[FAIL] ' || SQLERRM);
        ROLLBACK;
END;
/

-- ── Test 4.2.B : INSERT avec PILNO explicite — doit aussi fonctionner ────────
PROMPT
PROMPT [Test 4.2.B] Insertion pilote avec PILNO explicite (9999)
BEGIN
    INSERT INTO aeroport.pilote (pilno, nom, prenom, age, salaire)
    VALUES (9999, 'Explicit', 'Test', 40, 5000);
    DBMS_OUTPUT.PUT_LINE('[OK] Pilote inséré avec PILNO explicite 9999.');
    ROLLBACK;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('[FAIL] ' || SQLERRM);
        ROLLBACK;
END;
/


-- =============================================================================
-- TEST 4.3 — NETTOYAGE SÉCURISÉ DES VOLS (SUPPRIMER_VOL_SECURISE)
-- =============================================================================
PROMPT
PROMPT ============================================================
PROMPT  TEST 4.3 — Nettoyage Sécurisé des Vols
PROMPT ============================================================

-- ── Test 4.3.A : DOIT ÉCHOUER — AF305 a des affectations dans DEFPILOTE ──────
PROMPT
PROMPT [Test 4.3.A] Suppression de AF305 (a des affectations) — DOIT ÉCHOUER (-20041)
BEGIN
    aeroport.supprimer_vol_securise('AF305');
    DBMS_OUTPUT.PUT_LINE('[FAIL] La procédure aurait dû refuser la suppression !');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -20041 THEN
            DBMS_OUTPUT.PUT_LINE('[OK] Suppression refusée (affectations existantes) : ' || SQLERRM);
        ELSE
            DBMS_OUTPUT.PUT_LINE('[FAIL] Code erreur inattendu : ' || SQLCODE || ' — ' || SQLERRM);
        END IF;
END;
/

-- ── Test 4.3.B : DOIT RÉUSSIR — AF612 n'a pas d'affectations secondaires ─────
PROMPT
PROMPT [Test 4.3.B] Suppression de AF612 (aucune affectation) — DOIT RÉUSSIR
DECLARE
    v_count NUMBER;
BEGIN
    -- Vérifier qu'AF612 n'a pas d'entrées dans DEFPILOTE
    SELECT COUNT(*) INTO v_count
    FROM   aeroport.defpilote WHERE volno = 'AF612';

    IF v_count > 0 THEN
        DBMS_OUTPUT.PUT_LINE('[INFO] AF612 a des affectations — test ignoré.');
    ELSE
        aeroport.supprimer_vol_securise('AF612');
        -- Vérifier la suppression
        SELECT COUNT(*) INTO v_count FROM aeroport.vol WHERE volno = 'AF612';
        IF v_count = 0 THEN
            DBMS_OUTPUT.PUT_LINE('[OK] Vol AF612 supprimé avec succès.');
        ELSE
            DBMS_OUTPUT.PUT_LINE('[FAIL] Vol AF612 toujours présent après suppression.');
        END IF;
        -- Réinsertion pour ne pas casser les données de test
        INSERT INTO aeroport.vol VALUES (
            'AF612',
            'Bordeaux-Mérignac', 'Paris-CDG',
            TO_DATE('2025-06-18 16:45','YYYY-MM-DD HH24:MI'),
            TO_DATE('2025-06-18 17:55','YYYY-MM-DD HH24:MI'),
            (SELECT avno FROM aeroport.avion WHERE avnom = 'Boeing 737-800'),
            (SELECT pilno FROM aeroport.pilote WHERE nom = 'Martin')
        );
        COMMIT;
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('[FAIL] ' || SQLERRM);
        ROLLBACK;
END;
/

-- ── Test 4.3.C : DOIT ÉCHOUER — vol inexistant ───────────────────────────────
PROMPT
PROMPT [Test 4.3.C] Suppression d''un vol inexistant ''ZZZZ'' — DOIT ÉCHOUER (-20040)
BEGIN
    aeroport.supprimer_vol_securise('ZZZZ');
    DBMS_OUTPUT.PUT_LINE('[FAIL] Devrait refuser un vol inexistant !');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -20040 THEN
            DBMS_OUTPUT.PUT_LINE('[OK] Vol inexistant détecté : ' || SQLERRM);
        ELSE
            DBMS_OUTPUT.PUT_LINE('[FAIL] Code inattendu : ' || SQLCODE || ' — ' || SQLERRM);
        END IF;
END;
/


-- =============================================================================
-- RÉSUMÉ FINAL
-- =============================================================================
PROMPT
PROMPT ============================================================
PROMPT  RÉSUMÉ — ÉTAT DES OBJETS ET DONNÉES
PROMPT ============================================================

PROMPT
PROMPT >> Triggers actifs sur le schéma AEROPORT :
SELECT trigger_name, trigger_type, triggering_event,
       table_name, status
FROM   dba_triggers
WHERE  owner = 'AEROPORT'
ORDER BY trigger_name;

PROMPT
PROMPT >> Packages compilés :
SELECT object_name, object_type, status
FROM   dba_objects
WHERE  owner = 'AEROPORT'
  AND  object_type IN ('PACKAGE','PACKAGE BODY')
ORDER BY object_name;

PROMPT
PROMPT >> Contenu de HIST_SALAIRES :
SELECT h.id_hist, p.nom || ' ' || p.prenom AS pilote,
       h.ancien_salaire, h.nouveau_salaire,
       TO_CHAR(h.date_modif,'DD/MM/YYYY HH24:MI') AS date_modif,
       h.auteur
FROM   aeroport.hist_salaires h
JOIN   aeroport.pilote p ON p.pilno = h.pilno
ORDER BY h.id_hist;

PROMPT
PROMPT >> Destinations de référence :
SELECT code_dest, pays, actif FROM aeroport.ref_destinations ORDER BY pays, code_dest;

PROMPT
PROMPT ============================================================
PROMPT  Journal de tests terminé.
PROMPT ============================================================