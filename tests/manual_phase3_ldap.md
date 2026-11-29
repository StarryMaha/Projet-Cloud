# Phase 3 — Manual Verification Checklist (LDAP Directory Structure)

**You (the user) must execute these tests yourself.**

**Environment:** WSL Ubuntu terminal, logged in as `hydro`.

**Preparation (run once):**
```bash
cd "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/ansible"
export LDAP_ADMIN_PW="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt | sed -n 's/vault_ldap_admin_password: "\(.*\)"/\1/p')"
export TEST_PW="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt | sed -n 's/vault_test_user_password: "\(.*\)"/\1/p')"
export SVC_PW="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt | sed -n 's/vault_radius_service_password: "\(.*\)"/\1/p')"
echo "Loaded: admin=${#LDAP_ADMIN_PW} test=${#TEST_PW} svc=${#SVC_PW}"
```
Expected: `Loaded: admin=32 test=... svc=...`

---

### Test 1 — Verify organizational units exist
- **Objective:** Confirm all three OUs are present.
- **Command:**
  ```bash
  ldapsearch -x -H ldaps://127.0.0.1 -b "dc=example,dc=com" -D "cn=admin,dc=example,dc=com" -w "$LDAP_ADMIN_PW" -s one "(objectClass=organizationalUnit)" dn
  ```
- **Expected:** `ou=People`, `ou=Groups`, `ou=Services`.
- **Proves:** Directory structure foundation exists.
- **Common errors:** Missing OU → re-run ldap_init role; Can't contact → slapd down.

### Test 2 — Verify groups and their members
- **Objective:** Confirm groups exist with correct members.
- **Commands:**
  ```bash
  ldapsearch -x -H ldaps://127.0.0.1 -b "cn=administrators,ou=Groups,dc=example,dc=com" -D "cn=admin,dc=example,dc=com" -w "$LDAP_ADMIN_PW" -s base member
  ldapsearch -x -H ldaps://127.0.0.1 -b "cn=students,ou=Groups,dc=example,dc=com" -D "cn=admin,dc=example,dc=com" -w "$LDAP_ADMIN_PW" -s base member
  ```
- **Expected:** administrators has `uid=alice` and `uid=bob`; students has `uid=bob`.
- **Proves:** Group definitions and membership correct.
- **Common errors:** Empty member → ldap_attrs task failed; wrong members → re-run role.

### Test 3 — Verify test users and attributes
- **Objective:** Confirm alice and bob exist with correct attributes.
- **Command:**
  ```bash
  ldapsearch -x -H ldaps://127.0.0.1 -b "uid=alice,ou=People,dc=example,dc=com" -D "cn=admin,dc=example,dc=com" -w "$LDAP_ADMIN_PW" -s base
  ```
- **Expected:** `uid: alice`, `cn: Alice Example`, `sn: Example`, `mail: alice@example.com`, `userPassword: {SSHA}...`.
- **Proves:** User entries valid and passwords hashed.
- **Common errors:** Missing attributes → role task failed; plaintext password → hashing not applied (check olcPasswordHash).

### Test 4 — Verify FreeRADIUS service account
- **Objective:** Confirm service account exists and can bind.
- **Commands:**
  ```bash
  ldapsearch -x -H ldaps://127.0.0.1 -b "cn=radius,ou=Services,dc=example,dc=com" -D "cn=admin,dc=example,dc=com" -w "$LDAP_ADMIN_PW" -s base
  ldapwhoami -x -H ldaps://127.0.0.1 -D "cn=radius,ou=Services,dc=example,dc=com" -w "$SVC_PW"
  ```
- **Expected:** Entry with `cn: radius`, `objectClass: simpleSecurityObject`; ldapwhoami returns `dn:cn=radius,ou=Services,dc=example,dc=com`.
- **Proves:** Service account created and authenticates.
- **Common errors:** Invalid credentials → password mismatch in vault.

### Test 5 — Verify test user authentication (alice)
- **Objective:** Confirm a test user can bind with their password.
- **Command:**
  ```bash
  ldapwhoami -x -H ldaps://127.0.0.1 -D "uid=alice,ou=People,dc=example,dc=com" -w "$TEST_PW"
  ```
- **Expected:** `dn:uid=alice,ou=People,dc=example,dc=com`
- **Proves:** User authentication works against LDAP.
- **Common errors:** Invalid credentials → wrong test password or hashing issue.

### Test 6 — Verify ACL (service account can read People)
- **Objective:** Confirm radius service account has read access to user entries.
- **Command:**
  ```bash
  ldapsearch -x -H ldaps://127.0.0.1 -b "ou=People,dc=example,dc=com" -D "cn=radius,ou=Services,dc=example,dc=com" -w "$SVC_PW" -s one "(uid=alice)" dn
  ```
- **Expected:** `dn: uid=alice,ou=People,dc=example,dc=com`
- **Proves:** RADIUS service account can look up users (needed for Phase 6 integration).
- **Common errors:** No such object / Insufficient access → ACL not applied; check `olcAccess` on `{1}mdb`.

### Test 7 — Verify password hashing
- **Objective:** Confirm userPassword is stored hashed, not plaintext.
- **Command:**
  ```bash
  ldapsearch -x -H ldaps://127.0.0.1 -b "uid=alice,ou=People,dc=example,dc=com" -D "cn=admin,dc=example,dc=com" -w "$LDAP_ADMIN_PW" -s base userPassword
  ```
- **Expected:** `userPassword: {SSHA}...` (hashed, not the plaintext password).
- **Proves:** Passwords stored securely.
- **Common errors:** Plaintext password shown → olcPasswordHash not set; re-check cn=config.

### Test 8 — Verify Ansible idempotency
- **Objective:** Confirm re-running ldap_init introduces no changes.
- **Command:**
  ```bash
  cd "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/ansible"
  ansible-playbook site.yml --tags ldap_init
  ```
- **Expected:** `changed=0`, `failed=0`.
- **Proves:** Reproducible, idempotent deployment.
- **Common errors:** changed > 0 → task not idempotent; inspect which task changed.

---

## Reporting

For each test, report: Test number + name, PASS or FAIL, and actual output.

I will review and confirm. Phase 3 becomes VERIFIED only when all manual tests pass.