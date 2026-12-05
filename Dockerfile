# Custom Caddy image: caddy-docker-proxy + CrowdSec bouncer + Cloudflare trusted proxies
# Build and apply with: docker compose build && docker compose up -d
# (never `down`, which removes the shared caddy network)

# --- builder: compile caddy with the plugins we need ---
FROM caddy:2-builder-alpine AS builder

# caddy-docker-proxy: reads the caddy.* labels of the containers (the whole config of this proxy)
# caddy-crowdsec-bouncer/http: `crowdsec` directive, asks the CrowdSec LAPI whether to block an IP
# caddy-cloudflare-ip: `trusted_proxies cloudflare`, keeps the Cloudflare IP ranges up to date (no release: follows main)
RUN xcaddy build \
    --with github.com/lucaslorentz/caddy-docker-proxy/v2@v2.13.1 \
    --with github.com/hslatman/caddy-crowdsec-bouncer/http@v0.15.1 \
    --with github.com/WeidiDeng/caddy-cloudflare-ip

# --- final: stock caddy image with our binary ---
FROM caddy:2-alpine

COPY --from=builder /usr/bin/caddy /usr/bin/caddy

CMD ["caddy", "docker-proxy"]
