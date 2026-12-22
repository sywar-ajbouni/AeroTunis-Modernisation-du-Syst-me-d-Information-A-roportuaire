# AeroTunis – Modernisation du Système d'Information Aéroportuaire

### Mini-Projet – Administration des Systèmes de Gestion de Bases de Données

## 1. Présentation du Projet

**AeroTunis** est un mini-projet académique réalisé dans le cadre du module **Administration des Systèmes de Gestion de Bases de Données (SGBD)**, sous la supervision du Dr. BAATI, durant l'année universitaire 2025–2026.

Ce projet consiste à moderniser le système d'information d'un aéroport à travers la mise en place d'une base de données Oracle intégrant des règles de gestion métier, des mécanismes de sécurité, des contrôles d'intégrité et l'automatisation des traitements à l'aide de PL/SQL.

L'objectif principal est de garantir la fiabilité, la sécurité et la cohérence des données liées à la gestion des vols, des pilotes et de la flotte aérienne.

## 2. Objectifs du Projet

- Mettre en place un environnement Oracle isolé et reproductible avec Docker.
- Renforcer la sécurité des comptes utilisateurs.
- Automatiser les règles de gestion métier avec des triggers PL/SQL.
- Développer des packages et des procédures stockées.
- Assurer l'intégrité et la cohérence des données.
- Mettre en place un système de journalisation des modifications sensibles.
- Tester et valider les différentes fonctionnalités développées.

## 3. Environnement Technique

| Technologie / Outil | Utilisation |
|---|---|
| Oracle Database 23c Free | Système de gestion de base de données |
| Docker | Conteneurisation de l'environnement Oracle |
| PL/SQL | Programmation des règles métier |
| SQL | Création et manipulation des données |
| SQL*Plus | Exécution des scripts SQL |
| Oracle Audit | Traçabilité des accès |
| Git / GitHub | Gestion et hébergement du projet |

### Architecture Docker

| Composant | Configuration |
|---|---|
| Image Oracle | `gvenzl/oracle-free:latest` |
| Conteneur | `oracle_aerotunis` |
| Port exposé | `1522 → 1521` |
| Volume | `oracle_data` |
| Scripts SQL | `./scripts/ → /container-entrypoint-initdb.d/` |
| Client SQL | SQL*Plus intégré au conteneur |

## 4. Organisation des Scripts SQL

Les scripts sont exécutés dans l'ordre suivant :

| Script | Description |
|---|---|
| `00_init.sql` | Configuration des profils de sécurité et de l'audit |
| `01_aeroport_setup.sql` | Création des tables, séquences et insertion des données |
| `02_solution.sql` | Implémentation des triggers, packages et procédures PL/SQL |
| `03_tests.sql` | Exécution des tests de validation |

## 5. Sécurité et Contrôle d'Accès

### 5.1 Gestion des profils utilisateurs

Création du profil `PROFIL_MAINTENANCE` avec :

- Durée de validité du mot de passe : 30 jours.
- Période de grâce : 5 jours.
- Affectation au compte `APP_ADMIN`.

### 5.2 Verrouillage automatique des comptes

Mise en place du profil `PROFIL_STANDARD` pour les utilisateurs `APP_USER` et `AUDITEUR`.

- Maximum de 3 tentatives de connexion échouées.
- Verrouillage automatique du compte.
- Déverrouillage automatique après une heure.

### 5.3 Audit des consultations

Mise en place de l'audit Oracle sur la vue `V_VOLS_DETAIL` afin d'enregistrer chaque accès en lecture.

```sql
AUDIT SELECT ON aeroport.v_vols_detail BY ACCESS;
```

## 6. Implémentation de la Logique Métier en PL/SQL

### 6.1 Contrôle de disponibilité des pilotes

**Trigger : `TRG_CHECK_PILOTE_DISPO`**

- Déclenchement avant insertion ou modification d'un vol.
- Vérification de la disponibilité du pilote.
- Détection des chevauchements horaires.
- Blocage de l'opération en cas de conflit avec l'erreur `ORA-20001`.

### 6.2 Calcul des primes des pilotes

**Package : `PKG_PRIMES`**

Ce package comprend deux programmes :

- `CALCULER_PRIME` : calcule la prime mensuelle d'un pilote selon ses heures de vol.
- `RAPPORT_PRIMES_MENSUEL` : affiche le récapitulatif mensuel des primes de tous les pilotes.

Barème de calcul :

| Heures de vol | Prime |
|---|---|
| Jusqu'à 50 heures | 30 €/heure |
| Au-delà de 50 heures | 50 €/heure |

### 6.3 Journalisation des modifications salariales

**Trigger : `TRG_JOURNAL_SALAIRES`**

- Déclenchement après modification du salaire d'un pilote.
- Enregistrement de l'ancien salaire et du nouveau salaire.
- Enregistrement de la date et de l'auteur de la modification.
- Stockage des informations dans `HIST_SALAIRES`.
- Aucune journalisation si le salaire reste identique.

### 6.4 Rapport de performance des appareils

**Package : `PKG_RAPPORTS`**

Une procédure stockée permet de :

- Parcourir les avions de la flotte.
- Afficher les vols effectués par chaque avion.
- Présenter les aéroports de départ et d'arrivée.
- Calculer la durée des vols.
- Afficher le taux moyen de remplissage par rapport à la capacité théorique.

### 6.5 Validation des escales

**Trigger : `TRG_VALID_ESCALES`**

Deux contrôles sont effectués avant insertion ou modification d'un vol :

