#!/usr/bin/env bash
# End-to-end smoke test of all currently deployed components (Phases 0-6).
# Run from WSL: bash /mnt/c/Users/admin/Desktop/Projet\ Cloud/centralized-user-management/tests/smoke_test_all.sh
set -u

ANSIBLE_DIR="/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/ansible"
cd "$ANSIBLE_DIR" || { echo "Cannot cd to $ANSIBLE_DIR"; exit 1; }

echo "Loading secrets from Ansible Vault..."
VAULT_OUT="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt 2>/dev/null)"
ADMIN_PW="$(printf '%s\n' "$VAULT_OUT" | sed -n 's/vault_ldap_admin_password: "\(.*\)"/\1/p')"
RADIUS_SECRET="$(printf '%s\n' "$VAULT_OUT" | sed -n 's/vault_radius_client_secret: "\(.*\)"/\1/p')"
TEST_PW="$(printf '%s\n' "$VAULT_OUT" | sed -n 's/vault_test_user_password: "\(.*\)"/\1/p')"
SVC_PW="$(printf '%s\n' "$VAULT_OUT" | sed -n 's/vault_radius_service_password: "\(.*\)"/\1/p')"

BASE="dc=example,dc=com"
ADMIN="cn=admin,$BASE"
PASS=0
FAIL=0

run() {
  # run <label> <command...>
  local label="$1"; shift
  if "$@" >/dev/null 2>&1; then
    printf '  [PASS] %s\n' "$label"
    PASS=$((PASS + 1))
  else
    printf '  [FAIL] %s\n' "$label"
    FAIL=$((FAIL + 1))
  fi
}

expect_eq() {
  # expect_eq <label> <expected> <actual>
  local label="$1" expected="$2" actual="$3"
  if [ "$actual" = "$expected" ]; then
    printf '  [PASS] %s (got %s)\n' "$label" "$actual"
    PASS=$((PASS + 1))
  else
    printf '  [FAIL] %s (expected %s, got %s)\n' "$label" "$expected" "$actual"
    FAIL=$((FAIL + 1))
  fi
}

echo
echo "============================================================"
echo " 1. SERVICES"
echo "============================================================"
for svc in slapd apache2 freeradius; do
  state="$(systemctl is-active "$svc" 2>/dev/null)"
  expect_eq "$svc active" "active" "$state"
done

echo
echo "============================================================"
echo " 2. OPENLDAP — BIND, TLS, DIRECTORY"
echo "============================================================"
run "Admin bind (simple)"        ldapwhoami -x -D "$ADMIN" -w "$ADMIN_PW"
run "Admin bind (StartTLS)"      ldapwhoami -x -ZZ -H ldap://127.0.0.1 -D "$ADMIN" -w "$ADMIN_PW"
run "Admin bind (LDAPS)"         ldapwhoami -x -H ldaps://127.0.0.1 -D "$ADMIN" -w "$ADMIN_PW"
run "Service account bind"       ldapwhoami -x -D "cn=radius,ou=Services,$BASE" -w "$SVC_PW"
run "Base DN query"              ldapsearch -x -D "$ADMIN" -w "$ADMIN_PW" -b "$BASE" -s base "(objectClass=*)"
user_count="$(ldapsearch -x -D "$ADMIN" -w "$ADMIN_PW" -b "ou=People,$BASE" "(uid=*)" dn 2>/dev/null | grep -c '^dn:')"
if [ "$user_count" -ge 2 ]; then
  printf '  [PASS] People entries found (%s)\n' "$user_count"; PASS=$((PASS + 1))
else
  printf '  [FAIL] People entries (expected >=2, got %s)\n' "$user_count"; FAIL=$((FAIL + 1))
fi
grp_count="$(ldapsearch -x -D "$ADMIN" -w "$ADMIN_PW" -b "ou=Groups,$BASE" "(objectClass=groupOfNames)" dn 2>/dev/null | grep -c '^dn:')"
if [ "$grp_count" -ge 2 ]; then
  printf '  [PASS] Group entries found (%s)\n' "$grp_count"; PASS=$((PASS + 1))
else
  printf '  [FAIL] Group entries (expected >=2, got %s)\n' "$grp_count"; FAIL=$((FAIL + 1))
fi

echo
echo "============================================================"
echo " 3. FREERADIUS — LDAP-BACKED AUTHENTICATION"
echo "============================================================"
accept="$(radtest alice "$TEST_PW" 127.0.0.1 1812 "$RADIUS_SECRET" 2>/dev/null | grep -c 'Access-Accept')"
expect_eq "alice (LDAP user) Access-Accept" "1" "$accept"
accept="$(radtest bob "$TEST_PW" 127.0.0.1 1812 "$RADIUS_SECRET" 2>/dev/null | grep -c 'Access-Accept')"
expect_eq "bob (LDAP user) Access-Accept" "1" "$accept"
reject="$(radtest alice WrongPassword 127.0.0.1 1812 "$RADIUS_SECRET" 2>/dev/null | grep -c 'Access-Reject')"
expect_eq "wrong password Access-Reject" "1" "$reject"
reject="$(radtest nouser AnyPass 127.0.0.1 1812 "$RADIUS_SECRET" 2>/dev/null | grep -c 'Access-Reject')"
expect_eq "unknown user Access-Reject" "1" "$reject"

echo
echo "============================================================"
echo " 4. WEB — PHPLDAPADMIN"
echo "============================================================"
code="$(curl -k -s -o /dev/null -w '%{http_code}' https://127.0.0.1/ 2>/dev/null)"
expect_eq "HTTPS 200 on https://127.0.0.1/" "200" "$code"
code="$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1/ 2>/dev/null)"
expect_eq "HTTP redirects to HTTPS (301)" "301" "$code"

echo
echo "============================================================"
echo " 5. FIREWALL"
echo "============================================================"
ufw_state="$(sudo -n ufw status 2>/dev/null | sed -n 's/^Status: //p')"
expect_eq "UFW active" "active" "$ufw_state"

echo
echo "============================================================"
printf " RESULT: %s passed, %s failed\n" "$PASS" "$FAIL"
echo "============================================================"
[ "$FAIL" -eq 0 ]
