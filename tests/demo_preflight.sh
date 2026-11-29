#!/usr/bin/env bash
# Quick preflight before a live demo. Does not change anything.
set -u
BASE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

PASS=0; FAIL=0
pass() { echo "  [PASS] $1"; PASS=$((PASS+1)); }
fail() { echo "  [FAIL] $1"; FAIL=$((FAIL+1)); }
section() { echo; echo "=== $1 ==="; }

section "Base services"
for svc in slapd freeradius apache2; do
  if [ "$(systemctl is-active "$svc" 2>/dev/null)" = "active" ]; then
    pass "$svc is active"
  else
    fail "$svc is not active"
  fi
done

section "Jenkins"
if systemctl is-active jenkins >/dev/null 2>&1 || docker ps --format '{{.Names}}' | grep -qx jenkins; then
  pass "Jenkins is running"
else
  fail "Jenkins is not running"
fi
CODE="$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8080/login)"
[ "$CODE" = "200" ] && pass "Jenkins UI reachable" || fail "Jenkins UI HTTP $CODE"

section "minikube / app"
if minikube status 2>/dev/null | grep -q 'apiserver: Running'; then
  pass "minikube control plane running"
else
  fail "minikube not running"
fi
READY="$(kubectl get deployment ldap-manager -o jsonpath='{.status.readyReplicas}' 2>/dev/null)"
[ "$READY" = "1" ] && pass "App pod ready" || fail "App pod not ready"
IP="$(minikube ip 2>/dev/null)"
HEALTH="$(curl -fsS "http://$IP:30080/health" 2>/dev/null || true)"
echo "$HEALTH" | grep -q '"status":"ok"' && pass "/health ok" || fail "/health not ok"

section "Docker Hub"
TAGS="$(curl -fsS 'https://hub.docker.com/v2/repositories/hydroxide2/ldap-manager/tags?page_size=10' 2>/dev/null)"
echo "$TAGS" | grep -q '"name":"latest"' && pass "Docker Hub tag latest exists" || fail "Docker Hub tag latest missing"
echo "$TAGS" | grep -q '"name":"10"' && pass "Docker Hub tag 10 exists" || fail "Docker Hub tag 10 missing"

section "Project files"
[ -f "$BASE/docs/LIVE_DEMO_GUIDE.md" ] && pass "Live demo guide exists" || fail "Live demo guide missing"
[ -f "$BASE/tests/final_verification.sh" ] && pass "Final verification script exists" || fail "Final verification script missing"

echo
echo "=== RESULT: $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
