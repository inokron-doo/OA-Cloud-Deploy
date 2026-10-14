# SFS SmartFeed — Installation Guide

This is the canonical setup guide for the full SFS SmartFeed stack. Use it when you
want to run the backend API, frontend, prediction service, IoT ingest worker,
OpenAgri Farm Calendar, OpenAgri Weather, and their databases from this deploy
repository.

SFS SmartFeed is a livestock feed-monitoring platform developed by Inokron d.o.o.
under the EU-funded OpenAgri project. It collects feed-level and climate telemetry
from on-farm edge devices, stores it in a time-series database, and exposes a web
dashboard with forecasting, heat-stress alerts, and farm-calendar integration.

> ### Before you start
> - Plan about 20-30 minutes to gather the external credentials in this guide.
> - Request the OpenWeather API key first. New keys can take a few hours to activate.
> - The first `docker compose up --build` usually takes 10-15 minutes.
> - You need a Linux host with Docker and the free ports listed below.

---

## 1. Installation path

For a first-time install, follow the guide in this order:

1. Check the host prerequisites.
2. Put the three repositories side by side.
3. Create `.env`.
4. Gather the required external credentials.
5. Fill in `.env`.
6. Run `docker compose up --build`.
7. Verify the stack before testing live telemetry.

---

## 2. Prerequisites

### 2.1 Required to start the stack

- Linux host or VM with Docker Engine 24+ and Docker Compose v2.
- `git`.
- Outbound internet access to pull images and reach Azure and OpenWeather.
- Free TCP ports: `80`, `8080`, `8002`, and `8015`.

### 2.2 Required for real data and key features

- Azure subscription with an IoT Hub.
  Without this, the stack still starts, but it receives no feed telemetry.
- OpenWeather API key.
  Without this, the weather and heat-stress features do not work.

### 2.3 Optional integrations

- SMTP account for email alerts.
- MooHero API client credentials for animal-health sync.

---

## 3. Get the repositories into the expected layout

The compose file expects these repositories checked out side by side:

```text
<parent>/
├── OA-Cloud-Backend/
├── OA-Cloud-Frontend/
└── OA-Cloud-Deploy/
```

From inside `OA-Cloud-Deploy/`, run:

```bash
./bootstrap.sh
```

What the script does today:

- Clones `OA-Cloud-Backend` if it is missing.
- Copies `.env.example` to `.env` if `.env` does not exist yet.

What you still need to confirm yourself:

- `OA-Cloud-Frontend` must also exist next to this repo, because the compose build
  expects `../OA-Cloud-Frontend`.

If any repo is missing, or if `bootstrap.sh` cannot clone for you, create the layout
manually:

```bash
cd <parent>
git clone https://github.com/inokron-doo/OA-Cloud-Backend.git
git clone https://github.com/inokron-doo/OA-Cloud-Frontend.git
cd OA-Cloud-Deploy
cp .env.example .env
```

After this step, you should have the three sibling directories and an editable `.env`.

---

## 4. Gather the external values you need

You do not need every optional credential before the first boot, but you should gather
the required ones before filling in `.env`.

### 4.1 Azure IoT Hub

The `iot-ingest` worker reads telemetry from an Azure IoT Hub through its Event
Hub-compatible endpoint. You need three separate things:

1. An IoT Hub.
2. A device identity for each edge concentrator.
3. A service connection string for this stack.

The stack uses only the service connection string. The device connection string belongs
on the edge device, not in this repository.

#### Create the hub

Use the Azure Portal or the Azure CLI. If you use the CLI, install the extension once:

```bash
az extension add --name azure-iot
```

Then create the hub:

```bash
az login
az group create --name sfs-smartfeed --location westeurope
az iot hub create --name sfs-smartfeed-hub \
  --resource-group sfs-smartfeed --sku S1 --partition-count 4
```

The free `F1` tier also works for pilot deployments. Adjust names and region as needed.

#### Register each edge concentrator

Each edge gateway that publishes telemetry needs its own device identity:

```bash
az iot hub device-identity create \
  --hub-name sfs-smartfeed-hub --device-id farm-01-concentrator
az iot hub device-identity connection-string show \
  --hub-name sfs-smartfeed-hub --device-id farm-01-concentrator -o tsv
```

Put that device connection string into the edge device configuration, for example in
the separate `OA-LocalNodeREDsetup` repository.

#### Get the value for `.env`

This stack needs the IoT Hub `service` shared-access policy connection string:

```bash
az iot hub connection-string show \
  --hub-name sfs-smartfeed-hub --policy-name service -o tsv
```

Paste the result into `.env` as `IOT_HUB_CONNECTION_STRING`.

