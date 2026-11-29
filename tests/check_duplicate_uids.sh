#!/usr/bin/env bash
# List any uid values that occur more than once in the LDAP directory.
# A unique login name requires exactly one entry per uid.

set -u
BASE="/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management"
cd "$BASE/ansible"
ADMIN_DN="cn=admin,dc=example,dc=com"
ADMIN_PW="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt 2>/dev/null | sed -n 's/vault_ldap_admin_password: "\(.*\)"/\1/p')"

cd "$BASE/app"
LDAP_HOST=localhost LDAP_PORT=636 LDAP_CA_CERT=/etc/ssl/certs/ldap-ca.crt \
  "${VENV:-.venv}/bin/python" -c "
import ldap_client as lc
conn = lc.connect('$ADMIN_DN', '''$ADMIN_PW''')
dups = lc.duplicate_uids(conn)
conn.unbind()
if dups:
    print('DUPLICATE uid values found:')
    for uid in dups:
        print('  -', uid)
    raise SystemExit(1)
print('OK: no duplicate uid values in the directory')
"
