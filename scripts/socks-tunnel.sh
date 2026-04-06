#!/bin/bash
# Start or restart the SOCKS5 SSH tunnel.

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
ENV_FILE="$ROOT_DIR/.env.local"

if [ ! -f "$ENV_FILE" ]; then
  echo "Missing $ENV_FILE. Copy .env.example to .env.local and fill values."
  exit 1
fi

set -a
source "$ENV_FILE"
set +a

PROXY_HOST="${PROXY_HOST:?Missing PROXY_HOST in .env.local}"
SSH_USER="${SSH_USER:-root}"
SOCKS_PORT="${SOCKS_PORT:-1080}"
SSH_KEY="${SSH_KEY_PATH_MAC:-$HOME/.ssh/id_ed25519}"

pkill -f "ssh -D $SOCKS_PORT.*$PROXY_HOST" 2>/dev/null
sleep 1

echo "Starting SOCKS5 tunnel..."
ssh -D $SOCKS_PORT -N -f \
  -o ServerAliveInterval=15 \
  -o ServerAliveCountMax=3 \
  -o ExitOnForwardFailure=yes \
  -o StrictHostKeyChecking=no \
  -o ConnectTimeout=10 \
  -i "$SSH_KEY" \
  ${SSH_USER}@$PROXY_HOST

if pgrep -f "ssh -D $SOCKS_PORT.*$PROXY_HOST" >/dev/null 2>&1; then
  echo "SOCKS5 tunnel running on localhost:$SOCKS_PORT"
else
  echo "FAILED to start tunnel"
  exit 1
fi
