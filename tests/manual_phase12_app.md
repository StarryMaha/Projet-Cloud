# Phase 12 — Manual Verification Checklist (LDAP Manager App)

**You (the user) execute these tests yourself.**

---

## Test 1 — Automated local app test
- **Command:** `bash "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/tests/test_app_local.sh"`
- **Expected:** `RESULT: 66 passed, 0 failed`.
- **Note:** This script automatically stops any app you started manually on port 5000.
- **Proves:** Login/sessions, uid-only uniqueness, duplicate detection, reads, search/detail, audit/CSV, create/reset/delete, group management, role gating, logout.

## Test 2 — Login page and dashboard
- **Steps:**
  1. Start the app (from `app/`): `LDAP_HOST=localhost .venv/bin/python app.py`
  2. Open **http://127.0.0.1:5000/** in your browser.
  3. You should see a **login page** (no browser Basic Auth prompt). Log in with:
     - Username: `admin`
     - Password: the LDAP admin password from Vault.
  4. Confirm the dashboard shows **2 users**, **2 groups**, LDAP status **OK**, two charts, and recent activity with your LOGIN.
  5. Click **Users** → alice and bob are listed. Click **Groups** → administrators and students.
- **Expected:** All pages load correctly; header shows `Logged as: admin` (not the full DN). Full DNs are no longer accepted as usernames — only uids (plus the `admin` special case).
- **Proves:** Session-based login and dashboard render correctly.

## Test 3 — Search and detail pages
- **Steps:**
  1. Use the search bar in the navbar: type `alice` → **Search**.
  2. Click the `alice` result → user detail page showing her groups.
  3. Click one of her groups → group detail page listing members.
  4. Go to **Groups** → click `administrators` → see alice and bob.
- **Expected:** Every link resolves; user↔group navigation works.
- **Proves:** Directory relationships are correctly fetched from LDAP.

## Test 4 — Create, reset password, delete
- **Steps:**
  1. Click **+ New user**. Fill uid=`webtest`, cn=`Web Test`, sn=`Test`, mail=`webtest@example.com`, password=`WebTest123`. Create.
  2. On the Users page, click the **Reset pw** *button* for `webtest`. Set the new password to `NewPass123` and confirm.
  3. Verify the new password works in LDAP:
     ```bash
     cd "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/ansible"
     ldapwhoami -x -D "uid=webtest,ou=People,dc=example,dc=com" -w "NewPass123" -H ldap://127.0.0.1
     ```
  4. Back in the app, click **Delete** on `webtest` → confirm → user disappears.
- **Expected:** User created, password reset works, user removed.
- **Proves:** Write operations and password management reach the real LDAP directory.

## Test 5 — Audit log, CSV, dark mode, logout
- **Steps:**
  1. Click **Audit log** → your LOGIN, CREATE_USER, RESET_PASSWORD, DELETE_USER entries are listed.
  2. Click **Export CSV** → a `ldap-users.csv` file downloads; open it and confirm alice/bob rows.
  3. Click **Import CSV**, upload a CSV with header `uid,cn,sn,mail,password` and one row (e.g. `csvtest,CSV Test,Test,csvtest@example.com,CsvPass123`) → results table shows success.
  4. Click the **🌙 Dark / ☀️ Light** button in the header → theme changes. Refresh the page → theme persists.
  5. Click **Health** → raw JSON `{"status":"ok",...}` (correct — API endpoint for Kubernetes).
  6. Click **Logout** → you return to the login page; pressing Back and refreshing redirects to login.
- **Expected:** All of the above.
- **Proves:** Audit, CSV, theme persistence, health API, and real logout all work.

## Test 6 — Regular user has no admin panel
- **Steps:**
  1. Log out, then log in as `alice` with alice's password (from Vault key `vault_test_user_password`).
  2. On the dashboard/users pages, check the navbar and buttons.
  3. In the browser address bar, manually open `http://127.0.0.1:5000/audit`, `/users/new`, `/users/import`, and `/users/bob/reset-password`.
- **Expected:**
  - No **Audit log**, **+ New user**, **Import CSV**, **Reset pw**, or **Delete** links/buttons are visible.
  - No **administrator** badge next to `Logged as: alice`.
  - The four admin URLs each show **403 Forbidden**.
  - CSV **Export** still works (read-only).
- **Proves:** Admin UI and routes are gated; LDAP ACLs remain the underlying enforcement.

## Test 7 — Unique login identifier (uid only)
- **Steps:**
  1. Log out. Log in as `  ALICE  ` (uppercase + spaces) with alice's password → should work (normalized).
  2. Log out. Try logging in with `uid=alice,ou=People,dc=example,dc=com` as username → should fail with generic `Invalid username or password`.
  3. As admin, create a user with uid `CaseTest` (mixed case) → the stored uid must be `casetest`.
  4. Try creating `casetest` again → flash `Username already taken`; no second LDAP entry.
  5. Run:
     ```bash
     bash "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/tests/check_duplicate_uids.sh"
     ```
- **Expected:** Steps 1–4 as described; script prints `OK: no duplicate uid values in the directory`.
- **Proves:** uid is the unique login identifier; duplicates are rejected and detectable.

## Test 8 — Group management
- **Steps:**
  1. As admin, click **+ New group**. Name it `webgroup`, description `Web team`, select `alice` as initial member. Create.
  2. On the group detail page, use **Add member** to add `bob`.
  3. Click **Remove** on `bob` → bob disappears from the member table.
  4. Delete the test group from LDAP when done (or leave it and tell me — I'll clean it up).
- **Expected:** Group created, member added, member removed; audit log shows CREATE_GROUP / ADD_GROUP_MEMBER / REMOVE_GROUP_MEMBER.
- **Proves:** Admin can manage group membership through the app.

## Test 9 — Existing infrastructure untouched
- **Commands:**
  ```bash
  cd "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/ansible"
  bash "../tests/smoke_test_all.sh" 2>&1 | tail -4
  ansible-playbook site.yml 2>&1 | tail -3
  ```
- **Expected:** `17 passed, 0 failed` and `changed=0`, `failed=0`.
- **Proves:** Adding the app did not break or modify LDAP/RADIUS.

---

## Reporting

Report **Test number + PASS/FAIL + output** (or "all passed"). Phase 12 becomes VERIFIED when all 9 tests pass.
