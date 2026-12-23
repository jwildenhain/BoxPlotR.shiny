# Deploying BoxPlotR v2.2 on a UGREEN NAS (Docker)

This directory provides a ready-to-run Docker Compose configuration for hosting the BoxPlotR v2.2 Shiny web application on a UGREEN NAS (UGOS Pro / Docker).

## Option A — Transfer the Pre-Qualified Local Image via SSH (Fastest, No Build on NAS)

From the workstation where `boxplotr:v2.2` was built and qualified (assuming `x86_64/amd64` NAS such as DXP2800/4800/6800/8800; use `docker buildx build --platform linux/arm64` if targeting ARM64):

```bash
# 1. Stream the verified image directly to your UGREEN NAS
docker save boxplotr:v2.2 | gzip | ssh <nas-user>@<nas-ip> "gunzip | docker load"

# 2. Copy the Compose file to the NAS
ssh <nas-user>@<nas-ip> "mkdir -p /volume1/docker/boxplotr"
scp deploy/ugreen_nas/docker-compose.yml <nas-user>@<nas-ip>:/volume1/docker/boxplotr/

# 3. Start the container (change BOXPLOTR_PORT if 3838 is already used on the NAS)
ssh <nas-user>@<nas-ip> "cd /volume1/docker/boxplotr && BOXPLOTR_PORT=3838 docker compose up -d"
```

## Option B — Build Directly on the UGREEN NAS

```bash
git clone -b feat/v2.2-full-features https://github.com/jwildenhain/BoxPlotR.shiny.git /volume1/docker/boxplotr-src
cd /volume1/docker/boxplotr-src
docker build -t boxplotr:v2.2 .
BOXPLOTR_PORT=3838 docker compose -f deploy/ugreen_nas/docker-compose.yml up -d
```

## Post-Deployment Verification (NAS IQ Smoke Check)

```bash
# Confirm container health (should report "healthy")
ssh <nas-user>@<nas-ip> "docker inspect --format '{{.State.Status}} / {{.State.Health.Status}}' boxplotr-shiny"

# Confirm homepage HTTP 200 and v2.2 badge
curl -sS http://<nas-ip>:3838/ | grep -o "v2.2 Modernized"
```

## Resource Expectations

Based on v2.2 PQ measurements (`docs/qualification-v2.2-2026-12-23.md`):
- **Idle (before first user):** ~28 MiB RAM
- **Active (1–8 simultaneous sessions):** ~250–360 MiB RAM, `< 1%` idle CPU
- **Healthcheck:** Uses Shiny Server's bundled Node runtime against `/robots.txt` every 15 s (does not reserve R worker slots).
