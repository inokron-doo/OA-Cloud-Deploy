# SFS SmartFeed — Deployment

> For complete, end-to-end setup instructions — prerequisites, Azure IoT Hub, all `.env` variables, verification and troubleshooting — see [`INSTALLATION.md`](INSTALLATION.md). The quick start below is a summary.

Single entry point for running the whole SFS SmartFeed stack with Docker Compose:
the backend API, the feed-prediction service, the IoT-ingest worker, a shared
PostgreSQL database, the OpenAGRI Farm Calendar, and the OpenAGRI Weather
service (with its MongoDB).

## Repository layout

This repo orchestrates **sibling** application repos checked out next to it:

```
<parent>/
├── OA-Cloud-Backend/     # backend API + prediction_service/ + scripts/iot_ingest.py (owns its Dockerfiles)
├── OA-Cloud-Frontend/    # app UI (Vite SPA + nginx)
└── OA-Cloud-Deploy/      # ← you are here: docker-compose.yml, .env, this README
```

The compose builds the backend/prediction images from `../OA-Cloud-Backend`, and
pulls the Farm Calendar + Weather images from the registry.

## Quick start

```bash
# 1. Prepare the sibling repo layout:
./bootstrap.sh

# bootstrap.sh currently clones OA-Cloud-Backend and creates .env if needed.
# Make sure OA-Cloud-Frontend also exists next to this repo before building.

# 2. Configure secrets:
cp .env.example .env      # bootstrap.sh does this for you
$EDITOR .env              # fill in passwords, keys (see below)

# 3. Build and run everything:
docker compose up --build
```

First boot orders itself automatically: Postgres → Farm Calendar (creates all
Django tables) → one-shot `fc-createsuperuser` (admin account) and
`backend-migrate` (Alembic) → backend / prediction / iot-ingest. Weather + its
Mongo come up alongside.

There is no self-registration. Log in with `ADMIN_USERNAME` / `ADMIN_PASSWORD`;
add users and reset passwords in Farm Calendar `/admin/`.

## Service URLs (once running)

| Service        | URL                          | Exposed |
|----------------|------------------------------|---------|
| Backend API    | http://localhost:8080        | yes     |
| API docs       | http://localhost:8080/api/docs | yes   |
| Farm Calendar  | http://localhost:8002        | yes     |
| Prediction     | http://localhost:8015/health | yes (debug) |
| Weather        | internal only (`weather:8004`) | no    |
| Postgres       | internal only (`postgres:5432`) | no   |

## Configuration (`.env`)

Required before anything works:

| Variable             | What it is |
|----------------------|------------|
| `POSTGRES_PASSWORD`  | Database password (shared by Postgres, backend, calendar). |
| `JWT_SECRET_KEY`     | Must be identical on backend and calendar — that's how calendar SSO works. |
| `DJANGO_SECRET_KEY`  | Farm calendar's Django secret. |
| `PUBLIC_HOST`        | Host address browsers and the backend container use to reach the calendar (see warning below). |
| `ADMIN_USERNAME/EMAIL/PASSWORD` | Admin account created on first boot (web app + Farm Calendar `/admin/`). |

Required for specific features (leave blank to disable that feature):

| Variable                  | Enables |
|---------------------------|---------|
| `IOT_HUB_CONNECTION_STRING` | Feed telemetry ingestion from Azure IoT Hub. **Without it there is no feed data** — the core data source. |
| `OPENWEATHER_API_KEY`     | Weather + heat-stress (THI) data. |
| `SMTP_*`                  | Email alerts (to `ALERT_ADMIN_EMAIL`, or `ADMIN_EMAIL` if blank). |
| `MOOHERO_CLIENT_ID/SECRET`| Animal health/heat sync from MooHero. |

Full variable-by-variable detail, including the Azure IoT Hub setup, is in
[`INSTALLATION.md`](INSTALLATION.md).


## External dependencies (not run by this stack)

- **Azure IoT Hub** — source of feed telemetry (`IOT_HUB_CONNECTION_STRING`).
- **OpenWeather API** — the weather service calls it (`OPENWEATHER_API_KEY`).
- **MooHero Cloud API** — optional animal-event sync (OAuth2 client creds).

## Common commands

```bash
docker compose up --build           # build + start everything (foreground)
docker compose up -d                # start detached
docker compose logs -f backend      # tail one service
docker compose ps                   # status (backend-migrate should show "exited (0)")
docker compose down                 # stop (keeps data volumes)
docker compose down -v              # stop AND delete all data (Postgres, Mongo)
```

## Verifying a deployment

See the full checklist in [`INSTALLATION.md`](INSTALLATION.md); in short:

1. `docker compose ps` → `backend-migrate` is `exited (0)`; everything else `running`.
2. `curl http://localhost:8080/` → `{"status":"ok"}`.
3. `curl http://localhost:8015/health` → `200`.
4. Seed data: `farm_activities_farmcalendaractivitytype` has a row named `Feeding`.
5. Log into the backend, open `http://localhost:8080/api/farm-calendar/` → it
   redirects into the calendar, authenticated, with an `OpenAgriAuth` cookie.

## Notes

- `.env` is gitignored and must never be committed. `.env.example` (placeholders
  only) is the template.
- `docker compose down -v` wipes all databases. Omit `-v` to keep your data.
