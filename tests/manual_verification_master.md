# Master Manual Verification — Phases 0–6

**You (the user) execute these tests yourself in WSL.** This is the final manual confirmation before Phase 7.

**Current status:** All phases 0–6 are VERIFIED. This guide is a consolidated re-check.

**Environment:** WSL Ubuntu terminal, logged in as `hydro`.

---

## Preparation (run once per terminal session)

```bash
cd "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/ansible"
export RADIUS_SECRET="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt | sed -n 's/vault_radius_client_secret: "\(.*\)"/\1/p')"
export LDAP_TEST_PW="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt | sed -n 's/vault_test_user_password: "\(.*\)"/\1/p')"
export ADMIN_PW="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt | sed -n 's/vault_ldap_admin_password: "\(.*\)"/\1/p')"
export SVC_PW="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt | sed -n 's/vault_radius_service_password: "\(.*\)"/\1/p')"
echo "Secrets loaded: RADIUS=${#RADIUS_SECRET} LDAP=${#LDAP_TEST_PW} ADMIN=${#ADMIN_PW} SVC=${#SVC_PW}"
```
Expected: all lengths non-zero (RADIUS=32, LDAP=24).

---

## Section A — Services & Firewall

### A1. All three services active
- **Command:** `sudo -n systemctl is-active slapd apache2 freeradius`
- **Expected:** `active` printed three times.
- **Common errors:** inactive → `sudo -n systemctl start <service>`.

### A2. UFW active with restricted rules
- **Command:** `sudo -n ufw status | head -25`
- **Expected:** `Status: active`; LDAP 389/636, web 80/443 restricted to private ranges; RADIUS 1812/1813 to `127.0.0.0/8` only.
- **Proves:** No public exposure of services.

---

## Section B — OpenLDAP (Phases 2–3)

### B1. Admin bind (simple)
- **Command:** `ldapwhoami -x -D "cn=admin,dc=example,dc=com" -w "$ADMIN_PW"`
- **Expected:** `dn:cn=admin,dc=example,dc=com`.

### B2. StartTLS bind
- **Command:** `ldapwhoami -x -ZZ -H ldap://127.0.0.1 -D "cn=admin,dc=example,dc=com" -w "$ADMIN_PW"`
- **Expected:** `dn:cn=admin,dc=example,dc=com`.
- **Note:** Use explicit `-H ldap://127.0.0.1` — the default `localhost` resolution fails after WSL restart (IPv6). This is documented.

### B3. LDAPS bind
- **Command:** `ldapwhoami -x -H ldaps://127.0.0.1 -D "cn=admin,dc=example,dc=com" -w "$ADMIN_PW"`
- **Expected:** `dn:cn=admin,dc=example,dc=com`.

### B4. Service account bind
- **Command:** `ldapwhoami -x -D "cn=radius,ou=Services,dc=example,dc=com" -w "$SVC_PW"`
- **Expected:** `dn:cn=radius,ou=Services,dc=example,dc=com`.

### B5. Directory tree, users, groups, password hashing
- **Commands:**
  ```bash
  ldapsearch -x -D "cn=admin,dc=example,dc=com" -w "$ADMIN_PW" -b "dc=example,dc=com" "(objectClass=organizationalUnit)" dn
  ldapsearch -x -D "cn=admin,dc=example,dc=com" -w "$ADMIN_PW" -b "ou=People,dc=example,dc=com" "(uid=*)" dn uid
  ldapsearch -x -D "cn=admin,dc=example,dc=com" -w "$ADMIN_PW" -b "ou=Groups,dc=example,dc=com" "(objectClass=groupOfNames)" dn
  ```
- **Expected:** OUs `People`, `Groups`, `Services`; users `alice`, `bob`; groups `administrators`, `students`.
- **Password hashing check:**
  ```bash
  sudo -n slapcat -b "dc=example,dc=com" 2>/dev/null | grep -E "^(dn: uid=|userPassword)" | head -6
  sudo -n slapcat -b "dc=example,dc=com" 2>/dev/null | grep "userPassword:: e1NTSEF9" | wc -l
  ```
  Expected: `userPassword:: e1NTSEF9...` lines (base64 for `{SSHA}` — slapcat encodes LDIF values in base64), and the count should be 3 (alice, bob, radius). To see the decoded form: `echo "e1NTSEF9enJnVUVocEw2L3JLeWl4Y1BSZW5SVG5RcUo3dllpR0I=" | base64 -d` → `{SSHA}zrgUEhpL6/rKyixcPRenRTnQqJ7vYiGB`.
  - **Note:** the `olcPasswordHash ... deprecated` line printed by slapcat goes to stderr and is unrelated to the hash values — ignore it.

---

## Section C — phpLDAPadmin (Phase 4)

### C1. HTTPS web UI
- **Action:** Open `https://localhost/` in your browser (accept the self-signed certificate warning).
- **Expected:** phpLDAPadmin login page appears.
- **Login:** DN = `cn=admin,dc=example,dc=com`, Password = admin password.
- **Expected after login:** Tree shows `dc=example,dc=com` with the three OUs.

### C2. HTTP → HTTPS redirect
- **Command:** `curl -s -o /dev/null -w "%{http_code}\n" http://127.0.0.1/`
- **Expected:** `301`.

---

## Section D — FreeRADIUS LDAP Integration (Phases 5–6)

### D1. alice authenticates via LDAP (Access-Accept)
- **Command:** `radtest alice "$LDAP_TEST_PW" 127.0.0.1 1812 "$RADIUS_SECRET"`
- **Expected:** `Received Access-Accept`.

### D2. bob authenticates via LDAP (Access-Accept)
- **Command:** `radtest bob "$LDAP_TEST_PW" 127.0.0.1 1812 "$RADIUS_SECRET"`
- **Expected:** `Received Access-Accept`.

### D3. Wrong password rejected
- **Command:** `radtest alice WrongPassword 127.0.0.1 1812 "$RADIUS_SECRET"`
- **Expected:** `Received Access-Reject`.

### D4. Unknown user rejected
- **Command:** `radtest nouser AnyPass 127.0.0.1 1812 "$RADIUS_SECRET"`
- **Expected:** `Received Access-Reject`.

### D5. Prove auth comes from LDAP, not local file
- **Command:** `sudo -n grep -c "^alice " /etc/freeradius/3.0/mods-config/files/authorize`
- **Expected:** `0` (no local alice entry — combined with D1 passing, proves LDAP is the source).

### D6. LDAPS connection confirmed (debug mode)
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
- **Expected:** Lines showing `Connecting to ldaps://127.0.0.1:636` and `Bind successful`.

---

## Section E — Ansible Automation

### E1. Full playbook idempotency
- **Command:**
  ```bash
  cd "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/ansible"
  ansible-playbook site.yml 2>&1 | tail -5
  ```
- **Expected:** `changed=0` on every line (after the one-time fix that moved cert intermediates from `/tmp` to `/etc/ssl/`).
- **Proves:** Reproducible, idempotent automation.

### E2. No plaintext secrets in source
- **Command:** `grep -r "RadTestPass123\|Cleartext-Password.*YaN\|vault_radius_service_password:" group_vars/all/all.yml 2>/dev/null || echo "No plaintext secrets found"`
- **Expected:** `No plaintext secrets found`.

---

## Quick automated check (optional)

If you want a fast single-command check:
```bash
bash "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/tests/smoke_test_all.sh"
```
Expected: `RESULT: 17 passed, 0 failed`.

---

## Reporting

For each test, report: **Test ID + PASS/FAIL + terminal output** (or just say "all passed" if everything is green). I will review and confirm, then we proceed to Phase 7.
