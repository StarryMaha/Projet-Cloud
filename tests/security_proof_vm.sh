#!/usr/bin/env bash
# LOCAL PROOF SCRIPT — run inside the Ubuntu VM.
# Prints evidence of the security implementations. No passwords are printed.
set -uo pipefail

BASE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$BASE/ansible"

ADMIN_PW="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt \
  | sed -n 's/vault_ldap_admin_password: "\(.*\)"/\1/p')"
TEST_PW="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt \
  | sed -n 's/vault_test_user_password: "\(.*\)"/\1/p')"
RADIUS_SECRET="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt \
  | sed -n 's/vault_radius_client_secret: "\(.*\)"/\1/p')"

PASS=0
FAIL=0
ok()   { echo "  [PASS] $1"; PASS=$((PASS+1)); }
bad()  { echo "  [FAIL] $1"; FAIL=$((FAIL+1)); }
sec()  { echo; echo "============================================================"; echo " $1"; echo "============================================================"; }

sec "1. Firewall (UFW)"
sudo ufw status | grep -E 'Status:|22/tcp|30080|636/tcp|1812/udp' | head -8
sudo ufw status | grep -q 'Status: active' && ok "UFW is active" || bad "UFW is not active"

sec "2. LDAP anonymous read is DENIED"
ANON="$(ldapsearch -x -H ldap://127.0.0.1 -b 'ou=People,dc=example,dc=com' '(uid=alice)' dn 2>&1)"
echo "$ANON" | grep -E '^dn:|result:' | head -3
echo "$ANON" | grep -q '^dn: uid=alice' && bad "anonymous read still allowed" || ok "anonymous cannot read entries"

sec "3. LDAP authenticated read still works"
AUTH="$(ldapsearch -x -D 'cn=admin,dc=example,dc=com' -w "$ADMIN_PW" -H ldap://127.0.0.1 -b 'ou=People,dc=example,dc=com' '(uid=alice)' dn 2>&1)"
echo "$AUTH" | grep -E '^dn:|result:' | head -3
echo "$AUTH" | grep -q '^dn: uid=alice' && ok "admin bind can read" || bad "admin bind failed"

sec "4. LDAPS is enabled (port 636)"
ss -lnt 2>/dev/null | grep -q ':636' && ok "LDAPS listening on 636" || bad "LDAPS not listening"
ldapsearch -LLL -Y EXTERNAL -H ldapi:/// -b cn=config -s base \
  olcTLSCACertificateFile olcTLSCertificateFile olcTLSCertificateKeyFile 2>/dev/null | sed 's/^/    /'

sec "5. Passwords are hashed in LDAP ({SSHA})"
HASH="$(ldapsearch -x -D 'cn=admin,dc=example,dc=com' -w "$ADMIN_PW" -H ldap://127.0.0.1 -b 'ou=People,dc=example,dc=com' '(uid=alice)' userPassword 2>/dev/null | grep '^userPassword:' | head -1)"
RAW="$(printf '%s' "$HASH" | sed 's/^userPassword:: //; s/^userPassword: //')"
if printf '%s' "$HASH" | grep -q '::'; then
  DECODED="$(printf '%s' "$RAW" | base64 -d 2>/dev/null)"
else
  DECODED="$RAW"
fi
SCHEME="$(sudo ldapsearch -LLL -Y EXTERNAL -H ldapi:/// -b cn=config 2>/dev/null | grep -m1 '^olcPasswordHash: {SSHA}')"
echo "    config: ${SCHEME:-not found}"
echo "    stored: ${DECODED:0:24}..."
printf '%s' "$DECODED" | grep -q '^{SSHA}' && [ "$DECODED" != "$TEST_PW" ] \
  && ok "password hashed with SSHA (not plaintext)" || bad "password not hashed"

sec "6. Apache security headers"
curl -skI https://127.0.0.1/ | grep -iE '^(Server|X-Content-Type-Options|X-Frame-Options|Referrer-Policy|Strict-Transport-Security):' | sed 's/^/    /'
HEADERS="$(curl -skI https://127.0.0.1/ | grep -iE '^(X-Content-Type-Options|X-Frame-Options|Referrer-Policy|Strict-Transport-Security):' | wc -l)"
[ "$HEADERS" -ge 4 ] && ok "4 security headers present" || bad "security headers missing"
curl -skI https://127.0.0.1/ | grep -qi '^Server: Apache' && ! curl -skI https://127.0.0.1/ | grep -qi 'Apache/' \
  && ok "Apache version hidden" || bad "Apache version still visible"

sec "7. FreeRADIUS BlastRADIUS mitigation"
sudo grep -A3 'SECURITY HARDENING' /etc/freeradius/3.0/sites-enabled/default | sed 's/^/    /'
sudo grep -q 'require_message_authenticator = yes' /etc/freeradius/3.0/sites-enabled/default \
  && ok "Message-Authenticator required" || bad "BlastRADIUS mitigation missing"

sec "8. RADIUS still authenticates against LDAP"
radtest alice "$TEST_PW" 127.0.0.1 1812 "$RADIUS_SECRET" 2>&1 | grep -E 'Access-Accept|Access-Reject' | sed 's/^/    /'
radtest alice "$TEST_PW" 127.0.0.1 1812 "$RADIUS_SECRET" 2>&1 | grep -q 'Access-Accept' \
  && ok "valid user accepted" || bad "valid user rejected"
WRONG="$(radtest alice wrongpassword 127.0.0.1 1812 "$RADIUS_SECRET" 2>&1)"
echo "$WRONG" | grep -E 'Access-Accept|Access-Reject' | sed 's/^/    /'
echo "$WRONG" | grep -q 'Access-Reject' \
  && ok "wrong password rejected" || bad "wrong password accepted"

sec "9. Plaintext config backups removed"
if sudo -n ls /etc/freeradius/3.0/clients.conf.bak /etc/freeradius/3.0/mods-config/files/authorize.bak 2>/dev/null | grep -q .; then
  bad "backup config files still exist"
else
  ok "no plaintext backup configs"
fi

sec "10. Secrets are not committed to git"
TRACKED="$(git -C "$BASE" ls-files | grep -E '(^|/)\.vault_pass\.txt$|vault\.yml$|\.env$' || true)"
if [ -z "$TRACKED" ]; then
  ok "no secret files tracked by git"
else
  echo "$TRACKED"
  bad "secret files are tracked"
fi

sec "11. App re-binds to LDAP as the logged-in user"
grep -n 'Connection(server, user=user_dn, password=password, auto_bind=True)' "$BASE/app/ldap_client.py" | sed 's/^/    /'
grep -q 'Connection(server, user=user_dn, password=password, auto_bind=True)' "$BASE/app/ldap_client.py" \
  && ok "every request uses the user's LDAP identity" || bad "app uses a shared bind"

echo
echo "============================================================"
echo " SECURITY PROOF: $PASS passed, $FAIL failed"
echo "============================================================"
[ "$FAIL" -eq 0 ]
