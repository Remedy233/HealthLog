#!/usr/bin/env bash
# HealthLog with the zh-CN work, for a hands-on trial on this machine.
#
# One command, no arguments. It clones the branch, writes an .env with fresh
# secrets, builds the image from source and starts the app with its database.
# Running it again upgrades in place and keeps the data volume.
#
#   curl -fsSL https://raw.githubusercontent.com/Remedy233/HealthLog/zh-demo/scripts/try-zh-demo.sh | bash
#
# or, from a copy of this file:  bash try-zh-demo.sh
set -euo pipefail

BRANCH=zh-demo
REPO=https://github.com/Remedy233/HealthLog.git
DIR="${HOME}/healthlog-zh-demo"
PORT="${PORT:-3000}"

say() { printf '\n\033[1m==> %s\033[0m\n' "$*"; }

say "docker"
if ! command -v docker >/dev/null 2>&1; then
  echo "docker is not installed. On Debian/Ubuntu:"
  echo "  curl -fsSL https://get.docker.com | sh"
  exit 1
fi
if ! docker compose version >/dev/null 2>&1; then
  echo "docker compose v2 is missing (the 'docker compose' subcommand)."
  exit 1
fi
docker --version
docker compose version

say "source"
if [ -d "$DIR/.git" ]; then
  git -C "$DIR" fetch --depth 1 origin "$BRANCH"
  git -C "$DIR" checkout -B "$BRANCH" FETCH_HEAD
else
  git clone --depth 1 --branch "$BRANCH" "$REPO" "$DIR"
fi
cd "$DIR"
git log --oneline -5

say "secrets"
if [ -f .env ]; then
  echo "keeping the existing .env"
else
  gen() { head -c 48 /dev/urandom | base64 | tr -d '/+=' | head -c 48; }
  cat > .env <<EOF
# Generated for the trial. Not for production use.
POSTGRES_PASSWORD=$(gen)
ENCRYPTION_KEY=$(head -c 32 /dev/urandom | base64)
API_TOKEN_HMAC_KEY=$(gen)
SETUP_TOKEN=$(gen)
APP_URL=http://$(hostname -I | awk '{print $1}'):${PORT}
NEXT_PUBLIC_APP_URL=http://$(hostname -I | awk '{print $1}'):${PORT}
SESSION_COOKIE_SECURE=false
PASSWORD_BREACH_CHECK_DISABLED=true
UPDATE_CHECK_DISABLED=true
EOF
  chmod 600 .env
fi

say "build (this is the slow part: a Next.js image from source)"
cat > docker-compose.trial.yml <<'EOF'
services:
  app:
    image: healthlog-zh-demo:local
    build:
      context: .
      dockerfile: Dockerfile
    ports:
      - "${PORT:-3000}:3000"
EOF
docker compose -f docker-compose.yml -f docker-compose.trial.yml build app

say "start"
docker compose -f docker-compose.yml -f docker-compose.trial.yml up -d

say "wait for the app"
for i in $(seq 1 90); do
  if curl -fsS "http://127.0.0.1:${PORT}/api/health" >/dev/null 2>&1; then
    echo "up after ${i}s"
    break
  fi
  sleep 1
done

IP="$(hostname -I | awk '{print $1}')"
SETUP="$(grep '^SETUP_TOKEN=' .env | cut -d= -f2-)"
say "ready"
cat <<EOF
  open:        http://${IP}:${PORT}
  setup token: ${SETUP}

  The first screen asks for that setup token: it proves you own the instance and
  creates the admin account. Then set the language to 简体中文 in the account
  settings, or open http://${IP}:${PORT}/zh-CN to land on it directly.

  logs:    cd ${DIR} && docker compose -f docker-compose.yml -f docker-compose.trial.yml logs -f app
  stop:    cd ${DIR} && docker compose -f docker-compose.yml -f docker-compose.trial.yml down
  wipe:    cd ${DIR} && docker compose -f docker-compose.yml -f docker-compose.trial.yml down -v
EOF
