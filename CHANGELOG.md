# Changelog — DocuSpace

Toutes les modifications notables de fiabilisation, sécurité et fonctionnalité sont documentées ci-dessous.

---

## [Unreleased]

### Packaging Debian (wrapper .deb)
- Ajout de `packaging/deb/` : construction d'un paquet wrapper `docuspace_<version>_all.deb` (`./packaging/deb/build-deb.sh`, version dérivée de `CHANGELOG.md`).
- Contenu du paquet : arbre applicatif dans `/opt/docuspace`, unité systemd `docuspace.service` (`docker compose up -d --build` + `alembic upgrade head`, activée au boot) et CLI de gestion `/usr/bin/docuspace` (`start`, `stop`, `restart`, `status`, `ps`, `logs`, `upgrade`, `health`).
- Génération automatique de `/opt/docuspace/.env` (secrets aléatoires, mode 600) au premier démarrage ; volumes Docker `docuspace_*` préservés lors des mises à jour et de la purge.
- Scripts mainteneur `postinst`/`prerm`/`postrm` (activation systemd, arrêt propre à la suppression, conservation des volumes à la purge) et étape de build/vérification du paquet dans le job CI `docker-validation`.
- Documentation : `docs/deployment/INSTALL_DEB.md` et section dédiée du `README.md`.

---

## [1.2.0] — 2026-12-12 — Finalisation Frontend Dynamique, Notifications SMTP & Rapport Final (Phase 10)

### Suppression Intégrale du Prototype & Frontend 100 % Dynamique
- Suppression définitive des données métier statiques et composants de simulation (`src/services/mockData.ts`, `SecuritySimulatorModal.tsx`, `PublicShareModal.tsx`).
- Démarrage strictement non authentifié (`AuthModal`) dans `src/App.tsx` avec hydratation intégrale depuis FastAPI/PostgreSQL (`auth`, `tenants`, `documents`, `folders`, `shares`, `notifications`, `billing`, `admin`, `gdpr`).
- Support natif de la consultation publique réelle `/s/:token` (`PublicShareView.tsx`) et du lien de confirmation e-mail `/verify-email?token=...`.

### Authentification, Création d'Espace & Service E-mail SMTP
- **Ergonomie & Contrôles Frontend (`src/components/AuthModal.tsx`, `src/services/api.ts`, `src/App.tsx`)** :
  - Ajout de l'option d'affichage/masquage du mot de passe en clair (`Eye` / `EyeOff`) sur la connexion, l'inscription et la réinitialisation.
  - Validation en temps réel du format e-mail et de la longueur minimale du mot de passe (`>= 8` caractères) avec retour visuel avant soumission.
  - Remplacement de `Erreur HTTP 404` générique par des diagnostics explicites (absence de backend/proxy sur `/api/v1`, erreurs de validation Pydantic `422`, pannes réseau, échec d'initialisation d'espace).
- **Capture d'erreurs & Audit Backend (`backend/app/api/v1/routes/auth.py`, `backend/app/schemas/user.py`)** :
  - Gestion transactionnelle `IntegrityError` / `SQLAlchemyError` avec `rollback()` lors du provisionnement compte + espace personnel, et journalisation `AuditLog` (`AUTH_REGISTER_SPACE`, `AUTH_LOGIN`).
  - Ajout de `POST /api/v1/auth/resend-verification` et prise en charge du drapeau `EMAIL_VERIFICATION_REQUIRED` (`backend/app/core/config.py`, `.env.example`, `scripts/init/generate_env.sh`).
- **Service SMTP Transactionnel (`backend/app/services/email_service.py`)** :
  - Envoi asynchrone en tâche de fond d'e-mails standards (texte + HTML) : confirmation de création d'espace avec lien de validation 24 h, notification de connexion réussie (horodatage UTC, IP, appareil) et réinitialisation de mot de passe.
  - Dégradation sûre (`skipped_unconfigured`) si les paramètres SMTP sont factices en environnement de prévisualisation.

### Tests & Documentation Finale (Phase 10)
- Extension de `src/__tests__/docuspace.test.tsx` à **16 tests Vitest** (incluant affichage du mot de passe en clair, validations e-mail/mot de passe, parsing `404`/`422`/tenant manquant et scan statique anti-fuite sur `src/` et `dist/`).
- Extension de `backend/tests/test_phase2_auth_security.py` pour couvrir `email_service.py` (dégradation sûre SMTP et génération des e-mails de bienvenue/connexion).
- Rédaction du rapport final consolidé (`docs/RAPPORT_FINAL.md`) et mise à jour complète de `README.md`, `CONTEXT.md`, `CHANGELOG.md`, `docs/api/API.md`, `docs/TESTING.md`, `docs/ROADMAP.md` et `docs/deployment/INSTALL_DEBIAN.md`.

