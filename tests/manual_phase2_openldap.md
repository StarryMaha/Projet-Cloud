# Phase 2 — Manual Verification Checklist (OpenLDAP)

**You (the user) must execute these tests yourself. Do not let the agent run them.**

**Environment:** WSL2 Ubuntu terminal (Windows Terminal / PowerShell → `wsl -d Ubuntu`), logged in as `hydro`.

**Preparation (run once):**
```bash
cd "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/ansible"
export LDAP_ADMIN_PW="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt | sed -n 's/vault_ldap_admin_password: "\(.*\)"/\1/p')"
echo "Password loaded (length: ${#LDAP_ADMIN_PW})"
```
Expected: `Password loaded (length: 32)`. If this fails, the vault password file or vault.yml is missing/misplaced.

---

### Test 1 — slapd service status

- **Objective:** Confirm the OpenLDAP daemon is installed, enabled, and running.
- **Where:** WSL Ubuntu terminal.
- **Command:**
  ```bash
  sudo -n systemctl status slapd --no-pager
  ```
- **Expected:** Lines `Loaded: loaded (...)` and `Active: active (running)`. Also `enabled` in the "Loaded" line.
- **Proves:** slapd service is operational and will start on boot.
- **Common errors:**
  - `Unit slapd.service could not be found.` → package not installed; re-run the OpenLDAP role.
  - `inactive (dead)` → `sudo -n systemctl start slapd`, then check `journalctl -u slapd`.
  - `sudo: a password is required` → passwordless sudo not configured (Phase 1 regression).

---

### Test 2 — LDAP root DSE query

- **Objective:** Confirm the directory responds to anonymous queries and advertises the correct base DN.
- **Where:** WSL Ubuntu terminal.
- **Command:**
  ```bash
  ldapsearch -x -H ldap://127.0.0.1 -s base -b "" namingContexts
  ```
- **Expected:** Output contains `namingContexts: dc=example,dc=com` and `result: 0 Success`.
- **Proves:** slapd is listening on 389 and serving the configured suffix.
- **Common errors:**
  - `Can't contact LDAP server (-1)` → slapd not running or not listening on 389; check Test 1 and ports.
  - `No such object (32)` → base DN mismatch; inspect `slapcat -n 0 | grep olcSuffix`.

---

### Test 3 — LDAP administrator authentication

- **Objective:** Verify the configured administrator DN can bind with its password.
- **Where:** WSL Ubuntu terminal (with `LDAP_ADMIN_PW` exported from Preparation).
- **Command:**
  ```bash
  ldapwhoami -x -H ldap://127.0.0.1 -D "cn=admin,dc=example,dc=com" -w "$LDAP_ADMIN_PW"
  ```
- **Expected:** `dn:cn=admin,dc=example,dc=com`
- **Proves:** Admin credentials work and the admin entry exists.
- **Common errors:**
  - `Invalid credentials (49)` → password mismatch; re-check vault value vs. slapd config.
  - `No such object (32)` → admin entry missing; re-run role or inspect `cn=config`/database.

---

### Test 4 — Base DN verification

- **Objective:** Confirm the base entry exists with correct organization attribute.
- **Where:** WSL Ubuntu terminal.
- **Command:**
  ```bash
  ldapsearch -x -H ldap://127.0.0.1 -b "dc=example,dc=com" -D "cn=admin,dc=example,dc=com" -w "$LDAP_ADMIN_PW" -s base
  ```
- **Expected:** Entry `dn: dc=example,dc=com` with `o: Example Organization` and `objectClass: organization`.
- **Proves:** Directory suffix and organization are correctly configured.
- **Common errors:**
  - `No such object (32)` → suffix not created; check debconf domain setting.

---

### Test 5 — StartTLS authentication

- **Objective:** Verify LDAP works over StartTLS (port 389 upgraded to TLS).
- **Where:** WSL Ubuntu terminal.
- **Command:**
  ```bash
  LDAPTLS_CACERT=/etc/ssl/certs/ldap-ca.crt ldapsearch -x -H ldap://127.0.0.1 -ZZ -b "dc=example,dc=com" -D "cn=admin,dc=example,dc=com" -w "$LDAP_ADMIN_PW" -s base
  ```
