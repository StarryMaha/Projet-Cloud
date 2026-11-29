# LDAP Manager — Web Application

A small Flask application to **view and manage** users/groups in the existing OpenLDAP directory.

## Design

- **Authentication**: real login page (`/login`) with **server-side sessions** (Flask-Session, filesystem).
  - Log in with **uid only** (`alice`, `bob`). Input is stripped and lowercased. `cn`, `mail` and full DNs are **not** accepted.
  - The LDAP admin entry has no uid, so `admin` remains a documented special case.
  - Login resolves `(uid=<uid>)` over the whole base; 0 or several matches → generic `Invalid username or password` (duplicates are logged as a warning).
  - New users are checked for an existing uid across the whole base before creation; LDAP sibling uniqueness (`entryAlreadyExists`, result 68) is also mapped to `Username already taken`.
  - The password is kept in the server-side session only — not in the browser cookie.
  - A real **Logout** button clears the session (no Basic Auth prompt anymore).
  - **Role gate:** only DNs listed in `APP_ADMIN_DNS` (default: the LDAP admin DN) see admin links/actions. Regular users get HTTP 403 on admin routes. LDAP ACLs remain the real authorization layer.
- **Authorization**: handled by the **existing LDAP ACLs** — no changes to OpenLDAP configuration.
  - Admin (or any user with write rights) can create/delete users and reset passwords.
  - Regular users can read.
- **Transport**: LDAPS (port 636) with CA verification (`/etc/ssl/certs/ldap-ca.crt`).
- **Health endpoint**: `GET /health` is public and does an anonymous bind + root DSE query (for Kubernetes probes).

## Features

| Feature | Description |
|---|---|
| Dashboard | Counts, LDAP status, charts (Chart.js CDN), recent activity |
| Search | Global navbar search across users and groups |
| Detail pages | User → groups; Group → members (clickable) |
| Audit log | SQLite trail of LOGIN/LOGOUT/CREATE/DELETE/RESET/IMPORT/EXPORT |
| CSV | Bulk import (`uid,cn,sn,mail,password`) and export |
| Password reset | Per-user reset form |
| Dark mode | Toggle persisted in browser localStorage |
| Role gate | Admin-only UI + 403 on admin routes for regular users |
| Group management | Admin can create groups and add/remove members |

## Pages / endpoints

| Route | Description |
|---|---|
| `GET /health` | Public JSON health check |
| `GET /login`, `POST /login` | Login page / submit |
| `GET /logout` | Clear session |
| `GET /` | Dashboard with charts |
| `GET /search?q=...` | Search users and groups |
| `GET /users` | List users |
| `GET /users/<uid>` | User detail (groups) |
| `GET /users/new`, `POST /users` | Create-user form / submit |
| `POST /users/<uid>/delete` | Delete user from LDAP |
| `GET/POST /users/<uid>/reset-password` | Reset a user's password |
| `GET /users/export` | Download users as CSV |
| `GET/POST /users/import` | Upload CSV to create users |
| `GET /groups` | List groups |
| `GET /groups/<cn>` | Group detail (members) |
| `GET /groups/new`, `POST /groups` | Create group + initial members |
| `POST /groups/<cn>/members/add` | Add a member |
| `POST /groups/<cn>/members/<uid>/remove` | Remove a member |
| `GET /audit` | Audit log |
| `GET /api/users`, `GET /api/groups` | JSON APIs |

## Configuration (environment variables)

| Variable | Default | Meaning |
|---|---|---|
| `LDAP_HOST` | `localhost` | LDAP hostname **must match certificate SANs** (`localhost` or `ldap.example.com`) |
| `LDAP_PORT` | `636` | LDAPS port |
| `LDAP_CA_CERT` | `/etc/ssl/certs/ldap-ca.crt` | CA certificate for TLS verification |
| `LDAP_BASE_DN` | `dc=example,dc=com` | Directory root |
| `LDAP_PEOPLE_OU` | `ou=People,...` | Users container |
| `LDAP_GROUPS_OU` | `ou=Groups,...` | Groups container |
| `SECRET_KEY` | dev value | Flask session signing key (change in production) |
| `APP_ADMIN_DNS` | `cn=admin,dc=example,dc=com` | Admin DNs (separate multiple with `;`) |
| `SESSION_DIR` | `app/.sessions` | Server-side session storage |
| `AUDIT_DB` | `app/audit.db` | SQLite audit database |
| `APP_TITLE` | `LDAP Manager` | Display name |
| `APP_PORT` | `5000` | Listen port |

> **Note for containers/Kubernetes:** use `LDAP_HOST=ldap.example.com` and map that hostname to the WSL host IP (`--add-host` in Docker, `hostAliases` in Kubernetes) so TLS hostname verification succeeds against the existing certificate. Mount a writable volume for `SESSION_DIR` and `AUDIT_DB`.

## Run locally

```bash
cd "C:\Users\admin\Desktop\Projet Cloud\centralized-user-management\app"
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt
LDAP_HOST=localhost .venv/bin/python app.py
```

Open http://127.0.0.1:5000/ and log in with `admin` + your LDAP admin password (or `alice` + her password). Enter only the uid — full DNs are rejected.

## Test locally

```bash
bash "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/tests/test_app_local.sh"
```

Check for duplicate uids in the directory:

```bash
bash "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/tests/check_duplicate_uids.sh"
```
