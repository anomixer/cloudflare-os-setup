# Cloudflare OS Setup Script

[中文說明](README.zh-TW.md)

A simple script to quickly setup and run Cloudflare OS local development environment.

## Why this script exists

The official `cloudflare-os` quick-start assumes you already have a working `.dev.vars` and all dependencies installed. This script automates the setup process and adds a workaround for LAN access (upstream still binds to localhost only).

Upstream status:

- Issue [#86](https://github.com/cloudflare/cloudflare-os/issues/86) (custom port ignored / hardcoded `localhost:8787`) is **fixed** by [PR #126](https://github.com/cloudflare/cloudflare-os/pull/126) (merged 2026-08-10). `pnpm run-local --port 8899` and `VITE_BACKEND_HOST=localhost:8899` now work, including frontend WebSocket and gatekeeper `BASE_URL`.
- LAN binding (`--address` / `--ip 0.0.0.0`) is still **not supported upstream**. `scripts/run-dev-server.ts` only derives `--port` for wrangler and always binds localhost. So `--lan` here remains a best-effort workaround (see limitations below).

## Features

- Automatically installs pnpm (if not installed)
- Checks Node.js version (requires v22.18.0+)
- Clones or updates cloudflare-os repository
- Installs all dependencies
- Creates default `.dev.vars` file
- Supports custom `--port` (passed through to upstream `pnpm run-local --port`)
- Supports local network (LAN) access via best-effort workaround

## Usage

### Basic Usage (localhost mode)

```bash
curl -fsSL https://raw.githubusercontent.com/anomixer/cloudflare-os-setup/main/cloudflare-os-setup.sh | bash
```

Or download and execute the script:

```bash
chmod +x cloudflare-os-setup.sh
./cloudflare-os-setup.sh
```

### LAN Mode (allow other devices to access)

```bash
./cloudflare-os-setup.sh --lan
./cloudflare-os-setup.sh --lan --port 8899
```

This sets `VITE_BACKEND_HOST=<LAN_IP>:<PORT>` so gatekeeper `BASE_URL`s advertise a LAN-reachable origin, and runs `pnpm run-local` (without `--port`, because upstream `dev-server-config.ts` prioritizes CLI `--port` and overrides `backendHost` back to `localhost:<PORT>`). Upstream automatically derives the port for wrangler from `VITE_BACKEND_HOST`.

> **Limitation:** upstream `scripts/run-dev-server.ts` does not forward `--ip`/`--address` to wrangler, so wrangler itself still listens on localhost. Other devices can only connect if you add a TCP forwarder on `0.0.0.0`, e.g.:
>
> ```bash
> # forward 0.0.0.0:8787 -> 127.0.0.1:8787
> socat TCP-LISTEN:8787,bind=0.0.0.0,fork TCP:127.0.0.1:8787
> ```
>
> This script does that **only** via documentation — it does not bypass `pnpm run-local` with a raw `wrangler dev` call, because that would skip the frontend build and gatekeeper config generation.

### Custom port

```bash
./cloudflare-os-setup.sh --port 8899
```

Passed through as `pnpm run-local --port 8899`. Upstream validates it must be an integer `1-65535`. Equivalent manual form: `VITE_BACKEND_HOST=localhost:8899 pnpm run-local`.

**Note:** There is no upstream `--lan` flag (it never existed). LAN access here is a local workaround, not an upstream feature.

## Requirements

- Node.js 22.18.0 or higher (required for upstream native TypeScript execution of `scripts/*.ts`)
- Linux/macOS (requires bash)
- Network connection (for cloning repository and installing dependencies)

## Script Flow

1. Check and install pnpm
2. Verify Node.js version
3. Clone/update cloudflare-os repository
4. Install npm dependencies
5. Create `.dev.vars` configuration file
6. Start development server

## Notes

- First run will clone the entire cloudflare-os repository, which may take some time
- Upstream restructured local dev entrypoints: `pnpm run-local` is now `node scripts/run-local.ts` (was `scripts/run-local.mjs`), and the server is `scripts/run-dev-server.ts` (was `run-dev-server.js`). Do not call `wrangler dev` directly — it skips the frontend build and gatekeeper `wrangler.dev.jsonc` generation.
- When using `--lan`/`--port` options, ensure firewall allows inbound connections on the chosen port (default 8787)
- For production environments, recommend using Cloudflare Tunnel or other secure methods to expose the service
- Official default binding to `127.0.0.1` is for security reasons

## Alternative Methods

### Using Cloudflare Tunnel (Official Recommendation)

For production or remote access, recommend using Cloudflare Zero Trust Private Network:

```bash
# Install cloudflared
docker run -d \
  --name cloudflared \
  --network host \
  -v ~/.cloudflared:/etc/cloudflared \
  cloudflare/cloudflared:latest \
  tunnel run
```

### Using Reverse Proxy

```nginx
server {
    listen 80;
    server_name your-lan-ip;
    
    location / {
        proxy_pass http://127.0.0.1:8787;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
    }
}
```

## Original Project

- [cloudflare/cloudflare-os](https://github.com/cloudflare/cloudflare-os)
- [Issue #86: custom port ignored / hardcoded localhost:8787 (fixed by PR #126)](https://github.com/cloudflare/cloudflare-os/issues/86)

## License

MIT
