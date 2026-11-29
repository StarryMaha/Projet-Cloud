# Phase 10 — Manual Verification Checklist (Full Automated Deployment Test)

**You (the user) execute these tests yourself in WSL.**

**Environment:** WSL Ubuntu terminal, logged in as `hydro`.

**Note:** All commands below work from any directory (full paths used).

---

## Test 1 — Full deployment test script
- **Command:** `bash "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/tests/deployment_test.sh"`
- **Expected:** `RESULT: 15 passed, 0 failed`.
- **Note:** This script temporarily stops all three services, then restores them with one playbook run. Do not use the system for ~1 minute while it runs.
- **Proves:** One-command deployment restores services, is idempotent, and leaves a fully working system.

## Test 2 — One-command deployment from documentation
- **Steps:** Follow the "One-Command Deploy" section in `docs/DEPLOYMENT.md`:
  ```bash
  cd "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/ansible"
  ansible-playbook site.yml
  ```
- **Alternative:** `cd ... && ansible-playbook site.yml` from anywhere.
- **Expected:** `changed=0`, `failed=0` (system already deployed).
- **Proves:** Documented deployment command works exactly as written.

## Test 3 — Graphical confirmation after deployment
- **Steps:** In your browser, open `https://localhost/`, log in with `cn=admin,dc=example,dc=com` and the Vault admin password, and confirm the tree (People, Groups, Services) is intact.
- **Expected:** Login succeeds, entries visible.
- **Proves:** Web UI and directory are healthy after the full deployment cycle.

## Test 4 — Vault contains no plaintext in source
- **Commands:**
  ```bash
  cd "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/ansible"
  grep -rniE "password\s*[:=]\s*['\"][A-Za-z0-9/+]{12,}" roles/ group_vars/all/all.yml 2>/dev/null | grep -v "vault_" || echo "(none - correct)"
  ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt | grep "vault_.*:"
  ```
- **Expected:** First command shows `(none - correct)`; second lists 4 vault keys.
- **Proves:** No hardcoded secrets; all sensitive values encrypted.

---

## Reporting

Report **Test number + PASS/FAIL + output** (or "all passed"). Phase 10 becomes VERIFIED when all 4 tests pass.
