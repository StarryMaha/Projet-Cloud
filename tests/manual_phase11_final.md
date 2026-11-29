# Phase 11 — Manual Verification Checklist (Documentation and Final Demonstration)

**You (the user) execute these tests yourself in WSL / your browser.**

---

## Test 1 — Final demonstration script
- **Command:** `bash "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/tests/final_demo.sh"`
- **Expected:** `ALL SUITES PASSED — system fully verified.` with three PASS lines (smoke, E2E, deployment).
- **Proves:** The complete system passes all verification suites in one run.

## Test 2 — Documentation complete and consistent
- **Commands:**
  ```bash
  cd "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management"
  ls -l README.md docs/ARCHITECTURE.md docs/DEPLOYMENT.md docs/PROJECT_STATUS.md docs/IMPLEMENTATION_LOG.md docs/FINAL_REPORT.md
  grep -c "VERIFIED" docs/PROJECT_STATUS.md
  ```
- **Expected:** All 6 files exist; `grep` returns at least 11 (all VERIFIED phases; Phase 11 will be VERIFIED after this checklist).
- **Proves:** Final documentation package is present and phase tracker is consistent.

## Test 3 — Final graphical walkthrough
- **Steps:**
  1. Open `https://localhost/` in your browser (accept cert warning).
  2. Log in with `cn=admin,dc=example,dc=com` and the Vault admin password.
  3. Expand `dc=example,dc=com` → confirm `ou=People` (alice, bob), `ou=Groups`, `ou=Services`.
  4. From WSL, confirm RADIUS auth still works:
     ```bash
     cd "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/ansible"
     RADIUS_SECRET="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt | sed -n 's/vault_radius_client_secret: "\(.*\)"/\1/p')"
     TEST_PW="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt | sed -n 's/vault_test_user_password: "\(.*\)"/\1/p')"
     radtest alice "$TEST_PW" 127.0.0.1 1812 "$RADIUS_SECRET" 2>&1 | grep -E "Access-Accept|Access-Reject"
     ```
- **Expected:** Tree visible in UI; `Access-Accept` from RADIUS.
- **Proves:** Final graphical + CLI demonstration of the whole system working together.

## Test 4 — Final playbook idempotency
- **Command:**
  ```bash
  cd "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/ansible"
  ansible-playbook site.yml 2>&1 | tail -3
  ```
- **Expected:** `changed=0`, `failed=0`.

---

## Reporting

Report **Test number + PASS/FAIL + output** (or "all passed"). Phase 11 becomes VERIFIED when all 4 tests pass.
