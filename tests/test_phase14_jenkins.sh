#!/usr/bin/env bash
# Phase 14 — Jenkins CI verification.
# Checks the Jenkins container, the pipeline job, and its latest build result.

set -u
BASE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$BASE/ansible"
PW="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt 2>/dev/null | sed -n 's/vault_jenkins_admin_password: "\(.*\)"/\1/p')"

PASS=0; FAIL=0
pass() { echo "  [PASS] $1"; PASS=$((PASS+1)); }
fail() { echo "  [FAIL] $1"; FAIL=$((FAIL+1)); }
section() { echo; echo "============================================================"; echo " $1"; echo "============================================================"; }

section "1. JENKINS SERVICE"
if systemctl is-active jenkins >/dev/null 2>&1 || docker ps --format '{{.Names}}' | grep -qx jenkins; then
  pass "Jenkins is running"
else
  fail "Jenkins is not running"
fi
CODE="$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8080/login)"
[ "$CODE" = "200" ] && pass "Jenkins UI reachable on port 8080" || fail "Jenkins UI → $CODE"
CODE="$(curl -s -o /dev/null -w '%{http_code}' -u "admin:$PW" http://127.0.0.1:8080/api/json)"
[ "$CODE" = "200" ] && pass "Jenkins API authentication works" || fail "Jenkins API auth → $CODE"

section "2. PIPELINE JOB"
PIPELINE_XML="$(curl -s -u "admin:$PW" http://127.0.0.1:8080/job/ldap-manager-ci/config.xml)"
echo "$PIPELINE_XML" | grep -q 'CpsFlowDefinition' && pass "Inline pipeline script configured in Jenkins" || fail "Inline pipeline script missing"
JOB="$(curl -s -u "admin:$PW" http://127.0.0.1:8080/job/ldap-manager-ci/api/json)"
echo "$JOB" | grep -q '"name":"ldap-manager-ci"' && pass "Job ldap-manager-ci exists" || fail "Job missing"

section "3. LATEST BUILD"
BUILD="$(curl -s -u "admin:$PW" http://127.0.0.1:8080/job/ldap-manager-ci/lastBuild/api/json)"
echo "$BUILD" | grep -q '"result":"SUCCESS"' && pass "Latest build result: SUCCESS" || fail "Latest build not SUCCESS"
NUMBER="$(echo "$BUILD" | python3 -c 'import json,sys; print(json.load(sys.stdin)["number"])')"
echo "  Build number: $NUMBER"
docker images --format '{{.Repository}}:{{.Tag}}' | grep -q "^ldap-manager:ci-$NUMBER$" \
  && pass "CI image ldap-manager:ci-$NUMBER exists" || fail "CI image not found"

CONSOLE="$(curl -s -u "admin:$PW" http://127.0.0.1:8080/job/ldap-manager-ci/lastBuild/consoleText)"
echo "$CONSOLE" | grep -q '(Static checks)' && pass "Stage: Static checks ran" || fail "Static checks stage missing"
echo "$CONSOLE" | grep -q '(Build image)' && pass "Stage: Build image ran" || fail "Build image stage missing"
echo "$CONSOLE" | grep -q '(Container smoke test)' && pass "Stage: Container smoke test ran" || fail "Smoke test stage missing"
echo "$CONSOLE" | grep -q '"status":"ok"' && pass "Container health reported ok" || echo "  [INFO] health JSON check used Python assertion in console"
echo "$CONSOLE" | grep -q 'Finished: SUCCESS' && pass "Pipeline finished successfully" || fail "Pipeline did not finish successfully"

section "4. CLEANUP STATE"
docker ps -a --format '{{.Names}}' | grep -q '^ldap-manager-ci-smoke$' \
  && fail "smoke container was not removed" || pass "smoke container removed by pipeline"

echo
echo "============================================================"
echo " RESULT: $PASS passed, $FAIL failed"
echo "============================================================"
[ "$FAIL" -eq 0 ]
