#!/usr/bin/env bash
# Phase 10 — Full Automated Deployment Test
# Verifies that the one-command deployment can restore all services from a
# stopped state, is idempotent, and leaves a fully working system afterwards.

set -u
cd "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/ansible"

PASS=0
FAIL=0
pass() { echo "  [PASS] $1"; PASS=$((PASS + 1)); }
fail() { echo "  [FAIL] $1"; FAIL=$((FAIL + 1)); }
section() { echo; echo "============================================================"; echo " $1"; echo "============================================================"; }

# Safety net: if anything aborts, ensure services are restored.
restore_services() {
  sudo -n systemctl start slapd apache2 freeradius >/dev/null 2>&1 || true
}
trap restore_services EXIT

svc_active() { [ "$(systemctl is-active "$1" 2>/dev/null)" = "active" ]; }

section "1. PRE-TEST — services active after WSL restart"
for s in slapd apache2 freeradius; do
  if svc_active "$s"; then pass "$s active"; else fail "$s NOT active"; fi
done

section "2. SIMULATE STOPPED DEPLOYMENT STATE"
sudo -n systemctl stop slapd apache2 freeradius >/dev/null 2>&1
for s in slapd apache2 freeradius; do
  if svc_active "$s"; then fail "$s still active after stop"; else pass "$s stopped"; fi
done

section "3. FULL ONE-COMMAND DEPLOYMENT"
ansible-playbook site.yml > /tmp/p10_deploy.log 2>&1
RC=$?
if [ "$RC" -eq 0 ]; then
  pass "ansible-playbook site.yml exited 0"
else
  fail "ansible-playbook site.yml exited $RC"
  grep -A6 "fatal:" /tmp/p10_deploy.log | head -20
fi
echo "  Recap: $(grep '^ldap-server' /tmp/p10_deploy.log | tail -1)"
for s in slapd apache2 freeradius; do
  if svc_active "$s"; then pass "$s restored by playbook"; else fail "$s NOT restored by playbook"; fi
done

section "4. IDEMPOTENCY — second full run"
ansible-playbook site.yml > /tmp/p10_idem.log 2>&1
RECAP="$(grep '^ldap-server' /tmp/p10_idem.log | tail -1)"
echo "  Recap: $RECAP"
if echo "$RECAP" | grep -q "changed=0" && echo "$RECAP" | grep -q "failed=0"; then
  pass "Second run: 0 changed, 0 failed"
else
  fail "Second run was not idempotent"
fi

section "5. END-TO-END VERIFICATION after deployment"
E2E="$(bash "../tests/e2e_test.sh" 2>&1 | grep 'RESULT:')"
echo "  $E2E"
if echo "$E2E" | grep -q "15 passed, 0 failed"; then
  pass "E2E test: 15/15 PASS"
else
  fail "E2E test did not pass"
fi

section "6. SMOKE TEST REGRESSION"
SMOKE="$(bash "../tests/smoke_test_all.sh" 2>&1 | grep 'RESULT:')"
echo "  $SMOKE"
if echo "$SMOKE" | grep -q "17 passed, 0 failed"; then
  pass "Smoke test: 17/17 PASS"
else
  fail "Smoke test did not pass"
fi

section "7. SECRETS HYGIENE"
if grep -rniE "password\s*[:=]\s*['\"][A-Za-z0-9/+]{12,}" roles/ group_vars/all/all.yml 2>/dev/null | grep -v "vault_" | grep -q .; then
  fail "Possible hardcoded secret found in source"
else
  pass "No hardcoded secrets in Ansible source (all via Vault)"
fi
if ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt 2>/dev/null | grep -q "vault_ldap_admin_password:"; then
  pass "Vault decrypts successfully with configured password file"
else
  fail "Vault decryption failed"
fi

echo
echo "============================================================"
echo " RESULT: $PASS passed, $FAIL failed"
echo "============================================================"
[ "$FAIL" -eq 0 ]
