#!/usr/bin/env bash
# Builds the image, starts OmniRoute next to a stand-in provider
# (docker-compose.yml) and checks what a template user depends on: the
# dashboard and the /v1 API are locked, the generated password works, an API
# key issued in the dashboard routes a chat to a connected provider, and the
# data survives a restart.
# Used locally and by CI. Needs docker, curl, python3 and openssl.
set -euo pipefail

cd "$(dirname "$0")/.."
PORT="${SMOKE_PORT:-39500}"
BASE="http://127.0.0.1:$PORT"
export SMOKE_PORT="$PORT"
export SMOKE_ADMIN_PASSWORD="smoke-$(openssl rand -hex 12)"
WORK="$(mktemp -d)"
COOKIE=""
CSRF=""

compose() { docker compose -p omniroute-smoke -f docker-compose.yml "$@"; }

cleanup() {
  compose down -v --remove-orphans >/dev/null 2>&1 || true
  rm -rf "$WORK"
}
trap cleanup EXIT

fail() {
  echo "FAIL: $*" >&2
  [ -f "$WORK/body" ] && { echo "--- last response:" >&2; head -c 2000 "$WORK/body" >&2; echo >&2; }
  compose logs --tail 80 omniroute >&2 || true
  exit 1
}

start() {
  compose up -d >/dev/null 2>&1 || { compose logs --tail 80 >&2; fail "containers did not start"; }
  for _ in $(seq 1 240); do
    [ "$(status /healthz)" = 200 ] && return 0
    sleep 1
  done
  fail "server did not answer /healthz"
}

# Usage: status [curl options] <path>. Prints the HTTP status code.
status() {
  local path="${!#}" opts=("${@:1:$#-1}")
  curl -s -o /dev/null -w '%{http_code}' ${opts[@]+"${opts[@]}"} "$BASE$path" 2>/dev/null || true
}

# Usage: call <method> <path> [json body] [curl options]. Saves the body in
# $WORK/body and the headers in $WORK/headers; prints the status code.
call() {
  local method="$1" path="$2" body="${3:-}"
  shift 3 2>/dev/null || shift $#
  local args=(-s -X "$method" -D "$WORK/headers" -o "$WORK/body" -w '%{http_code}')
  [ -n "$body" ] && args+=(-H 'content-type: application/json' --data-binary "$body")
  curl "${args[@]}" "$@" "$BASE$path" || true
}

# Dashboard calls carry the session cookie, a same-origin Origin and the CSRF token.
dash() {
  call "$1" "$2" "${3:-}" -H "Cookie: $COOKIE" -H "Origin: $BASE" -H "x-omniroute-csrf: $CSRF"
}

json() { python3 -I -c "import json, sys; d = json.load(open(sys.argv[1])); print(eval(sys.argv[2], {'d': d}))" "$WORK/body" "$1"; }

# Keeps the session cookie in COOKIE when the login succeeds and the status in
# LOGIN_STATUS. Call it directly, not in $(...), or COOKIE is lost.
login() {
  LOGIN_STATUS="$(call POST /api/auth/login "{\"password\":\"$1\"}" -H "Origin: $BASE")"
  COOKIE="$(grep -i '^set-cookie: auth_token=' "$WORK/headers" | head -n1 | sed 's/^[^:]*: *//; s/;.*//' | tr -d '\r' || true)"
}

csrf() {
  [ "$(call GET /api/auth/csrf "" -H "Cookie: $COOKIE")" = 200 ] || fail "could not get a CSRF token"
  CSRF="$(json "d.get('token') or ''")"
}

chat() {
  call POST /v1/chat/completions \
    '{"model":"smoke/smoke-model","messages":[{"role":"user","content":"Say hello"}]}' \
    -H "Authorization: Bearer $1"
}

if [ -z "${SKIP_BUILD:-}" ]; then
  compose build omniroute
fi
compose down -v --remove-orphans >/dev/null 2>&1 || true

