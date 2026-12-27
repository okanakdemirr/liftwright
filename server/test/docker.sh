#!/usr/bin/env bash
# Follows the README from an empty folder: start, first user, sign-in, update. Needs only Docker and curl.
# Builds the image from this code; IMAGE=ghcr.io/okanakdemirr/liftwright:1 tries a published one instead.
set -euo pipefail
repo=$(cd "$(dirname "$0")/../.." && pwd)
dir=$(mktemp -d)
export COMPOSE_PROJECT_NAME=coach-setup-test HOST_PORT="${HOST_PORT:-18095}"
built=
if [ -z "${IMAGE:-}" ]; then export IMAGE=liftwright-setup-test; built=1; fi
url="http://127.0.0.1:$HOST_PORT"
finish() {
  code=$?
  [ $code = 0 ] || docker compose logs || true
  docker compose down || true
  [ -z "$built" ] || docker image rm "$IMAGE" || true
  cd / && rm -rf "$dir"
  exit $code
}
[ -z "$built" ] || docker build -t "$IMAGE" "$repo"
cp "$repo/compose.yaml" "$repo/settings.conf.example" "$dir"
cd "$dir"
trap finish EXIT

mkdir data
# A forgotten address is reported at once, not only in the logs
cp settings.conf.example settings.conf
if docker compose up -d --wait; then echo "Started without PUBLIC_URL" >&2; exit 1; fi
docker compose logs | grep -q 'Set PUBLIC_URL'
docker compose down
sed 's|^PUBLIC_URL=.*|PUBLIC_URL=https://coach.example|; s|^TIMEZONE=.*|TIMEZONE=Europe/Berlin|' settings.conf.example > settings.conf
login() { curl -fsS "$url/api/login" -H 'content-type: application/json' -H 'origin: https://okanakdemirr.github.io' -d "{\"username\":\"ana\",\"password\":\"$password\"}" -D "$dir/headers"; }
push_key() { curl -fsS "$url/api/push/key" -H "authorization: Bearer $token"; }

docker compose up -d --wait
password=$(docker compose exec -T coach coach add-user ana | sed -n 's/^password: //p')
token=$(login | sed 's/.*"token":"\([^"]*\)".*/\1/')
grep -qi '^access-control-allow-origin: https://okanakdemirr.github.io' "$dir/headers"
key=$(push_key)
[[ "$key" == *'"key":"B'* ]]
curl -fsS "$url/.well-known/oauth-authorization-server" | grep -q '"issuer":"https://coach.example/"'
docker compose exec -T coach coach reset-link | grep -q '^https://coach.example/reset?token='
[ "$(docker compose exec -T coach node -p "new (require('node:sqlite').DatabaseSync)(process.env.DB_FILE).prepare('SELECT timezone FROM users').get().timezone")" = Europe/Berlin ]

# The server does not run as root, and an address behind the proxy has its own sign-in limit
uid=$(docker compose exec -T coach sh -c 'for p in /proc/[0-9]*; do tr "\0" " " < $p/cmdline | grep -q "^node /app/src/index.js" && stat -c %u $p; done; true')
[ "$uid" -gt 0 ]
for i in $(seq 11); do code=$(curl -s -o /dev/null -w '%{http_code}' "$url/api/login" -H 'x-forwarded-for: 203.0.113.1' -H 'content-type: application/json' -d "{\"username\":\"nobody$i\",\"password\":\"x\"}"); done
[ "$code" = 429 ]
login > /dev/null

# An update replaces the container; the account, the sign-in and the notification key stay
docker compose down
docker compose up -d --wait
[ "$(push_key)" = "$key" ]
ls data data/backups
ls data/backups | grep -q '^fitcoach-.*\.db$'
echo "Docker setup works"
