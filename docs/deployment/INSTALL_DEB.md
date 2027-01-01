# Installation Debian via le paquet wrapper (.deb)

Le paquet `docuspace` installe l'application sous forme de **wrapper Docker Compose** :

- **`/opt/docuspace`** : arbre applicatif complet (sources, `docker-compose.yml`, scripts, migrations Alembic).
- **`docuspace.service`** (systemd, `/usr/lib/systemd/system/`) : démarre `docker compose up -d --build`, applique `alembic upgrade head`, arrête proprement la stack ; activé au boot.
- **`/usr/bin/docuspace`** : CLI de gestion (voir ci-dessous).

Les 7 services (PostgreSQL 16, MinIO, ClamAV, Redis, backend FastAPI, frontend React, Nginx) tournent exclusivement en conteneurs. Les données persistent dans les volumes Docker `docuspace_*`, préservés à travers les mises à jour et la purge du paquet.

---

## 1. Construire le paquet

Sur toute machine Debian/Ubuntu (ou dans la CI, job `docker-validation`) :

```bash
git clone https://github.com/pnoualhier/Docuspace.git && cd Docuspace
./packaging/deb/build-deb.sh
# => dist/docuspace_<version>_all.deb
```

La version du paquet est dérivée de la première entrée de `CHANGELOG.md`.

## 2. Prérequis sur le serveur Debian 12

Le paquet déclare `docker-ce | docker.io` et `docker-compose-plugin | docker-compose-v2`. Deux options :

- **Recommandé (dépôt Docker officiel)** : suivre les étapes 1 et 2 de [INSTALL_DEBIAN.md](INSTALL_DEBIAN.md) pour installer Docker Engine + le plugin compose, puis installer le paquet.
- **Minimal (dépôts Debian)** : `sudo apt install ./docuspace_<version>_all.deb` installe `docker.io` + compose depuis les dépôts Debian (Debian 13 `docker-compose-v2` ; Debian 12 selon disponibilité).

## 3. Installer et démarrer

```bash
sudo apt install ./dist/docuspace_<version>_all.deb

sudo docuspace start
```

Au premier démarrage, `/opt/docuspace/.env` est **généré automatiquement** (secrets cryptographiques aléatoires, mode `600`, ports 80/443). Éditez-le ensuite pour configurer SMTP (`SMTP_HOST`, `SMTP_USER`, …), changer `HTTP_PORT`/`HTTPS_PORT` ou définir `APP_URL`, puis `sudo docuspace restart`.

> Nginx publie les ports 80/443 : libérez-les ou ajustez `HTTP_PORT`/`HTTPS_PORT` avant le premier `start`.

L'application est alors disponible sur `http://<serveur>` (Swagger : `/docs`, sonde : `/api/v1/health`).

## 4. CLI de gestion (`docuspace`)

| Commande | Effet |
|---|---|
| `docuspace start` | Démarre la stack (unité systemd) |
| `docuspace stop` | Arrête la stack (conteneurs et volumes conservés) |
| `docuspace restart` | Redémarre la stack |
| `docuspace status` | État de l'unité systemd |
| `docuspace ps` | État des conteneurs |
| `docuspace logs [service...]` | Suit les logs, ex. `docuspace logs backend` |
| `docuspace upgrade` | Pull des images, rebuild, `alembic upgrade head` |
| `docuspace health` | Sonde de santé API |

## 5. Mises à jour et désinstallation

- **Nouvelle version du paquet** : `sudo apt install ./docuspace_<nouvelle_version>_all.deb` puis `sudo docuspace upgrade`. La stack n'est pas interrompue pendant le remplacement des fichiers ; `upgrade` redéploie les conteneurs.
- **`sudo apt remove docuspace`** : arrête la stack et retire `/opt/docuspace`.
- **`sudo apt purge docuspace`** : idem + suppression de `/opt/docuspace`. **Les volumes Docker `docuspace_*` sont conservés** (documents, base de données) — le paquet affiche la commande exacte pour les supprimer définitivement si souhaité.
