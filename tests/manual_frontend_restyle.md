# Manual verification — LDAP Manager frontend restyle

Purpose: confirm the restyled UI keeps every feature reachable and looks correct in both themes.
Do this from the Windows browser against the running Flask app. Automated checks already passed (76/76); these are the human visual/UX checks.

## Preparation

1. Start the app (WSL terminal):

   ```bash
   cd "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/app"
   LDAP_HOST=localhost LDAP_PORT=636 LDAP_CA_CERT=/etc/ssl/certs/ldap-ca.crt \
     .venv/bin/python app.py
   ```

2. Open `http://127.0.0.1:5000/login`.
3. Sign in as `admin` with the password from Ansible Vault (`vault_ldap_admin_password`).
   - Use `alice` + `vault_test_user_password` for test 7 (regular user).

Record each result as PASS or FAIL.

---

## 1. Login page

- [ ] Page is a centered white card on a light gray background with brand name on top.
- [ ] Username and password fields are pill-shaped; "Sign in" is a full-width navy pill button.
- [ ] A wrong password shows a soft red alert with an icon and a working dismiss (×) button.
- [ ] Correct admin login redirects to the dashboard.

## 2. Header / navigation (all pages)

- [ ] Header is navy with white text, single row: brand on left, then Dashboard / Users / Groups / Audit log / Health.
- [ ] The active page's nav link is visibly highlighted.
- [ ] Global search pill is in the header; typing `alice` and pressing Enter opens `/search?q=alice` and shows alice.
- [ ] Sun/moon icon button toggles theme; role badge shows `administrator` next to "Logged as: admin".
- [ ] "Actions" dropdown opens and contains Export CSV, + New user, + New group, Import CSV. All links open the correct pages.
- [ ] "Logout" ghost button has an icon and ends the session.
- [ ] Narrow the browser window (< 760px): the nav collapses to a menu button and opens when clicked. Toolbars wrap; tables scroll horizontally.

## 3. Dashboard

- [ ] Large centered title and muted one-line subtitle.
- [ ] Three stat cards in a row: Users in LDAP, Groups in LDAP, LDAP connection (green dot + `OK`). Cards have hairline borders, icon circles and big numbers.
- [ ] The "LDAP reachable (base: dc=example,dc=com)" line appears as a small muted info pill.
- [ ] Two chart cards in a row below, both navy bars with rounded tops, light gridlines and muted axis labels. Charts resize when the window narrows and stack on mobile.
- [ ] Recent users and (admin only) Recent activity tables render with navy headers and zebra rows. "View full audit log →" works.

## 4. Users page

- [ ] Centered title "Users" and subtitle; toolbar is a light-gray rounded bar.
- [ ] Toolbar has pill search, date filter, Export, Import CSV and Add User buttons. All open the correct existing routes.
- [ ] Table columns: checkbox (select all), Full Name with initials avatar, Email, Username (uid) badge, Created date, Actions. No Groups/Role columns (intentionally omitted — backend has no such fields).
- [ ] Header is navy with white text and sort arrows; click a sortable header and rows reorder.
- [ ] Rows alternate white / light blue, roughly 64–68px tall, with thin separators and no vertical borders.
- [ ] Select-all toggles every visible row checkbox.
- [ ] Actions show a slate key icon (reset password → opens the reset form) and a red trash icon (delete → browser confirm dialog, then deletes).
- [ ] Footer shows "Rows per page" select, real "of N rows" count, and « ‹ 1 … N › » pagination. Active page is filled navy; First/Previous are disabled on page 1.
- [ ] Searching and changing the date filter update the visible rows and the row count.

## 5. Groups page

- [ ] Toolbar has search and New group button.
- [ ] Table columns: Group name (icon avatar), Description, Members count badge, Actions.
- [ ] Actions contain view (members), edit (pencil) and delete (trash, with confirm).
- [ ] Edit group opens a centered card where the description can be changed and saved.
- [ ] Delete group removes the group after confirmation (create a throwaway group first — do not delete `administrators`).
- [ ] Footer pagination works.

## 6. Group detail page

- [ ] Details card shows DN, Description and Members count.
- [ ] Members table has avatar + uid + DN and a remove action (with confirm).
- [ ] "Add a member" form is a centered card with a pill dropdown and navy button; adding a user works.
- [ ] "Back to groups" works.

## 7. Audit log

- [ ] Toolbar has search and date filter; both filter the table.
- [ ] Read-only table with Timestamp, Actor, Action (colored pills by type: create green, update orange, delete red, login blue), Target, Details.
- [ ] No row action buttons. Pagination works.

## 8. Forms (New user, New group, Import CSV, Reset password)

- [ ] Each is a centered white card (max ~640px) with bold title, labeled pill inputs above, and Cancel (white) / Save (navy) buttons at the bottom.
- [ ] Creating a user with a duplicate uid shows the red "Username already taken" alert.
- [ ] New user creation really creates the LDAP entry; reset password really changes it.
- [ ] Import CSV has a dashed drag-and-drop zone with an upload icon; dropping or choosing a file shows its filename, and import results render in a table.

## 9. Health page

- [ ] Nav "Health" opens a styled page (not raw JSON) with status cards: LDAP connection, LDAPS bind, Directory base — each with a green/red status dot.
- [ ] A "Last checked: …" info strip is visible.
- [ ] "View raw health JSON →" still opens the original `/health` JSON endpoint and reports `"status":"ok"`.

## 10. Regular user (alice)

- [ ] Log in as `alice`.
- [ ] "Logged as: alice" appears with no administrator badge.
- [ ] No Audit log nav link, no `+ New user` / `+ New group` in the Actions dropdown, no Add User / Import CSV buttons on Users, and no reset/delete action icons.
- [ ] Dashboard has no "Recent activity" section.
- [ ] Visiting `/audit`, `/users/new`, `/users/import`, `/users/bob/reset-password`, `/groups/new`, `/groups/administrators/edit` directly returns 403.
- [ ] CSV export still works for alice.

## 11. Dark mode

- [ ] Toggle to Dark: page background `#121A24`, cards `#1E2A38`, text `#E6EBF1`, borders `#34414F`, status colors unchanged.
- [ ] Tables, nav, badges, charts, forms and alerts all readable with sufficient contrast.
- [ ] Reload the page and navigate between pages — Dark persists.
- [ ] Toggle back to Light and verify the light palette returns.

---

## Result

- Total: ____ / ____ PASS
- Issues found (screenshot or describe):
  1.
  2.
  3.
