# Phase 9 — Manual Verification Checklist (End-to-End Testing)

**You (the user) execute these tests yourself in WSL / your browser.**

**Environment:** WSL Ubuntu terminal + Windows browser.

**Setup (run once):**
```bash
cd "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/ansible"
RADIUS_SECRET="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt | sed -n 's/vault_radius_client_secret: "\(.*\)"/\1/p')"
TEST_PW="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt | sed -n 's/vault_test_user_password: "\(.*\)"/\1/p')"
```

---

## Test 1 — Full automated E2E script
- **Command:** `bash "../tests/e2e_test.sh"`
- **Expected:** `RESULT: 15 passed, 0 failed`.
- **Proves:** Temporary user creation → LDAP bind → RADIUS auth → web data path → TLS chain → security controls → cleanup, all in one run.

## Test 2 — Graphical: phpLDAPadmin login and tree browse
- **Steps:**
  1. Open `https://localhost/` in your browser (click through the self-signed cert warning).
  2. Log in with DN `cn=admin,dc=example,dc=com` and the admin password from Vault.
  3. Expand the tree: confirm `ou=People` (alice, bob), `ou=Groups` (administrators, students), `ou=Services` (cn=radius).
- **Expected:** All entries visible; login succeeds.
- **Proves:** Web UI reflects the live directory end-to-end.

## Test 3 — Graphical: TLS certificate inspection
- **Steps:** In the browser, click the padlock / view certificate details for `https://localhost/`.
- **Expected:** Issuer = `Centralized User Management CA`; SANs include `localhost`, `ldap.example.com`, `127.0.0.1`.
- **Proves:** Web TLS uses the same private CA as LDAP/LDAPS, visually confirmed.

## Test 4 — Cross-check: UI data matches RADIUS authentication
- **Steps:**
  1. In phpLDAPadmin, open `uid=alice,ou=People,dc=example,dc=com` and view the `userPassword` attribute (shows `{SSHA}...`).
  2. From WSL, run:
     ```bash
     radtest alice "$TEST_PW" 127.0.0.1 1812 "$RADIUS_SECRET" 2>&1 | grep -E "Access-Accept|Access-Reject"
     ```
- **Expected:** UI shows the hashed password; CLI returns `Access-Accept`.
- **Proves:** The account visible in the graphical UI is the same account authenticating through RADIUS via LDAPS.

## Test 5 — Smoke test regression
- **Command:** `bash "../tests/smoke_test_all.sh" 2>&1 | tail -4`
- **Expected:** `RESULT: 17 passed, 0 failed`.

## Test 6 — Full playbook idempotency
- **Command:** `ansible-playbook site.yml 2>&1 | tail -3`
- **Expected:** `changed=0`, `failed=0`.

---

## Reporting

Report **Test number + PASS/FAIL + output** (or "all passed"). Phase 9 becomes VERIFIED when all 6 tests pass.