- Vérifier que la destination existe dans `REF_DESTINATIONS`.
- Vérifier que la durée du vol est supérieure ou égale à 30 minutes.

Erreurs personnalisées :

- `ORA-20010` : destination invalide.
- `ORA-20011` : durée de vol insuffisante.

### 6.6 Fermeture administrative pendant le week-end

**Trigger : `TRG_PILOTE_WEEKEND`**

- Déclenchement avant insertion, modification ou suppression dans la table `PILOTE`.
- Blocage des opérations effectuées le samedi et le dimanche.
- Retour de l'erreur `ORA-20020`.

### 6.7 Vérification de la capacité des avions

**Trigger : `TRG_CHECK_CAPACITE_AVION`**

- Vérification de l'existence de l'avion dans la flotte.
- Contrôle de la validité de sa capacité.
- Blocage de l'opération si l'avion est introuvable avec `ORA-20030`.

### 6.8 Génération automatique des identifiants

**Trigger : `TRG_SEQ_PILOTE`**

- Déclenchement avant insertion dans la table `PILOTE`.
- Génération automatique de `PILNO` à partir de la séquence `SEQ_PILOTE` lorsque l'identifiant n'est pas fourni.
- Possibilité de conserver un identifiant explicitement fourni.

### 6.9 Suppression sécurisée des vols

**Procédure : `SUPPRIMER_VOL_SECURISE`**

Cette procédure contrôle les affectations secondaires avant toute suppression d'un vol.

- Vérification des affectations dans `DEFPILOTE`.
- Refus de suppression si des affectations existent.
- Affichage du nombre d'affectations concernées.
- Retour de l'erreur `ORA-20041` en cas de suppression interdite.
- Détection des vols inexistants avec `ORA-20040`.

## 7. Résultats des Tests

Les tests ont été exécutés à travers le script `03_tests.sql` dans l'environnement Docker.

Les résultats obtenus sont les suivants :

| Test | Fonctionnalité | Résultat obtenu |
|---|---|---|
| 3.1.A | Insertion d'un pilote disponible | OK |
| 3.1.B | Détection d'un conflit horaire | ORA-20001 |
| 3.2.A | Calcul d'une prime mensuelle | 255,00 € |
| 3.2.B | Rapport mensuel des primes | OK |
| 3.2.C | Prime sans heures de vol | 0,00 € |
| 3.3.A | Journalisation d'une modification salariale | OK |
| 3.3.B | Absence de journalisation si salaire inchangé | OK |
| 3.4 | Rapport de performance des appareils | 6 avions affichés |
| 3.5.A | Validation d'un vol correct | OK |
| 3.5.B | Destination invalide | ORA-20010 |
| 3.5.C | Durée inférieure à 30 minutes | ORA-20011 |
| 3.6 | Blocage des modifications le week-end | ORA-20020 |
| 4.1.A | Affectation d'un avion valide | OK |
| 4.1.B | Avion inexistant | ORA-20030 |
| 4.2.A | Génération automatique de PILNO | 110 |
| 4.2.B | Insertion avec PILNO explicite | OK |
| 4.3.A | Suppression avec affectations existantes | ORA-20041 |
| 4.3.B | Suppression d'un vol sans affectation | OK |
| 4.3.C | Détection d'un vol inexistant | ORA-20040 |

**Bilan : 19 tests réalisés avec succès.**

## 8. Installation et Exécution

### Prérequis

- Docker Desktop installé et fonctionnel.
- Git installé.
- Un terminal (PowerShell, CMD ou terminal Linux).

### Lancement du projet

1. Cloner le dépôt GitHub :

```bash
git clone YOUR_REPOSITORY_URL
```

2. Accéder au répertoire du projet :

```bash
cd AeroTunis
```

3. Démarrer l'environnement Docker selon la configuration du projet :

```bash
docker compose up -d
```

4. Vérifier l'état du conteneur :

```bash
docker ps
```

5. Accéder à SQL*Plus dans le conteneur :

```bash
docker exec -it oracle_aerotunis sqlplus / as sysdba
```

6. Exécuter les scripts SQL dans l'ordre indiqué dans la section 4 si leur exécution automatique n'a pas déjà été effectuée lors de l'initialisation du conteneur.

## 9. Compétences Techniques Mobilisées

Ce mini-projet permet de mettre en pratique plusieurs compétences :

- Administration d'une base de données Oracle.
- Conteneurisation avec Docker.
- Programmation SQL et PL/SQL.
- Création et gestion des triggers.
- Développement de packages et procédures stockées.
- Gestion des profils et des privilèges utilisateurs.
- Audit et traçabilité des opérations.
- Contrôle de l'intégrité des données.
- Automatisation des règles de gestion métier.
- Tests et validation des traitements SQL.

## 10. Conclusion

Le mini-projet AeroTunis a permis de concevoir une solution de modernisation du système d'information aéroportuaire reposant sur Oracle Database, Docker et PL/SQL.

Les différentes règles de gestion ont été implémentées à travers des triggers, des packages et des procédures stockées. Les mécanismes de sécurité, de contrôle d'accès et de journalisation contribuent à renforcer la fiabilité et la cohérence des données.

Les 19 tests réalisés ont validé le comportement attendu des fonctionnalités développées.

L'utilisation de Docker garantit un environnement isolé, reproductible et facilement déployable, répondant aux objectifs techniques du mini-projet.

---

**Module :** Administration — SGBD  
**Encadrant :** Dr. BAATI  
**Année universitaire :** 2025–2026  
**Projet :** AeroTunis – Modernisation du Système d'Information