The worker reads from the built-in `events` endpoint using the `$Default` consumer group.
If you need a separate parallel reader, create a dedicated consumer group:

```bash
az iot hub consumer-group create --hub-name sfs-smartfeed-hub --name sfs-ingest
```

### 4.2 OpenWeather

Create an account at <https://openweathermap.org/api>, then create an API key from
the API keys page. Paste it into `.env` as `OPENWEATHER_API_KEY`.

New keys can take a couple of hours to activate.

### 4.3 Optional providers

- SMTP settings come from your mail provider or transactional email service.
- MooHero credentials come from MooHero as OAuth2 client credentials.

---

## 5. Fill in `.env`

`bootstrap.sh` creates `.env` from `.env.example` if needed. Edit `.env` and replace
the placeholders with real values.

`.env` is gitignored and must never be committed.

### 5.1 Required to boot the stack

| Variable | What it is |
|---|---|
| `POSTGRES_PASSWORD` | Database password shared by Postgres, backend, and calendar. |
| `JWT_SECRET_KEY` | Shared signing key for backend-calendar SSO. The calendar reads it as `JWT_SIGNING_KEY`. |
| `DJANGO_SECRET_KEY` | Django secret for the Farm Calendar service. |
| `PUBLIC_HOST` | Hostname or IP that both the browser and the backend container use to reach the calendar. |
| `ADMIN_USERNAME` / `ADMIN_EMAIL` / `ADMIN_PASSWORD` | Admin account created on first boot. Compose refuses to start without them. See [Users](#users). |

### 5.2 Required for real data or feature-specific behavior

| Variable | What it enables |
|---|---|
| `IOT_HUB_CONNECTION_STRING` | Feed telemetry ingestion from Azure IoT Hub. Without it, the stack starts but receives no feed telemetry. |
| `OPENWEATHER_API_KEY` | Weather and heat-stress data. |
| `SMTP_*` | Email alerts. Leave blank to disable email. |
| `ALERT_ADMIN_EMAIL` | Alert email recipients, comma-separated. Blank sends alerts to `ADMIN_EMAIL`. |
| `MOOHERO_CLIENT_ID` / `MOOHERO_CLIENT_SECRET` | MooHero synchronization. Leave blank to disable it. |

### 5.3 Other variables with sensible defaults

You can usually keep the defaults in `.env.example` for these unless your environment
requires a change: `POSTGRES_DB`, `POSTGRES_USER`, `FRONTEND_PORT`,
`WEATHER_JWT_KEY`, `WEATHER_MONGO_USER`, `WEATHER_MONGO_PASSWORD`, plus the commented
alert and forecast tuning values.

### 5.4 Set `PUBLIC_HOST` correctly

`PUBLIC_HOST` is the single most common source of confusion.

The backend uses `http://$PUBLIC_HOST:8002` in two different ways:

- It redirects the browser into the calendar for SSO.
- It also calls the calendar server-side from inside the backend container.

That means the value must resolve from both places.

- Use `localhost` only if you browse from the same machine and you do not depend on a
  remote or LAN-accessible setup.
- For LAN, remote, or production access, use the machine's real IP or hostname, such as
  `192.168.1.10` or `farm.example.com`.

If the machine's IP changes later, run:

```bash
./set-host.sh
```

That script updates `PUBLIC_HOST` in `.env`, auto-detects the LAN IP, and recreates the
backend so it picks up the new value.

### 5.5 Where each value comes from

Generate these yourself with strong random values:

- `POSTGRES_PASSWORD`
- `JWT_SECRET_KEY`
- `DJANGO_SECRET_KEY`
- `ADMIN_PASSWORD`
- `WEATHER_JWT_KEY`
- Mongo passwords

Example commands:

```bash
openssl rand -base64 36
python3 -c "import secrets; print(secrets.token_urlsafe(48))"
```

`JWT_SECRET_KEY` must be the same value for both the backend and the Farm Calendar.

Provider-supplied values:

| Variable | Where to get it |
|---|---|
| `IOT_HUB_CONNECTION_STRING` | Azure Portal or Azure CLI, from the IoT Hub `service` shared-access policy. |
| `OPENWEATHER_API_KEY` | OpenWeather account dashboard. |
| `MOOHERO_CLIENT_ID` / `MOOHERO_CLIENT_SECRET` | Issued by MooHero for your account. |
| `SMTP_HOST` / `SMTP_PORT` / `SMTP_USER` / `SMTP_PASSWORD` / `SMTP_FROM_EMAIL` | Your mail provider or transactional email service. Gmail requires an App Password, not the normal login password. |

### 5.6 Example `.env`

This example is suitable as a shape reference for a LAN deployment. Replace every value
with your own.

```dotenv
# Host address (real IP or hostname for LAN/remote access)
PUBLIC_HOST=192.168.1.10

# Database (shared)
POSTGRES_DB=inokron
POSTGRES_USER=inokron
POSTGRES_PASSWORD=S3cure-db-password-change-me

# Shared secrets (generate your own)
JWT_SECRET_KEY=Hh1s2bQ...48-bytes-base64...==
DJANGO_SECRET_KEY=another-long-random-value
WEATHER_JWT_KEY=weather-only-random-value
WEATHER_MONGO_USER=root
WEATHER_MONGO_PASSWORD=change-me-mongo

# Admin account (created on first boot)
ADMIN_USERNAME=admin
ADMIN_EMAIL=you@farm.example.com
ADMIN_PASSWORD=strong-admin-password

# Frontend
FRONTEND_PORT=80

# Azure IoT Hub
IOT_HUB_CONNECTION_STRING=HostName=sfs-smartfeed-hub.azure-devices.net;SharedAccessKeyName=service;SharedAccessKey=AbC...=

# Weather
OPENWEATHER_API_KEY=abc123youropenweatherapikey

# Optional
SMTP_HOST=
SMTP_PORT=587
SMTP_USER=
SMTP_PASSWORD=
SMTP_FROM_EMAIL=
MOOHERO_CLIENT_ID=
MOOHERO_CLIENT_SECRET=
```

---

## 6. Build and run

Start the full stack from `OA-Cloud-Deploy/`:

```bash
docker compose up --build
```

Or detached:

```bash
docker compose up -d --build
```

On first boot, the services come up in this order automatically:

1. Postgres
2. Farm Calendar, which creates its Django tables
3. `fc-createsuperuser`, which creates the admin account once and exits
4. `backend-migrate`, which runs migrations once and exits
5. Backend, prediction, and `iot-ingest`
6. Weather and Mongo alongside the rest

### Service URLs once running

| Service | URL |
|---|---|
| Web app | `http://<PUBLIC_HOST>/` |
| Backend API | `http://<PUBLIC_HOST>:8080` |
| API docs | `http://<PUBLIC_HOST>:8080/api/docs` |
| Farm Calendar | `http://<PUBLIC_HOST>:8002` |
| Prediction health | `http://<PUBLIC_HOST>:8015/health` |

### Users

There is no self-registration. Log in to the web app with `ADMIN_USERNAME` and
`ADMIN_PASSWORD` from `.env`.

Users are managed in Farm Calendar's Django admin at `http://<PUBLIC_HOST>:8002/admin/`.
Log in there as the admin, then go to Users to add a user or change a password. Both
services share the same user table, so a user added there can log in to the web app
and the calendar. Only superusers can open `/admin/`.

Changing `ADMIN_*` in `.env` after the first boot does not change the existing account;
change it in `/admin/` instead.

---

## 7. System overview

Data flows from the field to the dashboard like this:

```text
edge device -> Azure IoT Hub -> iot-ingest -> TimescaleDB -> backend REST API -> frontend
                                                              |- prediction service
                                                              |- OpenAgri Farm Calendar
                                                              '- OpenAgri Weather
```

The full `docker compose up` stack includes these services:

| Service | Image or source | Exposed | Role |
|---|---|---|---|
| `postgres` | `timescale/timescaledb` (pg16) | internal `:5432` | Shared database with hypertables for telemetry. |
| `farm-calendar` | `ghcr.io/openagri-eu/openagri-farmcalendar` | `:8002` | Upstream OpenAgri Farm Calendar. |
| `calendar-proxy` | `nginx` | `:8002` | Referrer-policy proxy so calendar map tiles load correctly. |
| `fc-createsuperuser` | `ghcr.io/openagri-eu/openagri-farmcalendar` | one-shot | Creates the admin account from `ADMIN_*` on first boot, then exits. |
| `backend-migrate` | built from `../OA-Cloud-Backend` | one-shot | Runs database migrations once on startup, then exits. |
| `backend` | built from `../OA-Cloud-Backend` | `:8080` | Main REST API. |
| `prediction` | built from `../OA-Cloud-Backend/prediction_service` | `:8015` | Feed-level forecasting. |
| `iot-ingest` | built from `../OA-Cloud-Backend` | none | Reads Azure IoT Hub telemetry into database tables. |
| `weather` | `ghcr.io/openagri-eu/openagri-weatherservice` | internal `:8004` | Weather service that computes THI. |
| `weather-mongo` | `mongo:4` | internal `:27017` | Weather service database. |
| `frontend` | built from `../OA-Cloud-Frontend` | `:80` | Web app and reverse proxy to `/api`. |

For component-level detail, see the backend README, the frontend README, and the edge
device's separate `OA-LocalNodeREDsetup` repository.

---

