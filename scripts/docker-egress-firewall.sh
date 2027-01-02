#!/bin/bash
# Keeps the internet-facing stacks (Tailscale Funnel: selkies, vaultwarden, homeassistant; plus tf-crowdsec's egress)
# from reaching the LAN, the NAS itself and other private ranges. They keep full internet access.
#
# Why: without it, e.g. the remote Chromium (selkies) can open the router admin, DSM, SSH, Postgres, Portainer and the
# internal Traefik, where it arrives as the trusted macvlan shim 192.168.1.48 (allow-listed and CrowdSec-whitelisted).
#
# Run as root on the NAS. Idempotent: every run rebuilds the two chains from scratch.
# INSTALL (DSM > Control Panel > Task Scheduler), two tasks, user root, with this file's CONTENT pasted as the script
# (do NOT point the task at this path: /volume2/docker is writable from containers, so that would hand them root):
#   1. Triggered task, event "Boot-up"  (run it once by hand right after creating it)
#   2. Scheduled task, every 10 minutes (DSM's firewall and Docker restarts can drop the jump rules)
# Check:  iptables -vnL EGRESS_GUARD ; iptables -vnL EGRESS_GUARD_IN   (DROP counters show blocked attempts)
# Remove: iptables -D DOCKER-USER -j EGRESS_GUARD; iptables -D INPUT -j EGRESS_GUARD_IN; iptables -F/-X both chains
set -eu

# Source subnets to confine (fixed in the compose files).
GUARDED=(
  172.19.27.0/24 # sel-browser: selkies-chromium
  172.19.26.0/24 # sel-egress: sel-tailscale, sel-crowdsec
  172.19.21.0/24 # vaultwarden-egress: vaultwarden, vw-tailscale, vw-crowdsec
  172.19.23.0/24 # ha-egress: ha-tailscale, ha-crowdsec
  172.19.24.0/24 # ha-backend: ha-traefik, ha-log-poller
  172.19.43.0/24 # crowdsec-egress: tf-crowdsec
)
# Destinations they must not open connections to.
PRIVATE=(10.0.0.0/8 172.16.0.0/12 192.168.0.0/16 100.64.0.0/10 169.254.0.0/16)

HA=192.168.1.8        # Home Assistant VM
TRAEFIK=192.168.1.49  # internal Traefik (macvlan)
LAN=192.168.1.0/24

ipt() { iptables -w "$@"; }

for c in EGRESS_GUARD EGRESS_GUARD_IN; do
  ipt -N "$c" 2>/dev/null || ipt -F "$c"
done

# --- Forwarded traffic (to the LAN, the macvlan shim/Traefik/AdGuard, other containers) ---
ipt -A EGRESS_GUARD -m conntrack --ctstate RELATED,ESTABLISHED -j RETURN
for s in "${GUARDED[@]}"; do
  ipt -A EGRESS_GUARD -s "$s" -d "$s" -j RETURN                                  # same network
  ipt -A EGRESS_GUARD -s "$s" -d "$LAN" -p udp --dport 53 -j RETURN               # Docker's embedded DNS forwards
  ipt -A EGRESS_GUARD -s "$s" -d "$LAN" -p tcp --dport 53 -j RETURN               #   from the container's netns
done
# Remote Chromium -> internal Traefik only (web ports), so it can open every app published there. Those requests reach
# Traefik from the macvlan shim 192.168.1.48: they pass ip-allowlist and the CrowdSec whitelist like a LAN client, and
# Authentik / each app's own login still apply. Nothing else on the LAN (DSM, SSH, Postgres, Portainer :9443...) is allowed.
ipt -A EGRESS_GUARD -s 172.19.27.0/24 -d "$TRAEFIK" -p tcp --dport 443 -j RETURN
ipt -A EGRESS_GUARD -s 172.19.27.0/24 -d "$TRAEFIK" -p tcp --dport 80 -j RETURN   # redirects to https
ipt -A EGRESS_GUARD -s 172.19.27.0/24 -d "$TRAEFIK" -p udp --dport 443 -j RETURN  # HTTP/3
ipt -A EGRESS_GUARD -s 172.19.24.0/24 -d "$HA" -p tcp --dport 8123 -j RETURN     # ha-traefik / ha-log-poller -> HA
for s in 172.19.26.0/24 172.19.21.0/24 172.19.23.0/24 172.19.43.0/24; do          # CrowdSec alert webhook -> HA
  ipt -A EGRESS_GUARD -s "$s" -d "$HA" -p tcp --dport 8123 -j RETURN
done
for s in "${GUARDED[@]}"; do
  for d in "${PRIVATE[@]}"; do
    ipt -A EGRESS_GUARD -s "$s" -d "$d" -j DROP
  done
done
ipt -A EGRESS_GUARD -j RETURN

# --- Traffic to the NAS itself (gateway IPs, published ports such as 5433/9443, DSM, SSH) ---
ipt -A EGRESS_GUARD_IN -m conntrack --ctstate RELATED,ESTABLISHED -j RETURN
for s in "${GUARDED[@]}"; do
  ipt -A EGRESS_GUARD_IN -s "$s" -j DROP
done
ipt -A EGRESS_GUARD_IN -j RETURN

# Jumps, first in their chains (re-inserted if Docker/DSM rebuilt them).
ipt -N DOCKER-USER 2>/dev/null || true
ipt -C DOCKER-USER -j EGRESS_GUARD 2>/dev/null && ipt -D DOCKER-USER -j EGRESS_GUARD
ipt -I DOCKER-USER 1 -j EGRESS_GUARD
ipt -C INPUT -j EGRESS_GUARD_IN 2>/dev/null && ipt -D INPUT -j EGRESS_GUARD_IN
ipt -I INPUT 1 -j EGRESS_GUARD_IN