- **Expected:** `result: 0 Success` and the base entry. No TLS errors.
- **Proves:** StartTLS handshake succeeds and the server certificate is trusted via the CA.
- **Common errors:**
  - `Can't contact LDAP server (-1)` with TLS error → cert/key mismatch or CA not trusted; check `openssl verify`.
  - `TLS: hostname does not match` → SAN missing 127.0.0.1; regenerate cert with correct SANs.
  - `Operations error (1)` on -ZZ → server TLS not configured; check `cn=config` olcTLS* attrs.

---

### Test 6 — LDAPS authentication

- **Objective:** Verify LDAP over implicit TLS (port 636).
- **Where:** WSL Ubuntu terminal.
- **Command:**
  ```bash
  LDAPTLS_CACERT=/etc/ssl/certs/ldap-ca.crt ldapsearch -x -H ldaps://127.0.0.1 -b "dc=example,dc=com" -D "cn=admin,dc=example,dc=com" -w "$LDAP_ADMIN_PW" -s base
  ```
- **Expected:** `result: 0 Success` and the base entry.
- **Proves:** LDAPS listener works and serves authenticated queries.
- **Common errors:**
  - `Can't contact LDAP server (-1)` → slapd not listening on 636; check `/etc/default/slapd` `SLAPD_SERVICES` includes `ldaps:///` and restart.
  - Certificate verification failure → CA not trusted; verify `TLS_CACERT` in `/etc/ldap/ldap.conf`.

---

### Test 7 — TLS certificate verification

- **Objective:** Validate the server certificate chain and SANs.
- **Where:** WSL Ubuntu terminal.
- **Commands:**
  ```bash
  openssl verify -CAfile /etc/ssl/certs/ldap-ca.crt /etc/ssl/certs/ldap-server.crt
  openssl x509 -in /etc/ssl/certs/ldap-server.crt -noout -subject -ext subjectAltName
  ```
- **Expected:**
  - `ldap-server.crt: OK`
  - Subject contains `CN = ldap.example.com`
  - SANs: `DNS:localhost, DNS:ldap.example.com, IP Address:127.0.0.1`
- **Proves:** Certificate is valid, trusted by its CA, and covers the names used for local connections.
- **Common errors:**
  - `unable to get local issuer certificate` → CA not in trust store; re-add to `/usr/local/share/ca-certificates/` and run `update-ca-certificates`.
  - Missing SAN → regenerate cert with the SAN config.

---

### Test 8 — LDAP database inspection

- **Objective:** Inspect the on-disk database and configuration to confirm structure.
- **Where:** WSL Ubuntu terminal (requires sudo).
- **Commands:**
  ```bash
  sudo -n slapcat -n 0 | grep -E 'olcSuffix|olcRootDN|olcDbDirectory' | head
  sudo -n slapcat -n 1 | head -20
  ```
- **Expected:**
  - `olcSuffix: dc=example,dc=com`
  - `olcRootDN: cn=admin,dc=example,dc=com`
  - Second command shows the base entry `dc=example,dc=com`.
- **Proves:** Database is configured with the correct suffix and admin, and data persists on disk.
- **Common errors:**
  - `slapcat: command not found` → install `slapd` (ldap-utils provides slapcat).
  - Permission denied → run with `sudo -n`.

---

### Test 9 — Listening ports verification

- **Objective:** Confirm slapd listens only on expected ports and interfaces.
- **Where:** WSL Ubuntu terminal.
- **Command:**
  ```bash
  sudo -n ss -ltnp | grep slapd
  ```
- **Expected:** Lines showing `0.0.0.0:389`, `[::]:389`, `0.0.0.0:636`, `[::]:636` with process `slapd`.
- **Proves:** Both LDAP and LDAPS are available; no unexpected ports.
- **Common errors:**
  - Only 389, no 636 → LDAPS not enabled; check `/etc/default/slapd` and restart.
  - `ss: command not found` → install `iproute2`.

---

## Reporting results

For each test above, report:
- Test number and name.
- PASS or FAIL.
- The actual terminal output (or a screenshot).

I will review your evidence and tell you whether each test passes or fails. If any fail, we will investigate and correct before proceeding to Phase 3.

**Do not start Phase 3 until all manual tests pass and I confirm Phase 2 is VERIFIED.**