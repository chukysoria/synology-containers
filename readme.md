# Synology Container

## Stack Deploy Order

0. networks: `docker compose -f stacks/networks.yaml up -d` creates all shared networks (run once, before anything else)
1. portainer: Allow to deploy subsequent stacks from GitHub
2. adguard: Provide DNS
3. traefik: Set up Reverse Proxy
4. databases: needed as backend for other containers
5. Authentik: Authentication, and middleware.
**Now reverse proxying will start working as middleware is published**
6. homeassistant: self-contained (own Traefik + CrowdSec + Tailscale Funnel sidecar), only needs the HA VM URL; no dependency on the main Traefik
7. selkies: remote Firefox on Funnel, self-contained like homeassistant, but needs Authentik (deploy order 5) and a proxy provider/outpost configured (see header of `stacks/selkies/docker-compose.yaml`)
8. crowdsec-ui: one web UI for the three CrowdSec engines (deploy after 6, 7 and vaultwarden; see header of `stacks/crowdsec-ui/docker-compose.yaml` for the one-off `cscli machines add`)

## Networks
Shared networks (used by more than one stack) are defined in `stacks/networks.yaml`; other stacks reference them with `external: true`. Networks used by a single stack are defined in that stack. There is no flat shared network: Traefik joins one `<app>-frontend-net` per app, so apps can't reach each other. *(internal)* networks have no internet access. Every routed service needs a `traefik.docker.network` label pointing at its frontend net.

|Name|Subnet|Used by|
|-|-|-|
|media-frontend-net|172.19.30.0/24|traefik, jellyfin, seerr|
|qbittorrent-frontend-net|172.19.51.0/24|traefik (fixed 172.19.51.10), qbittorrent|
|radarr-frontend-net|172.19.44.0/24|traefik (fixed 172.19.44.10), radarr|
|sonarr-frontend-net|172.19.45.0/24|traefik (fixed 172.19.45.10), sonarr|
|prowlarr-frontend-net|172.19.46.0/24|traefik (fixed 172.19.46.10), prowlarr|
|lidarr-frontend-net|172.19.47.0/24|traefik (fixed 172.19.47.10), lidarr|
|bazarr-frontend-net|172.19.48.0/24|traefik (fixed 172.19.48.10), bazarr|
|arr-backend-net *(internal)*|172.19.49.0/24|radarr, sonarr, lidarr, prowlarr, bazarr, qbittorrent, unpackerr (API traffic between them)|
|seerr-arr-net *(internal)*|172.19.50.0/24|seerr, radarr, sonarr|
|authentik-frontend-net|172.19.31.0/24|traefik, authentik|
|portainer-frontend-net|172.19.32.0/24|traefik, portainer|
|pgadmin-frontend-net|172.19.33.0/24|traefik, pgadmin|
|codeserver-frontend-net|172.19.34.0/24|traefik, code-server|
|adguard-frontend-net|172.19.35.0/24|traefik, adguard|
|grocy-frontend-net|172.19.36.0/24|traefik, grocy|
|duplicati-frontend-net|172.19.37.0/24|traefik, duplicati|
|nodered-frontend-net|172.19.38.0/24|traefik, nodered|
|immich-frontend-net|172.19.39.0/24|traefik, immich|
|grafana-frontend-net|172.19.40.0/24|traefik, grafana|
|crowdsec-ui-frontend-net|172.19.41.0/24|traefik, crowdsec-ui|
|traefik-crowdsec-net (internal)|172.19.42.0/24|traefik (own): traefik, tf-crowdsec|
|crowdsec-egress|172.19.43.0/24|traefik (own): tf-crowdsec hub updates|
|macvlan *|192.168.1.0/24|adguard, traefik|
|authentik-db-net (internal)|172.27.0.0/16|databases, authentik|
|grafana-db-net (internal)|172.28.0.0/16|databases, monitoring|
|firefly-db-net (internal)|172.29.0.0/16|databases, firefly|
|firefly-net|172.19.6.0/24|firefly core/importer|
|firefly-frontend-net|192.168.32.0/20|traefik, firefly|
|nodered-backend-net (internal)|192.168.48.0/20|nodered, firefly|
|database|172.19.0.0/24|databases (own)|
|ha-internal (internal)|172.19.22.0/24|homeassistant (own): tailscale, traefik, crowdsec|
|ha-egress|172.19.23.0/24|homeassistant (own): tailscale, crowdsec|
|ha-backend|172.19.24.0/24|homeassistant (own): traefik -> HA VM|
|sel-internal (internal)|172.19.25.0/24|selkies (own): tailscale, traefik, crowdsec, firefox|
|sel-egress|172.19.26.0/24|selkies (own): tailscale, crowdsec|
|sel-browser|172.19.27.0/24|selkies (own): firefox internet access|
|ha-lapi-net *(internal)*|172.19.52.0/24|homeassistant (own): ha-crowdsec, crowdsec-ui (.20)|
|sel-lapi-net *(internal)*|172.19.53.0/24|selkies (own): sel-crowdsec, crowdsec-ui (.20)|
|vw-lapi-net *(internal)*|172.19.54.0/24|vaultwarden (own): vw-crowdsec, crowdsec-ui (.20)|
|tf-lapi-net *(internal)*|172.19.55.0/24|traefik (own): tf-crowdsec, crowdsec-ui (.20)|

**\* Macvlan network - IP Range: 192.168.1.48/28**
