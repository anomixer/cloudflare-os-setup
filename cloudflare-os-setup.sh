#!/usr/bin/env bash
set -euo pipefail

# Cloudflare OS Setup Script
# Original: https://github.com/cloudflare/cloudflare-os
# Upstream #86 (custom port) fixed by PR #126; --lan remains a local workaround
# because upstream scripts/run-dev-server.ts still binds localhost only.

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

usage() {
    cat <<'EOF'
Usage: ./cloudflare-os-setup.sh [--lan] [--port PORT]

  --lan          Advertise LAN IP via VITE_BACKEND_HOST and run pnpm run-local
  --port PORT    Custom port (1-65535, default 8787), forwarded to pnpm run-local
  -h, --help     Show this help
EOF
}

# Parse arguments (while/shift: `for ... shift` would skip args)
LAN_MODE=false
PORT="8787"
while [ $# -gt 0 ]; do
    case "$1" in
        --lan)
            LAN_MODE=true
            shift
            ;;
        --port)
            if [ $# -lt 2 ]; then
                echo -e "${RED}--port requires a value (1-65535)${NC}" >&2
                exit 1
            fi
            PORT="$2"
            shift 2
            ;;
        --port=*)
            PORT="${1#--port=}"
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo -e "${RED}Unknown argument: $1${NC}" >&2
            usage >&2
            exit 1
            ;;
    esac
done

if ! [[ "$PORT" =~ ^[0-9]+$ ]] || [ "$PORT" -lt 1 ] || [ "$PORT" -gt 65535 ]; then
    echo -e "${RED}--port must be an integer between 1 and 65535 (got: $PORT)${NC}" >&2
    exit 1
fi
# Normalize (strip leading zeros to match upstream getDevServerConfig)
PORT="$((10#$PORT))"

get_lan_ip() {
    local ip
    # Linux
    ip=$(hostname -I 2>/dev/null | awk '{print $1}') || true
    if [ -n "${ip:-}" ]; then
        echo "$ip"
        return 0
    fi
    # macOS
    ip=$(ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null) || true
    if [ -n "${ip:-}" ]; then
        echo "$ip"
        return 0
    fi
    # Generic fallback
    ip=$(ip addr show 2>/dev/null | grep 'inet ' | grep -v '127.0.0.1' | awk '{print $2}' | cut -d'/' -f1 | head -1) || true
    if [ -n "${ip:-}" ]; then
        echo "$ip"
        return 0
    fi
    return 1
}

echo -e "${GREEN}=== Cloudflare OS Setup ===${NC}"

# Check for pnpm
if ! command -v pnpm &> /dev/null; then
    echo -e "${RED}pnpm not found. Installing...${NC}"
    curl -fsSL https://get.pnpm.io/install.sh | sh -
    export PNPM_HOME="$HOME/.local/share/pnpm"
    export PATH="$PNPM_HOME:$PATH"
fi

echo -e "${YELLOW}Checking Node.js version...${NC}"
if ! command -v node &> /dev/null; then
    echo -e "${RED}Node.js not found. Please install Node.js 22.18.0 or higher.${NC}"
    exit 1
fi
NODE_RAW=$(node -v)
NODE_VER="${NODE_RAW#v}"
IFS='.' read -r NODE_MAJOR NODE_MINOR _ <<< "${NODE_VER%%-*}"
if [ "$NODE_MAJOR" -lt 22 ] || { [ "$NODE_MAJOR" -eq 22 ] && [ "${NODE_MINOR:-0}" -lt 18 ]; }; then
    echo -e "${RED}Node.js version must be 22.18.0 or higher for native TypeScript scripts (found: ${NODE_RAW})${NC}"
    exit 1
fi

# Clone or update cloudflare-os
if [ -d "cloudflare-os" ]; then
    echo -e "${YELLOW}cloudflare-os directory exists. Pulling latest changes...${NC}"
    cd cloudflare-os
    git pull
    cd ..
else
    echo -e "${YELLOW}Cloning cloudflare-os repository...${NC}"
    git clone https://github.com/cloudflare/cloudflare-os.git
fi

# Install dependencies
echo -e "${YELLOW}Installing dependencies...${NC}"
cd cloudflare-os
pnpm install

# Create .dev.vars if not exists (loaded by upstream scripts/run-dev-server.ts)
if [ ! -f .dev.vars ]; then
    echo -e "${YELLOW}Creating .dev.vars...${NC}"
    cat > .dev.vars << 'EOF'
# Cloudflare OS Local Dev Environment Variables
# Loaded automatically by scripts/run-dev-server.ts (gitignored upstream)
EOF
fi

echo -e "${GREEN}=== Setup Complete ===${NC}"
echo ""

# Start the development server.
# Always go through `pnpm run-local` (now scripts/run-local.ts upstream):
# calling `wrangler dev` directly would skip the frontend build and the
# gatekeeper wrangler.dev.jsonc generation.
if [ "$LAN_MODE" = true ]; then
    LAN_IP=$(get_lan_ip) || {
        echo -e "${RED}Could not detect LAN IP. Run without --lan, or set it manually:${NC}"
        echo -e "${YELLOW}  VITE_BACKEND_HOST=<YOUR_LAN_IP>:${PORT} pnpm run-local${NC}"
        exit 1
    }
    echo -e "${GREEN}Starting Cloudflare OS in LAN mode (port ${PORT})...${NC}"
    echo -e "${YELLOW}Local: http://localhost:${PORT}${NC}"
    echo -e "${YELLOW}LAN:   http://${LAN_IP}:${PORT}${NC}"
    echo ""
    echo -e "${YELLOW}Note: upstream wrangler still binds localhost only.${NC}"
    echo -e "${YELLOW}If other devices cannot connect, forward 0.0.0.0:${PORT} -> 127.0.0.1:${PORT}, e.g.:${NC}"
    echo -e "  socat TCP-LISTEN:${PORT},bind=0.0.0.0,fork TCP:127.0.0.1:${PORT}"
    echo ""
    export VITE_BACKEND_HOST="${LAN_IP}:${PORT}"
    # Do not pass `--port` here: upstream `dev-server-config.ts` prioritizes CLI `--port`
    # and resets `backendHost` to `localhost:<PORT>`, ignoring `VITE_BACKEND_HOST`.
    # When `--port` is omitted, upstream parses the port from VITE_BACKEND_HOST
    # for wrangler while keeping the LAN IP for gatekeeper BASE_URLs.
    pnpm run-local
else
    echo -e "${GREEN}Starting Cloudflare OS in localhost mode (port ${PORT})...${NC}"
    echo -e "${YELLOW}Access at: http://localhost:${PORT}${NC}"
    echo ""
    if [ "$PORT" = "8787" ]; then
        pnpm run-local
    else
        pnpm run-local --port "${PORT}"
    fi
fi
