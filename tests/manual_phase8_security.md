# Phase 8 — Manual Verification Checklist (Security Hardening)

**You (the user) execute these tests yourself in WSL.**

**Environment:** WSL Ubuntu terminal, logged in as `hydro`.

**Setup (run once at the top):**
```bash
cd "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/ansible"
ADMIN_PW="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt | sed -n 's/vault_ldap_admin_password: "\(.*\)"/\1/p')"
RADIUS_SECRET="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt | sed -n 's/vault_radius_client_secret: "\(.*\)"/\1/p')"
TEST_PW="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt | sed -n 's/vault_test_user_password: "\(.*\)"/\1/p')"
```

---

## Test 1 — Anonymous LDAP read is DENIED
- **Command:**
  ```bash
  ldapsearch -x -H ldap://127.0.0.1 -b "ou=People,dc=example,dc=com" "(uid=alice)" dn 2>&1 | grep -E "^dn:|result:"
  ```
- **Expected:** `result: 32 No such object` and **no** `dn:` line.
- **Proves:** Anonymous users can no longer read directory entries.

## Test 2 — Authenticated LDAP read still works
- **Command:**
  ```bash
  ldapsearch -x -D "cn=admin,dc=example,dc=com" -w "$ADMIN_PW" -H ldap://127.0.0.1 -b "ou=People,dc=example,dc=com" "(uid=alice)" dn 2>&1 | grep -E "^dn:|result:"
  ```
- **Expected:** `dn: uid=alice,ou=People,dc=example,dc=com` and `result: 0 Success`.
- **Proves:** Hardening did not break legitimate admin access.

## Test 3 — RADIUS authentication still works
- **Command:**
  ```bash
  radtest alice "$TEST_PW" 127.0.0.1 1812 "$RADIUS_SECRET" 2>&1 | grep -E "Access-Accept|Access-Reject"
  ```
- **Expected:** `Received Access-Accept`.
- **Proves:** BlastRADIUS protection (Message-Authenticator requirement) did not break LDAP-backed auth.

## Test 4 — Apache security headers present
- **Command:**
  ```bash
  curl -k -sI https://127.0.0.1/ | grep -iE "X-Frame|X-Content|Referrer|Strict-Transport|^Server:"
  ```
- **Expected:** All four headers plus `Server: Apache` (no version number):
  - `X-Content-Type-Options: nosniff`
  - `X-Frame-Options: DENY`
  - `Referrer-Policy: strict-origin-when-cross-origin`
  - `Strict-Transport-Security: max-age=31536000; includeSubDomains`
- **Proves:** Clickjacking/MIME-sniffing/HSTS protections are active and version info is hidden.

## Test 5 — Config backup files with secrets removed
- **Command:**
  ```bash
  sudo -n ls /etc/freeradius/3.0/clients.conf.bak /etc/freeradius/3.0/mods-config/files/authorize.bak 2>&1
  ```
- **Expected:** `No such file or directory` for both.
- **Proves:** No plaintext backup config files remain.

## Test 6 — FreeRADIUS BlastRADIUS protection active
- **Command:**
  ```bash
  sudo -n grep -A4 "SECURITY HARDENING" /etc/freeradius/3.0/sites-enabled/default
  ```
- **Expected:** Shows `security { require_message_authenticator = yes }`.
- **Proves:** BlastRADIUS mitigation is configured.

## Test 7 — Full playbook idempotency
- **Command:**
  ```bash
  ansible-playbook site.yml 2>&1 | tail -5
  ```
- **Expected:** `changed=0`, `failed=0`.
- **Proves:** Hardening changes are reproducible and non-drifting.

## Test 8 — Smoke test still passes
- **Command:**
  ```bash
  bash "../tests/smoke_test_all.sh" 2>&1 | tail -4
  ```
- **Expected:** `RESULT: 17 passed, 0 failed`.
- **Proves:** Security hardening did not break any existing functionality.

---

## Reporting

Report **Test number + PASS/FAIL + output** (or "all passed"). Phase 8 becomes VERIFIED when all 8 tests pass.
