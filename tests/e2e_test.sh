#!/usr/bin/env bash
# Phase 9 — End-to-End Test
# Exercises the full chain: LDAP user creation -> LDAP bind -> RADIUS auth ->
# web data path (phpLDAPadmin/PHP LDAP) -> TLS chain -> security controls -> cleanup.
# A temporary user is created and ALWAYS removed (trap on EXIT).

set -u
cd "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/ansible"

ADMIN_PW="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt 2>/dev/null | sed -n 's/vault_ldap_admin_password: "\(.*\)"/\1/p')"
RADIUS_SECRET="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt 2>/dev/null | sed -n 's/vault_radius_client_secret: "\(.*\)"/\1/p')"
TEST_PW="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt 2>/dev/null | sed -n 's/vault_test_user_password: "\(.*\)"/\1/p')"
export ADMIN_PW

E2E_UID="e2etest"
E2E_DN="uid=${E2E_UID},ou=People,dc=example,dc=com"
LDAP_HOST="ldap://127.0.0.1"
ADMIN_DN="cn=admin,dc=example,dc=com"
CA="/etc/ssl/certs/ldap-ca.crt"

PASS=0
FAIL=0
pass() { echo "  [PASS] $1"; PASS=$((PASS + 1)); }
fail() { echo "  [FAIL] $1"; FAIL=$((FAIL + 1)); }
section() { echo; echo "============================================================"; echo " $1"; echo "============================================================"; }

# ---- Guaranteed cleanup of the temporary user ----
cleanup_user() {
  ldapdelete -x -D "$ADMIN_DN" -w "$ADMIN_PW" -H "$LDAP_HOST" "$E2E_DN" 2>/dev/null || true
}
trap cleanup_user EXIT

section "1. TEMPORARY USER CREATION (LDAP)"
cleanup_user
E2E_HASH="$(slappasswd -h '{SSHA}' -s "$TEST_PW")"
if printf 'dn: %s\nobjectClass: inetOrgPerson\nobjectClass: organizationalPerson\nobjectClass: person\nobjectClass: top\nuid: %s\ncn: E2E Test User\nsn: Test\nmail: e2etest@example.com\nuserPassword: %s\n' \
    "$E2E_DN" "$E2E_UID" "$E2E_HASH" \
    | ldapadd -x -D "$ADMIN_DN" -w "$ADMIN_PW" -H "$LDAP_HOST" >/dev/null 2>&1; then
  pass "Created temporary LDAP user $E2E_UID"
else
  fail "Could not create temporary LDAP user"
fi

section "2. LDAP — direct bind as the new user"
if ldapsearch -x -D "$E2E_DN" -w "$TEST_PW" -H "$LDAP_HOST" -b "$E2E_DN" -s base dn 2>/dev/null | grep -q "^dn: $E2E_DN"; then
  pass "New user can bind to LDAP with its password"
else
  fail "New user LDAP bind failed"
fi

if ldapsearch -x -D "$E2E_DN" -w "WrongPassword" -H "$LDAP_HOST" -b "$E2E_DN" -s base dn 2>&1 | grep -q "Invalid credentials"; then
  pass "Wrong password rejected by LDAP"
else
  fail "Wrong password was NOT rejected by LDAP"
fi

section "3. LDAP — authenticated search finds the new user"
if ldapsearch -x -D "$ADMIN_DN" -w "$ADMIN_PW" -H "$LDAP_HOST" -b "ou=People,dc=example,dc=com" "(uid=$E2E_UID)" dn 2>/dev/null | grep -q "^dn: $E2E_DN"; then
  pass "Admin can find the new user in the directory"
else
  fail "New user not found by admin search"
fi

section "4. RADIUS — live LDAP integration with the new user"
if radtest "$E2E_UID" "$TEST_PW" 127.0.0.1 1812 "$RADIUS_SECRET" 2>&1 | grep -q "Access-Accept"; then
  pass "New LDAP user authenticates via RADIUS (Access-Accept)"