echo "== first boot"
start
compose exec -T omniroute node -p 'require("/app/package.json").version' | sed 's/^/OmniRoute /'
[ "$(compose exec -T omniroute stat -c %U /proc/1)" = node ] || fail "server is not running as the unprivileged user"
compose exec -T omniroute test -f /data/storage.sqlite || fail "the database is not on the volume"
compose exec -T omniroute test -f /data/server.env || fail "the generated secrets are not on the volume"

echo "== the dashboard and the API are locked"
code="$(status /dashboard)"
case "$code" in 302 | 303 | 307 | 308) ;; *) fail "/dashboard is reachable without a login (HTTP $code)" ;; esac
for path in /api/keys /api/providers /api/provider-nodes /api/settings; do
  code="$(status "$path")"
  [ "$code" = 401 ] || [ "$code" = 403 ] || fail "$path is reachable without a login (HTTP $code)"
done
[ "$(status /v1/models)" = 401 ] || fail "/v1/models works without an API key"
[ "$(chat "")" = 401 ] || fail "a chat works without an API key"

echo "== login"
login wrong-password-123
[ "$LOGIN_STATUS" = 401 ] || fail "a wrong password was not refused (HTTP $LOGIN_STATUS)"
[ -z "$COOKIE" ] || fail "a wrong password got a session cookie"
login "$SMOKE_ADMIN_PASSWORD"
[ "$LOGIN_STATUS" = 200 ] || fail "login with the generated password failed (HTTP $LOGIN_STATUS)"
[ -n "$COOKIE" ] || fail "login did not set the session cookie"
csrf
[ "$(status -H "Cookie: $COOKIE" /dashboard)" = 200 ] || fail "the dashboard did not load after login"

echo "== issue an API key"
code="$(dash POST /api/keys '{"name":"smoke"}')"
case "$code" in 200 | 201) ;; *) fail "creating an API key failed (HTTP $code)" ;; esac
KEY="$(json "d['key']")"
[ -n "$KEY" ] || fail "no API key in the response"
[ "$(status -H "Authorization: Bearer $KEY" /v1/models)" = 200 ] || fail "/v1/models refused the new API key"
[ "$(status -H "Authorization: Bearer sk-wrong-key" /v1/models)" = 401 ] || fail "/v1/models took a wrong API key"

echo "== connect a provider"
code="$(dash POST /api/provider-nodes '{"name":"Smoke","prefix":"smoke","apiType":"chat","type":"openai-compatible","baseUrl":"http://fake-openai:8000/v1"}')"
case "$code" in 200 | 201) ;; *) fail "adding an OpenAI-compatible provider failed (HTTP $code)" ;; esac
NODE="$(json "d['node']['id']")"
code="$(dash POST /api/providers "{\"provider\":\"$NODE\",\"apiKey\":\"smoke-openai-key\",\"name\":\"Smoke key\"}")"
case "$code" in 200 | 201) ;; *) fail "adding the provider's key failed (HTTP $code)" ;; esac

echo "== a chat goes through the gateway"
# A new connection stays inactive until OmniRoute's own connection test passes.
for _ in $(seq 1 30); do
  code="$(chat "$KEY")"
  [ "$code" = 200 ] && break
  sleep 1
done
[ "$code" = 200 ] || fail "the chat failed (HTTP $code)"
grep -q 'Hello from the smoke test model.' "$WORK/body" || fail "the chat did not return the provider's answer"

echo "== restart keeps the data"
compose down >/dev/null 2>&1
start
login wrong-password-123
[ "$LOGIN_STATUS" = 401 ] || fail "a wrong password was not refused after restart (HTTP $LOGIN_STATUS)"
login "$SMOKE_ADMIN_PASSWORD"
[ "$LOGIN_STATUS" = 200 ] || fail "login failed after restart (HTTP $LOGIN_STATUS)"
code="$(chat "$KEY")"
[ "$code" = 200 ] || fail "the API key or provider is gone after restart (HTTP $code)"
grep -q 'Hello from the smoke test model.' "$WORK/body" || fail "the chat did not work after restart"

echo "PASS"
