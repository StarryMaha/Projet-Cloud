# Phase 7 — Manual Verification Checklist (Ansible Automation)

**You (the user) execute these tests yourself in WSL.**

**Environment:** WSL Ubuntu terminal, logged in as `hydro`.

---

## Test 1 — Ansible installation
- **Commands:**
  ```bash
  ansible --version | head -3
  dpkg -l ansible | grep '^ii'
  ```
- **Expected:** `ansible [core 2.16.3]`, package `ansible 9.2.0+dfsg-...`.
- **Proves:** Ansible installed and working.

## Test 2 — Playbook syntax valid
- **Command:**
  ```bash
  cd "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/ansible"
  ansible-playbook --syntax-check site.yml
  ```
- **Expected:** `playbook: site.yml` with no errors.

## Test 3 — Full playbook idempotency
- **Command:**
  ```bash
  ansible-playbook site.yml 2>&1 | tail -5
  ```
- **Expected:** `changed=0`, `failed=0` on every line.
- **Proves:** One-command deployment is reproducible and idempotent.

## Test 4 — Common role works standalone
- **Command:** `ansible-playbook site.yml --tags common 2>&1 | tail -5`
- **Expected:** `changed=0`, `failed=0`.
- **Proves:** Phase 1 infrastructure is now automated.

## Test 5 — No deprecation warning
- **Commands:**
  ```bash
  sudo -n ldapsearch -Y EXTERNAL -H ldapi:/// -b cn=config -s base olcPasswordHash 2>/dev/null | grep "olcPasswordHash:" || echo "(none - correct)"
  sudo -n ldapsearch -Y EXTERNAL -H ldapi:/// -b "olcDatabase={-1}frontend,cn=config" -s base olcPasswordHash 2>/dev/null | grep "olcPasswordHash:"
  ```
- **Expected:** First command shows `(none - correct)`; second shows `olcPasswordHash: {SSHA}`.
- **Proves:** Password hash policy moved to non-deprecated frontend database.

## Test 6 — Temporary test user removed
- **Command:** `sudo -n grep -c "radtestuser" /etc/freeradius/3.0/mods-config/files/authorize`
- **Expected:** `0`.
- **Proves:** No plaintext local test user remains.

## Test 7 — Cloud inventory template exists
- **Command:** `ls -l inventory/hosts.cloud.yml.example`
- **Expected:** File exists with cloud VM example config.

## Test 8 — Deployment documentation exists
- **Command:** `ls -l ../docs/DEPLOYMENT.md`
- **Expected:** File exists.

## Test 9 — Smoke test still passes
- **Command:** `bash "../tests/smoke_test_all.sh"`
- **Expected:** `RESULT: 17 passed, 0 failed`.
- **Proves:** All cleanup/automation changes did not break functionality.

---

## Reporting

Report **Test number + PASS/FAIL + output** (or "all passed"). Phase 7 becomes VERIFIED when all 9 tests pass.