else
  fail "New user RADIUS authentication failed"
fi

if radtest "$E2E_UID" "WrongPassword" 127.0.0.1 1812 "$RADIUS_SECRET" 2>&1 | grep -q "Access-Reject"; then
  pass "Wrong password rejected by RADIUS"
else
  fail "Wrong password was NOT rejected by RADIUS"
fi

section "5. WEB DATA PATH — phpLDAPadmin/PHP LDAP sees the new user"
PHP_RESULT="$(php -r '
  $c = ldap_connect("ldaps://127.0.0.1");
  ldap_set_option($c, LDAP_OPT_PROTOCOL_VERSION, 3);
  ldap_set_option($c, LDAP_OPT_X_TLS_CACERTFILE, "/etc/ssl/certs/ldap-ca.crt");
  if (!@ldap_bind($c, "cn=admin,dc=example,dc=com", getenv("ADMIN_PW"))) { echo "BIND_FAIL"; exit; }
  $r = @ldap_search($c, "dc=example,dc=com", "(uid=e2etest)");
  if ($r === false) { echo "SEARCH_FAIL"; exit; }
  echo ldap_count_entries($c, $r);
' 2>/dev/null)"
if [ "$PHP_RESULT" = "1" ]; then
  pass "PHP LDAP (same path phpLDAPadmin uses) finds the new user over LDAPS"
else
  fail "PHP LDAP query failed (result: $PHP_RESULT)"
fi

section "6. TLS CHAIN — all services trust the same private CA"
if openssl verify -CAfile "$CA" /etc/ssl/certs/ldap-server.crt 2>/dev/null | grep -q ": OK"; then
  pass "LDAP server certificate chains to the private CA"
else
  fail "LDAP server certificate chain verification failed"
fi
if openssl verify -CAfile "$CA" /etc/ssl/certs/web-server.crt 2>/dev/null | grep -q ": OK"; then
  pass "Web server certificate chains to the private CA"
else
  fail "Web server certificate chain verification failed"
fi
if curl -sI --cacert "$CA" https://127.0.0.1/ 2>/dev/null | head -1 | grep -q "200"; then
  pass "HTTPS validates with CA (no -k insecure flag)"
else
  fail "HTTPS did not validate with CA"
fi
if LDAPTLS_CACERT="$CA" ldapsearch -x -D "$ADMIN_DN" -w "$ADMIN_PW" -H ldaps://127.0.0.1 -b "dc=example,dc=com" -s base dn 2>/dev/null | grep -q "^dn: dc=example,dc=com"; then
  pass "LDAPS validates with CA"
else
  fail "LDAPS did not validate with CA"
fi

section "7. SECURITY CONTROLS still active"
if ldapsearch -x -H "$LDAP_HOST" -b "ou=People,dc=example,dc=com" "(uid=alice)" dn 2>&1 | grep -q "No such object"; then
  pass "Anonymous LDAP read remains denied"
else
  fail "Anonymous LDAP read is no longer denied"
fi
if curl -k -sI https://127.0.0.1/ 2>/dev/null | grep -qi "X-Frame-Options: DENY"; then
  pass "Apache security headers still present"
else
  fail "Apache security headers missing"
fi
if sudo -n ufw status 2>/dev/null | grep -q "1812/udp.*127.0.0.0/8"; then
  pass "RADIUS firewall restriction intact (localhost only)"
else
  fail "RADIUS firewall restriction missing"
fi

section "8. CLEANUP — temporary user removed"
cleanup_user
if ldapsearch -x -D "$ADMIN_DN" -w "$ADMIN_PW" -H "$LDAP_HOST" -b "ou=People,dc=example,dc=com" "(uid=$E2E_UID)" dn 2>/dev/null | grep -q "^dn:"; then
  fail "Temporary user was NOT removed"
else
  pass "Temporary user removed cleanly"
fi

echo
echo "============================================================"
echo " RESULT: $PASS passed, $FAIL failed"
echo "============================================================"
[ "$FAIL" -eq 0 ]
