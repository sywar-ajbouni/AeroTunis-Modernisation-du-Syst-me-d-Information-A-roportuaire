-- =============================================================================
--  00_init.sql — Script d'initialisation exécuté au démarrage du conteneur
--  Connecté automatiquement en SYS AS SYSDBA par le conteneur gvenzl
--
--  Placé dans ./scripts/ → /container-entrypoint-initdb.d/00_init.sql
--  Le préfixe 00_ garantit l'ordre d'exécution avant les autres scripts.
-- =============================================================================

-- Activer la sortie
SET SERVEROUTPUT ON SIZE UNLIMITED
SET FEEDBACK ON

PROMPT ============================================================
PROMPT  AEROTUNIS — Initialisation Docker (SYS)
PROMPT  Ce script tourne automatiquement au 1er démarrage
PROMPT ============================================================

-- Étape 1 : Exécuter le script de base depuis le répertoire monté
-- (Le conteneur gvenzl exécute les scripts dans /container-entrypoint-initdb.d/)
-- aeroport_setup.sql est copié dans ce même dossier, donc il a déjà tourné.
-- Ce fichier sert à enchaîner les scripts de sécurité (Étape 2).

PROMPT [Docker] Connexion SYS — Application des profils de sécurité...

-- =============================================================================
-- ÉTAPE 2 — SÉCURITÉ (repris ici pour être exécuté en SYS)
-- =============================================================================

-- 2.1 + 2.2 Profils de mots de passe
CREATE PROFILE profil_maintenance LIMIT
    PASSWORD_LIFE_TIME      30
    PASSWORD_GRACE_TIME     5
    PASSWORD_REUSE_TIME     180
    PASSWORD_REUSE_MAX      6
    FAILED_LOGIN_ATTEMPTS   3
    PASSWORD_LOCK_TIME      1/24
    PASSWORD_VERIFY_FUNCTION DEFAULT;

CREATE PROFILE profil_standard LIMIT
    FAILED_LOGIN_ATTEMPTS   3
    PASSWORD_LOCK_TIME      1/24
    PASSWORD_LIFE_TIME      UNLIMITED;

ALTER USER app_admin PROFILE profil_maintenance;
ALTER USER app_user  PROFILE profil_standard;
ALTER USER auditeur  PROFILE profil_standard;

PROMPT [OK] Profils de sécurité appliqués.

-- 2.3 Audit de lecture sur la vue
AUDIT SELECT ON aeroport.v_vols_detail BY ACCESS;

PROMPT [OK] Audit activé sur V_VOLS_DETAIL.

PROMPT ============================================================
PROMPT  Étape 2 terminée. Passage à la logique métier...
PROMPT ============================================================