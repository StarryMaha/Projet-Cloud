# Phase 4 — Manual Verification Checklist (phpLDAPadmin)

**You (the user) must execute these tests yourself.**

**Environment:**
- WSL Ubuntu terminal (for commands).
- Windows browser (Edge/Chrome) for the web UI. phpLDAPadmin is served at `https://localhost/` (WSL2 forwards port 443 to Windows). If `localhost` doesn't resolve, use `https://127.0.0.1/`.

**Preparation (run once in WSL):**
```bash
cd "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/ansible"
export LDAP_ADMIN_PW="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt | sed -n 's/vault_ldap_admin_password: "\(.*\)"/\1/p')"
echo "Admin password length: ${#LDAP_ADMIN_PW}"
```
Keep this password handy — you'll paste it into the web login form.

---

### Test 1 — HTTPS access (browser)
- **Objective:** Confirm phpLDAPadmin is served over HTTPS with the project's certificate.
- **Where:** Windows browser.
- **Action:** Open `https://localhost/` (or `https://127.0.0.1/`).
- **Expected:** Browser warns about a self-signed certificate (because the CA is not in Windows trust store). Accept the risk / proceed. The phpLDAPadmin login page loads showing "My LDAP Server" and a "login" link. Address bar shows a padlock (possibly with a warning).
- **Proves:** Apache SSL vhost works and serves phpLDAPadmin.
- **Common errors:**
  - `ERR_CONNECTION_REFUSED` → Apache not running or port 443 not forwarded; check `systemctl status apache2` and WSL port forwarding.
  - Certificate error that cannot be bypassed → cert missing SAN for localhost; check `openssl x509 -in /etc/ssl/certs/web-server.crt -noout -ext subjectAltName`.

### Test 2 — Login as LDAP administrator
- **Objective:** Authenticate to phpLDAPadmin using the LDAP admin DN.
- **Where:** Windows browser on the phpLDAPadmin page.
- **Action:** Click "login", select server "My LDAP Server". Enter:
  - Login DN: `cn=admin,dc=example,dc=com`
  - Password: (the admin password from Preparation)
  Click "Authenticate" / "Login".
- **Expected:** Page redirects to the main view; the tree shows `dc=example,dc=com` and you are logged in as `cn=admin,dc=example,dc=com` (a "logout" link appears).
- **Proves:** phpLDAPadmin connects to LDAP (over StartTLS on 389) and admin credentials work.
- **Common errors:**
  - `Invalid credentials` / `Could not bind` → wrong password or base DN; verify `config.php` bind_id and `tls=true`.
  - `Can't contact LDAP server` → StartTLS failed; check `tls_cacert` path and CA trust; check Apache/PHP error log `/var/log/apache2/phpldapadmin-error.log`.
  - `TLS: hostname does not match` → SAN missing 127.0.0.1 in LDAP server cert.

### Test 3 — Browse directory tree
- **Objective:** Verify the directory structure is visible and correct.
- **Where:** Windows browser, logged in.
- **Action:** Expand `dc=example,dc=com` in the left tree.
- **Expected:** You see `ou=People` (with alice, bob), `ou=Groups` (administrators, students), `ou=Services` (radius).
- **Proves:** phpLDAPadmin reads the LDAP directory correctly over TLS.
- **Common errors:** Empty tree → base DN mismatch or bind failure; only base entry → ldap_init not applied.

### Test 4 — Create a new user via the UI
- **Objective:** Verify user creation through phpLDAPadmin works and is reflected in OpenLDAP.
- **Where:** Windows browser, logged in.
- **Action:**
  1. Navigate to `ou=People`.
  2. Click "Create a child entry".
  3. Choose template "Default" (or "inetOrgPerson") and fill:
     - RDN: `uid=manualtest`
     - cn: `Manual Test`
     - sn: `Test`
     - userPassword: `ManualPass123!` (or any)
  4. Click "Create Object" then "Commit".
- **Expected:** Success message; new entry `uid=manualtest,ou=People,dc=example,dc=com` appears in the tree.
- **Proves:** Write operations work through the web UI.
- **Common errors:**
  - `LDAP said: Insufficient access` → ACL issue; check olcAccess.
  - `Object class violation` → missing required attributes (sn, cn).

### Test 5 — Verify the new user exists in OpenLDAP (terminal)
- **Objective:** Confirm UI-created changes are reflected in the directory.
- **Where:** WSL Ubuntu terminal.
- **Command:**
  ```bash
  ldapsearch -x -H ldaps://127.0.0.1 -b "uid=manualtest,ou=People,dc=example,dc=com" -D "cn=admin,dc=example,dc=com" -w "$LDAP_ADMIN_PW" -s base dn
  ```
- **Expected:** `dn: uid=manualtest,ou=People,dc=example,dc=com` and `result: 0 Success`.
- **Proves:** UI changes propagate to OpenLDAP.
- **Common errors:** No such object (32) → creation failed in UI; check Apache/PHP logs.

### Test 6 — Delete the test user via the UI
- **Objective:** Verify deletion through phpLDAPadmin works.
- **Where:** Windows browser, logged in.
- **Action:** Click on `uid=manualtest`, then "Delete this entry", confirm.
- **Expected:** Success message; entry disappears from the tree.
- **Verification (terminal):**
  ```bash
  ldapsearch -x -H ldaps://127.0.0.1 -b "uid=manualtest,ou=People,dc=example,dc=com" -D "cn=admin,dc=example,dc=com" -w "$LDAP_ADMIN_PW" -s base dn
  ```
  Expected: `No such object (32)`.
- **Proves:** Delete operations work through the web UI.
- **Common errors:** `Not allowed to delete` → entry has children or ACL restriction.

### Test 7 — Verify access restriction (unauthorized IP)
- **Objective:** Confirm phpLDAPadmin is not exposed beyond authorized networks.
- **Where:** WSL Ubuntu terminal (or Windows browser via external IP).
- **Command (terminal):**
  ```bash
  curl -sS -o /dev/null -w "%{http_code}\n" --max-time 10 https://127.0.0.1/ 2>&1
  ```
- **Expected:** `200` (localhost is allowed).
- **Proves:** Authorized local access works.
- **Note:** The Apache `Require ip` directive restricts to private ranges (127/8, 10/8, 172.16/12, 192.168/16). Connections from public IPs receive `403 Forbidden`. (WSL is NAT'd, so external testing is limited; the rule is verified by inspecting the vhost config.)

### Test 8 — Verify HTTP → HTTPS redirect
- **Objective:** Confirm plain HTTP redirects to HTTPS.
- **Where:** WSL Ubuntu terminal.
- **Command:**
  ```bash
  curl -sS -o /dev/null -w "%{http_code} %{redirect_url}\n" --max-time 10 http://127.0.0.1/ 2>&1
  ```
- **Expected:** `301 https://127.0.0.1/`
- **Proves:** Unencrypted access is redirected to HTTPS.

---

## Reporting

For each test, report: Test number + name, PASS or FAIL, and evidence (screenshot or terminal output).

I will review and confirm. Phase 4 becomes VERIFIED only when all manual tests pass. Do not start Phase 5 until then.