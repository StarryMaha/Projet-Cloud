# Phase 5 — Manual Verification Checklist (FreeRADIUS)

**You (the user) must execute these tests yourself.**

**Environment:** WSL Ubuntu terminal, logged in as `hydro`.

**Preparation (run once):**
```bash
cd "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/ansible"
export RADIUS_SECRET="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt | sed -n 's/vault_radius_client_secret: "\(.*\)"/\1/p')"
echo "RADIUS secret loaded (length: ${#RADIUS_SECRET})"
```
Expected: `RADIUS secret loaded (length: 32)`.

---

### Test 1 — FreeRADIUS service status
- **Objective:** Confirm the daemon is running and enabled.
- **Command:** `sudo -n systemctl status freeradius --no-pager`
- **Expected:** `Active: active (running)`.
- **Proves:** Service operational.
- **Common errors:** inactive → `sudo -n systemctl start freeradius`; check `journalctl -u freeradius`.

### Test 2 — Configuration validation
- **Objective:** Verify the configuration is syntactically valid.
- **Command:** `sudo -n freeradius -C`
- **Expected:** `Configuration appears to be OK.` (or similar, exit 0).
- **Proves:** No config errors.
- **Common errors:** Error message pointing to a file/line → fix and re-run.

### Test 3 — Listening ports
- **Objective:** Confirm FreeRADIUS listens on 1812 (auth) and 1813 (accounting).
- **Command:** `sudo -n ss -lunp | grep -E ':(1812|1813)\b'`
- **Expected:** Lines for `0.0.0.0:1812`, `[::]:1812`, `0.0.0.0:1813`, `[::]:1813` with process `freeradius`.
- **Proves:** Service bound to expected ports.
- **Common errors:** Missing 1813 → accounting disabled in sites; check `sites-enabled/default`.

### Test 4 — Successful authentication (Access-Accept)
- **Objective:** Verify a valid user authenticates successfully.
- **Command:**
  ```bash
  radtest radtestuser RadTestPass123 127.0.0.1 1812 "$RADIUS_SECRET"
  ```
- **Expected:** `Received Access-Accept ...` with `Message-Authenticator`.
- **Proves:** RADIUS authentication works for valid credentials.
- **Common errors:** Access-Reject → user not in authorize file or password mismatch; `radclient: socket: ...` → wrong secret or port.

### Test 5 — Wrong password (Access-Reject)
- **Objective:** Verify incorrect passwords are rejected.
- **Command:**
  ```bash
  radtest radtestuser WrongPassword 127.0.0.1 1812 "$RADIUS_SECRET"
  ```
- **Expected:** `Received Access-Reject ...`.
- **Proves:** Invalid credentials rejected.
- **Common errors:** Access-Accept → password comparison not working (check `Cleartext-Password` in authorize file).

### Test 6 — Nonexistent user (Access-Reject)
- **Objective:** Verify unknown users are rejected.
- **Command:**
  ```bash
  radtest nouser AnyPass 127.0.0.1 1812 "$RADIUS_SECRET"
  ```
- **Expected:** `Received Access-Reject ...`.
- **Proves:** Unknown users rejected.
- **Common errors:** Access-Accept → authorize file has a catch-all rule.

### Test 7 — Wrong shared secret (no valid response)
- **Objective:** Verify an incorrect shared secret is rejected.
- **Command:**
  ```bash
  radtest radtestuser RadTestPass123 127.0.0.1 1812 "WrongSecret"
  ```
- **Expected:** `radclient: no response from server` or `Access-Reject` / timeout (the server ignores packets with bad secrets).
- **Proves:** Shared secret enforcement works.
- **Common errors:** If Access-Accept appears, the secret isn't being validated (check clients.conf).

### Test 8 — Accounting (optional)
- **Objective:** Verify accounting packets are accepted.
- **Command:**
  ```bash
  echo "User-Name=radtestuser,Acct-Status-Type=Start" | radclient 127.0.0.1:1813 acct "$RADIUS_SECRET"
  ```
- **Expected:** `Received Accounting-Response`.
- **Proves:** Accounting works.
- **Common errors:** No response → accounting site not enabled or port wrong.

---

## Reporting

For each test, report: Test number + name, PASS or FAIL, and terminal output.

I will review and confirm. Phase 5 becomes VERIFIED only when all manual tests pass. Do not start Phase 6 until then.