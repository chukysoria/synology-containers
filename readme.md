# Synology Container

## Stack Deploy Order

0. networks: `docker compose -f stacks/networks.yaml up -d` creates all shared networks (run once, before anything else)
1. portainer: Allow to deploy subsequent stacks from GitHub
2. adguard: Provide DNS
3. traefik: Set up Reverse Proxy
4. databases: needed as backend for other containers
5. Authentik: Authentication, and middleware.
**Now reverse proxying will start working as middleware is published**

## Networks
Shared networks (used by more than one stack) are defined in `stacks/networks.yaml`; other stacks reference them with `external: true`. Networks used by a single stack are defined in that stack.

|Name|Subnet|Used by|
|-|-|-|
|frontend|172.18.0.0/16|everything routed by Traefik|
|macvlan *|192.168.1.0/24|adguard, traefik|
|authentik-db-net|172.27.0.0/16|databases, authentik|
|grafana-db-net|172.28.0.0/16|databases, monitoring|
|firefly-db-net|172.29.0.0/16|databases, firefly|
|firefly-net|172.19.6.0/24|firefly core/importer|
|firefly-frontend-net|192.168.32.0/20|traefik, firefly|
|nodered-backend-net|192.168.48.0/20|nodered, firefly|
|database|172.19.0.0/24|databases (own)|

**\* Macvlan network - IP Range: 192.168.1.48/28**
