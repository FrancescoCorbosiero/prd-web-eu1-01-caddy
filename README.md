# prd-web-eu1-01-caddy

Reverse proxy for every site on the server: [caddy-docker-proxy](https://github.com/lucaslorentz/caddy-docker-proxy),
configured entirely through `caddy.*` labels. The image is custom (see `Dockerfile`) and adds:

- **caddy-crowdsec-bouncer**: every request goes through the CrowdSec LAPI (`http://crowdsec:8080`).
- **caddy-cloudflare-ip**: trusts Cloudflare's IP ranges, so the real visitor IP comes from `CF-Connecting-IP`.

Caddy never sees the Docker socket. It goes through `docker-socket-proxy`, which allows reads only
(`POST=0`). Mounting the socket `:ro` would not limit the API: anyone who can reach it can still
create a privileged container.

Every site imports the `hardening` snippet (CrowdSec, shared JSON access log in
`/var/log/caddy/access.log`, security headers) with the label:

```yaml
caddy.import: hardening
```

## Setup

1. `cp .env.template .env` and fill it in. `CROWDSEC_BOUNCER_KEY` comes from `bin/setup` in the
   `prd-web-eu1-01-crowdsec` repo.
2. Start order: **crowdsec first, then caddy**. The `crowdsec` network is `external` here: it is
   created by the crowdsec repo, and `up` fails if it does not exist yet.

   ```bash
   cd ../prd-web-eu1-01-crowdsec && docker compose up -d
   ```

   ```bash
   cd ../prd-web-eu1-01-caddy && docker compose build && docker compose up -d
   ```

## Applying changes

```bash
docker compose build && docker compose up -d
```

This recreates the caddy container: **about 30 s of downtime** for every site. Without Dockerfile
changes, `docker compose up -d` on its own is enough.

Never `restart` (it does not apply compose changes) and **never `down`**: it removes the shared
`caddy` network that every site is attached to.

## Checking the real IP

After a request to any site:

```bash
tail -n1 /var/log/caddy/access.log | jq '.request | {host, client_ip, remote_ip}'
```

- `client_ip` must be **the visitor's IP** (what CrowdSec judges and bans).
- `remote_ip` must be a **Cloudflare** IP.

If `client_ip` equals `remote_ip`, the Cloudflare trusted proxies are not active. Check the
`caddy.servers.*` labels and that the image was rebuilt. CrowdSec would then be banning Cloudflare
instead of the attackers.

## 403 from the socket proxy

If caddy's logs (`docker logs caddy`) show errors with `403 Forbidden` on calls to
`docker-socket-proxy:2375`, caddy-docker-proxy is calling an API section that is not enabled. The
request line in `docker logs docker-socket-proxy` names the path (`/networks/...`, `/services`, ...).
Enable the matching **read** permission in the `docker-socket-proxy` service (for example
`NODES=1`) and apply with `docker compose up -d`. Never enable `POST=1`: caddy only needs to read.

## Rollback

Go back to the previous commit and rebuild:

```bash
git log --oneline
```

```bash
git checkout <previous-commit> -- docker-compose.yml Dockerfile
```

```bash
docker compose build && docker compose up -d
```

To go back to the stock image (before the custom build), the compose at that commit uses
`image: lucaslorentz/caddy-docker-proxy:2.13-alpine` and no `build:`, so only
`docker compose up -d` is needed. Removed services (`docker-socket-proxy`) stay running as orphans
until you run `docker compose up -d --remove-orphans`. Sites that import `hardening` must lose
that label before a rollback to a version without the snippet, or the whole proxy config fails to
load.
