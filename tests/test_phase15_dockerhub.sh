#!/usr/bin/env bash
# Phase 15 — Docker Hub publishing configuration verification.
# Confirms the push stage exists, is opt-in, and a build with push disabled succeeds.

set -u
BASE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$BASE/ansible"
PW="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt 2>/dev/null | sed -n 's/vault_jenkins_admin_password: "\(.*\)"/\1/p')"

PASS=0; FAIL=0
pass() { echo "  [PASS] $1"; PASS=$((PASS+1)); }
fail() { echo "  [FAIL] $1"; FAIL=$((FAIL+1)); }
section() { echo; echo "============================================================"; echo " $1"; echo "============================================================"; }

section "1. PIPELINE CONFIGURATION"
PIPELINE_XML="$(curl -s -u "admin:$PW" http://127.0.0.1:8080/job/ldap-manager-ci/config.xml)"
echo "$PIPELINE_XML" | grep -q 'CpsFlowDefinition' && pass "Inline pipeline script configured in Jenkins" || fail "Inline script missing"
echo "$PIPELINE_XML" | grep -q 'Docker Hub publish' && pass "Publish stage present" || fail "Publish stage missing"
if echo "$PIPELINE_XML" | grep -q "credentialsId: 'dockerhub-credentials'" || echo "$PIPELINE_XML" | grep -q 'credentialsId: &apos;dockerhub-credentials&apos;'; then
  pass "Uses Jenkins credential ID dockerhub-credentials"
else
  fail "Credential ID missing"
fi
echo "$PIPELINE_XML" | grep -q 'PUSH_TO_DOCKERHUB' && pass "Publishing is opt-in via parameter" || fail "Parameter gate missing"
echo "$PIPELINE_XML" | grep -q 'docker push' && pass "Push commands present" || fail "Push commands missing"

section "2. JENKINS JOB PARAMETER"
CONFIG="$(curl -s -u "admin:$PW" http://127.0.0.1:8080/job/ldap-manager-ci/api/json)"
echo "$CONFIG" | grep -q '"name":"PUSH_TO_DOCKERHUB"' \
  && pass "Job has PUSH_TO_DOCKERHUB parameter" || fail "Job parameter missing"

section "3. LATEST BUILD WITH PUSH DISABLED"
BUILD="$(curl -s -u "admin:$PW" http://127.0.0.1:8080/job/ldap-manager-ci/lastBuild/api/json)"
echo "$BUILD" | grep -q '"result":"SUCCESS"' && pass "Latest build: SUCCESS" || fail "Latest build not SUCCESS"
CONSOLE="$(curl -s -u "admin:$PW" http://127.0.0.1:8080/job/ldap-manager-ci/lastBuild/consoleText)"
echo "$CONSOLE" | grep -q '(Docker Hub publish)' && pass "Publish stage executed" || fail "Publish stage not executed"
if echo "$CONSOLE" | grep -q 'Docker Hub push skipped'; then
  pass "Push correctly skipped when disabled"
elif echo "$CONSOLE" | grep -q 'Login Succeeded' && echo "$CONSOLE" | grep -q 'docker push'; then
  pass "Push correctly executed when enabled"
else
  fail "Neither skip message nor successful push found"
fi
echo "$CONSOLE" | grep -q 'Finished: SUCCESS' && pass "Pipeline completed successfully" || fail "Pipeline did not complete"

section "4. DOCUMENTATION"
[ -f "$BASE/docs/PHASE15_DOCKERHUB.md" ] && pass "Docker Hub setup guide exists" || fail "Setup guide missing"
grep -q 'dockerhub-credentials' "$BASE/docs/PHASE15_DOCKERHUB.md" && pass "Guide documents the credential ID" || fail "Guide missing credential ID"

echo
echo "============================================================"
echo " RESULT: $PASS passed, $FAIL failed"
echo "============================================================"
[ "$FAIL" -eq 0 ]