---

## [1.1.0] — 2026-11-19 — Audit & Durcissement P0/P1/P2

### Sécurité & Multi-Tenancy (P0)
- **Migration Alembic `0008_notif_rls_quarantine`** :
  - Ajout de `tenant_id`, `category`, `level`, `action_url` sur `notifications` avec `ENABLE` + `FORCE ROW LEVEL SECURITY`.
  - Création de la table `quarantine_events` sous `ENABLE` + `FORCE ROW LEVEL SECURITY` pour tracer les menaces détectées par ClamAV.
  - Ajout des colonnes `subscription_status` et `restricted_read_only` sur `tenants`.
- **Contexte RLS destinataires** : Injection et réinitialisation de `app.current_user_id` et `app.current_user_email` via `set_user_recipient_context` (`backend/app/core/database.py`, `backend/app/middleware/tenant_context.py`).
- **Validation des fichiers & stockage S3 MinIO** :
  - Durcissement de `S3Storage` (`backend/app/storage/s3_storage.py`) : SDK `minio.Minio` réel, mode *fail-closed* strict hors tests (`StorageBackendError` -> HTTP 503), implémentation complète de `copy_object`.
  - Normalisation stricte `sanitize_filename()` (rejet octets nuls et traversées `..`) et détection des doubles extensions exécutables (`is_prohibited_extension`, ex. `facture.exe.pdf`).
  - Persistance des sessions d'upload en base PostgreSQL, persistance des quarantaines dans `quarantine_events` et `audit_logs`, inclusion de `DocumentVersion` dans la réconciliation de quota (`quota_service.py`).
- **Cycle de vie Documents, Dossiers, Versions & Corbeille (`documents.py`)** :
  - Pagination (`limit`/`offset`), suppression récursive `delete_folder` avec désactivation des partages, copie S3 + DB atomique, restauration unitaire, purge unitaire/groupée/corbeille avec restitution de quota, plafonnement dynamique des versions selon `Plan.max_versions_per_file`.
- **Routes `admin`, `gdpr`, `notifications`, `billing` & Correction routage** :
  - Réécriture avec contrôle strict Auth/RBAC/Superuser, persistance PostgreSQL sous RLS, vérification HMAC-SHA256 Stripe + bascule `restricted_read_only`, neutralisation des formules CSV (`=`, `+`, `-`, `@`) et purge RGPD DB + MinIO (Art. 17 & 20).
  - Suppression du double préfixe de montage dans `backend/app/main.py` (`/api/v1/billing/*`, `/api/v1/notifications/*`, `/api/v1/admin/*`, `/api/v1/gdpr/*`).

### Partage, Rate Limiting, Observabilité & Frontend (P1)
- **Modification de partage** : Ajout du schéma `ShareUpdate` et de `PATCH /api/v1/shares/{share_id}` avec `SELECT ... FOR UPDATE`, contrôle créateur/`OWNER` et audit `SHARE_UPDATED`.
- **Rate Limiting Distribué Redis** : Création de `SlidingRateLimiter` (`backend/app/core/rate_limit.py`) avec pipeline atomique `INCR` + `TTL`/`EXPIRE`, intégré dans `auth.py` et `password.py`.
- **Observabilité** : Sondes concurrentes réelles PostgreSQL, Redis, MinIO et ClamAV (`zPING`) dans `GET /api/v1/health`, et formateur de logs JSON structurés (`_StructuredJsonFormatter`) sans exposition de secrets ni stacktraces HTTP.
- **Frontend React / TypeScript** : Suppression de tous les appels `window.alert`/`confirm`/`prompt`/`open` au profit de modales accessibles (`ConfirmActionModal.tsx`, `RenameModal.tsx`, bannières d'état, téléchargement Blob JSON pour reçus Stripe).

### Tests & CI/CD (P2)
- Ajout de `backend/tests/test_phase10_hardening_and_audit.py` (exercice `pg_dump` / `sha256sum` / `pg_restore` sur PostgreSQL et `SlidingRateLimiter` sur `redis-server`).
- Ajout du job `docker-validation` dans `.github/workflows/ci.yml`.

---

## [1.0.0] — Phases 1 à 9 (Socle Initial & Intégration Services Réels)
- Mise en place du monolithe modulaire FastAPI + React 19 + PostgreSQL 16 RLS + MinIO + ClamAV + Redis + Nginx.
- Implémentation des migrations Alembic `0001` à `0007`, harnais d'intégration PostgreSQL (`PostgresHarness`), scripts `generate_env.sh`, `backup.sh`, `restore.sh` et guides de déploiement Debian.
