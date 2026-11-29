# Phase 6 — Manual Verification Checklist (OpenLDAP + FreeRADIUS Integration)

**You (the user) must execute these tests yourself.**

**Environment:** WSL Ubuntu terminal, logged in as `hydro`.

**Preparation (run once):**
```bash
cd "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/ansible"
export RADIUS_SECRET="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt | sed -n 's/vault_radius_client_secret: "\(.*\)"/\1/p')"
export LDAP_TEST_PW="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt | sed -n 's/vault_test_user_password: "\(.*\)"/\1/p')"
echo "RADIUS secret length: ${#RADIUS_SECRET} | LDAP test password length: ${#LDAP_TEST_PW}"
```
Expected: both lengths non-zero (RADIUS secret length: 32).

---

### Test 1 — LDAP module enabled and configured
- **Objective:** Confirm the FreeRADIUS LDAP module is enabled and pointed at LDAPS with the service account.
- **Commands:**
  ```bash
  sudo -n ls -l /etc/freeradius/3.0/mods-enabled/ldap
  sudo -n grep -E "server =|identity =|base_dn =|ca_file =|require_cert =" /etc/freeradius/3.0/mods-available/ldap | head -10
  ```
- **Expected:** `ldap -> ../mods-available/ldap`; and the lines show:
  - `server = 'ldaps://127.0.0.1'`
  - `identity = 'cn=radius,ou=Services,dc=example,dc=com'`
  - `base_dn = 'dc=example,dc=com'`
  - `ca_file = /etc/ssl/certs/ldap-ca.crt`
  - `require_cert = 'demand'`
- **Proves:** LDAP module wired to OpenLDAP over TLS with the dedicated service account.
- **Common errors:** symlink missing → re-run `ansible-playbook site.yml --tags freeradius`; wrong base DN → check `group_vars/all/all.yml`.

### Test 2 — FreeRADIUS established an LDAPS connection to OpenLDAP
- **Objective:** Confirm the service account bound successfully over TLS.
- **Important:** These are debug-level messages — they do **not** appear in `/var/log/freeradius/radius.log` at the default log level. You must run FreeRADIUS in debug mode briefly to capture them.
- **Commands:**
  ```bash
  sudo -n systemctl stop freeradius
  sudo -n freeradius -X > /tmp/fr_ldaps_check.log 2>&1 &
  sleep 3
  radtest alice "$LDAP_TEST_PW" 127.0.0.1 1812 "$RADIUS_SECRET"
  sudo -n pkill -f "freeradius -X" || true
  sudo -n systemctl start freeradius
  sudo -n grep -iE "Connecting to ldaps|Bind successful" /tmp/fr_ldaps_check.log | head -8
  ```
- **Expected:** Lines such as `Connecting to ldaps://127.0.0.1:636` followed by `Bind successful`.
- **Proves:** TLS connection from FreeRADIUS to OpenLDAP works and the service account authenticates.
- **Common errors:** no lines → check `sudo -n cat /tmp/fr_ldaps_check.log | head -30`; TLS errors → check CA cert path and `ldapwhoami -x -D "cn=radius,ou=Services,dc=example,dc=com" -W` with the service password.

### Test 3 — LDAP user authenticates via RADIUS (Access-Accept)
- **Objective:** Verify an OpenLDAP account is accepted by RADIUS.
- **Command:**
  ```bash
  radtest alice "$LDAP_TEST_PW" 127.0.0.1 1812 "$RADIUS_SECRET"
  ```
- **Expected:** `Received Access-Accept ...`.
- **Proves:** RADIUS delegates authentication to OpenLDAP for a real directory user.
- **Common errors:** Access-Reject → verify the test password matches alice's LDAP password (`ldapwhoami -x -D uid=alice,ou=People,dc=example,dc=com -w "$LDAP_TEST_PW"`).

### Test 4 — Second LDAP user authenticates (Access-Accept)
- **Objective:** Confirm this is directory-based, not a single hardcoded account.
- **Command:**
  ```bash
  radtest bob "$LDAP_TEST_PW" 127.0.0.1 1812 "$RADIUS_SECRET"
  ```
- **Expected:** `Received Access-Accept ...`.
- **Proves:** Multiple LDAP users authenticate through the same integration.
- **Common errors:** If bob fails but alice works, check bob's password in LDAP.

### Test 5 — Wrong password for LDAP user (Access-Reject)
- **Objective:** Verify incorrect passwords are rejected by the LDAP-backed flow.
- **Command:**
  ```bash
  radtest alice WrongPassword 127.0.0.1 1812 "$RADIUS_SECRET"
  ```
- **Expected:** `Received Access-Reject ...`.
- **Proves:** Password validation is enforced against the LDAP hash.
- **Common errors:** Access-Accept → investigate PAP/`Password-With-Header` handling.

### Test 6 — Nonexistent LDAP user (Access-Reject)
- **Objective:** Verify unknown users are rejected.
- **Command:**
  ```bash
  radtest nouser AnyPass 127.0.0.1 1812 "$RADIUS_SECRET"
  ```
- **Expected:** `Received Access-Reject ...`.
- **Proves:** No catch-all rule accepts unknown accounts.

### Test 7 — Prove alice is NOT a local FreeRADIUS user
- **Objective:** Confirm alice's successful auth came from LDAP, not the local authorize file.
- **Command:** `sudo -n grep -c "^alice " /etc/freeradius/3.0/mods-config/files/authorize`
- **Expected:** `0` (no local entry for alice). Combined with Test 3 succeeding, this proves LDAP is the authentication source.
- **Proves:** Authentication genuinely uses OpenLDAP, not the temporary local test user.
- **Common errors:** A non-zero count would mean a local entry exists and the test is inconclusive.

### Test 8 — Debug log confirms LDAP lookup and hash comparison
- **Objective:** Observe the LDAP search and password comparison for alice.
- **Commands:**
  ```bash
  sudo -n systemctl stop freeradius
  sudo -n freeradius -X > /tmp/fr_debug_manual.log 2>&1 &
  sleep 3
  radtest alice "$LDAP_TEST_PW" 127.0.0.1 1812 "$RADIUS_SECRET"
  sudo -n pkill -f "freeradius -X" || true
  sudo -n systemctl start freeradius
  sudo -n grep -E "Performing search|User object found|control:Password-With-Header|Comparing with|User authenticated successfully" /tmp/fr_debug_manual.log
  ```
- **Expected:** Lines showing:
  - `Performing search in "dc=example,dc=com" with filter "(uid=alice)"`
  - `User object found at DN "uid=alice,ou=People,dc=example,dc=com"`
  - `control:Password-With-Header += '{SSHA}...'`
  - `Comparing with "known-good" SSHA-Password`
  - `User authenticated successfully`
- **Proves:** End-to-end LDAP lookup and SSHA password comparison inside FreeRADIUS.
- **Common errors:** If FreeRADIUS does not restart, run `sudo -n systemctl restart freeradius` and check `systemctl is-active freeradius`.

---

## Known limitation (expected, not a failure)

The FreeRADIUS log may show a warning:
`libldap is using GnuTLS, while FreeRADIUS is using OpenSSL ... There may be random issues with TLS connections.`

This is a known Ubuntu packaging mismatch and is **non-fatal in this lab** — all authentication tests pass. It is documented for a production deployment (where both should be built against the same TLS library). Do not report it as a test failure.

## Reporting

For each test, report: Test number + name, PASS or FAIL, and terminal output.

I will review and confirm. Phase 6 becomes VERIFIED only when all manual tests pass. Do not start Phase 7 until then.
