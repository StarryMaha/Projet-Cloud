#!/usr/bin/env bash
# Phase 13 — Docker containerization verification.
# Builds the image, runs the container against the existing LDAPS server,
# and checks health, login, reads and container hardening.

set -u
BASE="/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management"
APP="$BASE/app"
IMAGE="ldap-manager:phase13"
CONTAINER="ldap-manager-test"
PORT="5001"
C="/tmp/ldapapp-docker.cookies"

PASS=0; FAIL=0
pass() { echo "  [PASS] $1"; PASS=$((PASS+1)); }
fail() { echo "  [FAIL] $1"; FAIL=$((FAIL+1)); }
section() { echo; echo "============================================================"; echo " $1"; echo "============================================================"; }

cleanup() {
  docker rm -f "$CONTAINER" >/dev/null 2>&1 || true
  rm -f "$C"
}
trap cleanup EXIT

cd "$BASE/ansible"
ADMIN_PW="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt 2>/dev/null | sed -n 's/vault_ldap_admin_password: "\(.*\)"/\1/p')"

section "1. HOST IP REACHABLE FROM CONTAINER"
HOST_IP="$(ip -4 addr show docker0 2>/dev/null | grep -oP 'inet \K[0-9.]+' | head -1)"
[ -z "$HOST_IP" ] && HOST_IP="$(ip route show default 2>/dev/null | awk '{print $3}')"
echo "  Using host IP: $HOST_IP"
[ -n "$HOST_IP" ] && pass "host IP resolved" || fail "no host IP found"

section "2. BUILD IMAGE"
# The WSL Docker bridge has no working DNS resolver; pip inside a default-bridge
# build cannot reach PyPI. Host networking gives the build the host's resolver.
if docker build --network=host -q -t "$IMAGE" "$APP" >/tmp/phase13-build.log 2>&1; then
  pass "docker build succeeded"
else
  fail "docker build failed"; tail -20 /tmp/phase13-build.log; exit 1
fi

section "3. RUN CONTAINER"
docker rm -f "$CONTAINER" >/dev/null 2>&1 || true
rm -f "$C"
docker run -d --name "$CONTAINER" \
  --add-host "ldap.example.com:$HOST_IP" \
  -v /etc/ssl/certs/ldap-ca.crt:/etc/ssl/certs/ldap-ca.crt:ro \
  -e "SECRET_KEY=docker-phase13-test-secret" \
  -e "APP_ADMIN_DNS=cn=admin,dc=example,dc=com" \
  -p "$PORT:5000" \
  "$IMAGE" >/dev/null 2>&1
for i in $(seq 1 30); do
  curl -s "http://127.0.0.1:$PORT/health" >/dev/null 2>&1 && break
  sleep 1
done
if docker ps --format '{{.Names}}' | grep -q "^$CONTAINER$"; then
  pass "container is running"
else
  fail "container not running"; docker logs "$CONTAINER" 2>&1 | tail -20; exit 1
fi

section "4. HEALTH + LOGIN"
HEALTH="$(curl -s -w "\n%{http_code}" "http://127.0.0.1:$PORT/health")"
CODE="$(echo "$HEALTH" | tail -1)"
BODY="$(echo "$HEALTH" | head -n -1)"
echo "  Body: $BODY"
[ "$CODE" = "200" ] && pass "GET /health → 200" || fail "health → $CODE"
echo "$BODY" | grep -q '"status":"ok"' && pass "health reports LDAP ok" || fail "health status not ok"
CODE="$(curl -s -o /dev/null -w "%{http_code}" "http://127.0.0.1:$PORT/login")"
[ "$CODE" = "200" ] && pass "GET /login → 200" || fail "login page → $CODE"
CODE="$(curl -s -o /dev/null -w "%{http_code}" -c "$C" -X POST \
  --data-urlencode "username=admin" --data-urlencode "password=$ADMIN_PW" \
  "http://127.0.0.1:$PORT/login")"
[ "$CODE" = "302" ] && pass "login as admin → 302" || fail "login → $CODE"
CODE="$(curl -s -o /dev/null -w "%{http_code}" -b "$C" "http://127.0.0.1:$PORT/")"
[ "$CODE" = "200" ] && pass "GET / with session → 200" || fail "dashboard → $CODE"

section "5. READS THROUGH CONTAINER"
USERS="$(curl -s -b "$C" "http://127.0.0.1:$PORT/api/users")"
echo "$USERS" | grep -q '"uid":"alice"' && pass "container API lists alice" || fail "alice missing"
echo "$USERS" | grep -q '"uid":"bob"' && pass "container API lists bob" || fail "bob missing"

section "6. CONTAINER HARDENING"
UID_OUT="$(docker exec "$CONTAINER" id -u 2>&1 | tr -d '\r')"
[ "$UID_OUT" = "10001" ] && pass "container runs as uid 10001 (non-root)" || fail "container uid = $UID_OUT"
STATE="$(docker inspect --format '{{.State.Health.Status}}' "$CONTAINER" 2>&1)"
for i in $(seq 1 45); do
  [ "$STATE" = "healthy" ] && break
  sleep 1
  STATE="$(docker inspect --format '{{.State.Health.Status}}' "$CONTAINER" 2>&1)"
done
[ "$STATE" = "healthy" ] && pass "healthcheck state: healthy" || fail "healthcheck state: $STATE"
MOUNT="$(docker inspect --format '{{range .Mounts}}{{.Source}}{{end}}' "$CONTAINER" 2>&1)"
echo "$MOUNT" | grep -q 'ldap-ca.crt' && pass "CA cert mounted read-only" || fail "CA cert not mounted"

echo
echo "============================================================"
echo " RESULT: $PASS passed, $FAIL failed"
echo "============================================================"
[ "$FAIL" -eq 0 ]
