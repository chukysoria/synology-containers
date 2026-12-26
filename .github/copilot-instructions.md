<!--
Guidance for AI coding assistants working on the Synology Container repository.
Keep this file short, concrete, and focused on repository-specific patterns.
-->
# Copilot / AI Assistant Instructions — synology-containers

Goal: help contributors add or modify container stacks while preserving repository conventions.

- Big picture
  - This repo collects independent per-service Docker Compose files under `stacks/` (one project per directory). Networks shared between stacks are defined in `stacks/networks.yaml`.
  - Deployment is primarily Docker Compose (or Portainer). Networking relies on named bridge networks and a macvlan for LAN-exposed services (shared networks, including macvlan, are created by `stacks/networks.yaml`).

- Key files to reference when making changes
  - `readme.md` — stack deploy order and network table (use this to determine startup ordering).
  - `stacks/networks.yaml` — shared networks; deploy first. Add a network here only if more than one stack uses it.
  - `stacks/*/docker-compose.yaml` — per-service compose fragments (edit these when changing a single service).
  - `stacks/traefik/docker-compose.yaml` — example of router labels, env var usage, external networks, and pinned image digests.

- Project-specific conventions (follow these exactly)
  - Images are typically pinned to a digest (e.g. `image: ghcr.io/…@sha256:...`). Keep that practice when updating images unless intentionally switching to a different tag.
  - Environment variables follow the pattern `${VAR:-default}` and common variables include `PUID`, `PGID`, `TZ`, `BASE_PATH`, and `DOMAIN`. When adding new secrets (tokens, API keys), follow the same inline `${VAR:?message}` pattern where appropriate.
  - Volumes are placed under `${BASE_PATH:-/volume2/docker/}`; prefer that variable rather than hardcoding `/volume2/docker/`.
  - Networks: many stacks use `external: true` networks (e.g. `<app>-frontend-net`, `macvlan`). Don't redefine an external network in a stack — change `stacks/networks.yaml`.

- How to add a new service (example workflow)
  1. Create `stacks/<service>/docker-compose.yaml` with the service definition, healthcheck, and a stable image digest.
  2. Add a `volumes:` entry if persistent storage is required, using `${BASE_PATH}` for paths.
  3. Give a new routed app its own `<app>-frontend-net` in `stacks/networks.yaml`, join Traefik to it (traefik stack) and set the `traefik.docker.network` label. Reuse existing network names otherwise (or add a new network only when necessary).
  4. Test locally with `docker compose -f stacks/<service>/docker-compose.yaml up -d` or deploy via Portainer in the order defined in `readme.md`.

- Common pitfalls to avoid
  - Do not assume the shared networks exist — they are external and created by `stacks/networks.yaml`; run it first.
  - When changing `traefik` labels or middleware, mirror the pattern used in `stacks/traefik/docker-compose.yaml` (routers, services, and `authentik@docker` middleware are used here).
  - Respect pinned digests to avoid accidental upgrades; if updating digests, include the reason in the commit message.

- Helpful commands (developer workflows)
  - Create the shared networks (once, before any other stack):
```
docker compose -f stacks/networks.yaml up -d
```
  - Start or test a single service (fast feedback):
```
docker compose -f stacks/<service>/docker-compose.yaml up -d
```

If anything here is unclear or you want the instructions to tie into a different workflow (for example, Portainer-only edits or CI-driven deploys), tell me which workflow to prioritize and I will iterate. 
