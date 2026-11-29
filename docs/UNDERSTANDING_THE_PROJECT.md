# Understanding the Project — Plain Language Guide

This document explains **what the project is**, **what was built**, and **how everything gets executed** — in simple terms, step by step.

---

## PART 1 — WHAT IS THIS PROJECT?

### The problem it solves

Imagine a company with many systems: Wi-Fi, VPN, email, servers, web applications.
Every system needs to know:

1. **Who are you?** (authentication)
2. **What are you allowed to do?** (authorization)
3. **What did you do?** (accounting)

If every system keeps its own list of users, you get chaos:
- Different passwords everywhere
- Forgotten accounts when people leave
- No single place to change a password or a permission

### The solution: one central identity system

This project builds **one central place** that stores all users and groups, and **one service** that checks credentials for other systems.

**Simple analogy:**

| Part of the project | Real-life analogy |
|---|---|
| **OpenLDAP** | The company's master employee list + password safe |
| **FreeRADIUS** | The guard at the entrance who checks your ID |
| **phpLDAPadmin** | The HR screen where an admin edits the employee list |
| **Ansible** | The instruction manual that builds and maintains everything |
| **Ansible Vault** | The locked safe where the manual keeps its passwords |
| **UFW** | The locked doors (only approved networks can enter) |
| **TLS / certificates** | Encrypted walkie-talkies so nobody can listen in |

### What was actually installed

| Service | Version | Job |
|---|---|---|
| OpenLDAP (`slapd`) | 2.6.10 | Stores users, groups, passwords in `dc=example,dc=com` |
| FreeRADIUS | 3.2.5 | Checks passwords for network clients (UDP ports 1812/1813) |
| Apache + PHP + phpLDAPadmin | Apache 2 / PHP 8.3 | Web page to manage LDAP visually, over HTTPS |
| Ansible | core 2.16.3 | Deploys and configures everything from code |
| UFW | — | Firewall: only private networks, RADIUS only from localhost |
| Private CA | self-signed | Issues certificates for LDAP and the website |

### The directory (the "employee list")

```
dc=example,dc=com                ← the root (like "the company")
├── ou=People                    ← folder for users
│   ├── uid=alice                ← user Alice (password stored as {SSHA} hash)
│   └── uid=bob                  ← user Bob
├── ou=Groups                    ← folder for groups
│   ├── cn=administrators        ← admin group (alice and bob are members)
│   └── cn=students              ← student group (bob is a member)
└── ou=Services                  ← folder for technical accounts
    └── cn=radius                ← the account FreeRADIUS uses to read LDAP
```

---

## PART 2 — HOW THE SYSTEM WORKS AT RUNTIME

This is what happens **after** everything is installed, when real requests come in.

### Flow A — A user authenticates through RADIUS

```
1. A client (for example a Wi-Fi access point, or the "radtest" tool)
   sends: "User alice says her password is XYZ"  →  UDP port 1812

2. FreeRADIUS receives the request.
   It needs to check if the password is correct — but it does NOT store
   passwords itself. It asks LDAP.

3. FreeRADIUS connects to LDAP over LDAPS (encrypted, port 636),
   using its own service account: cn=radius (password from Vault).

4. FreeRADIUS searches LDAP for: (uid=alice)
   LDAP returns Alice's entry, including her password hash: {SSHA}...

5. FreeRADIUS uses the "pap" module:
   it compares the password the client sent with the {SSHA} hash.
   → If they match: Access-Accept
   → If they don't: Access-Reject

6. The client receives the answer.
```

**Important:** LDAP stores passwords as **salted one-way hashes** (`{SSHA}`).
FreeRADIUS cannot "decrypt" them — it re-hashes the supplied password and compares.
That is why we use **PAP** and not CHAP/MSCHAPv2 (those need the real password).

### Flow B — An admin uses the web interface

```
1. You open https://localhost/ in your browser.
   You see a certificate warning — normal, because we made our own CA.

2. Apache receives the HTTPS request on port 443.
   It serves the phpLDAPadmin PHP application.

3. You log in with: cn=admin,dc=example,dc=com + admin password (from Vault).

4. PHP connects to LDAP over LDAPS (port 636), using the CA certificate
   to verify the LDAP server's identity.

5. phpLDAPadmin shows the tree (People, Groups, Services).
   When you click, create, or edit — PHP sends LDAP operations to slapd.
```

### Flow C — How the services are protected

| Protection | How it works |
|---|---|
| Firewall (UFW) | LDAP (389/636) and web (80/443) only from private networks; RADIUS (1812/1813) only from localhost |
| Web access | Apache also has `Require ip` rules (private ranges only) |
| Anonymous LDAP | Can *bind* (needed to log in), but **cannot read** directory entries |
| BlastRADIUS | FreeRADIUS requires Message-Authenticator in requests |
| Apache headers | HSTS, no framing, no MIME sniffing, no version number in `Server:` |
| Secrets | All passwords in Ansible Vault, never in plain text files |

---

## PART 3 — HOW DEPLOYMENT GETS EXECUTED

This is the heart of the automation. When you run **one command**, Ansible performs every step in order.

### The command

```bash
cd "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/ansible"
ansible-playbook site.yml
```

### Step by step: what Ansible does internally

**Step 0 — Reads its configuration (`ansible.cfg`)**

| Setting | Value | Meaning |
|---|---|---|
| `inventory` | `inventory/hosts.yml` | The list of machines to configure |
| `connection` | `local` | Configure *this* WSL machine, no SSH needed |
| `become` | `True` with `sudo` | Run tasks as root (passwordless sudo already set up) |
| `vault_password_file` | `.vault_pass.txt` | Where to get the key to decrypt secrets |
| `roles_path` | `roles` | Where to find the role folders |

**Step 1 — Reads the inventory (`hosts.yml`)**

```yaml
ldap-server:
  ansible_connection: local
  ansible_become: true
```

There is one "server": this WSL machine, called `ldap-server`.

**Step 2 — Reads `site.yml` (the playbook)**

It contains one play that says:
> "On `ldap-server`, as root, run these roles **in this exact order**:"
> 1. `common` → 2. `openldap` → 3. `ldap_init` → 4. `phpldapadmin` → 5. `freeradius` → 6. `security`

**Step 3 — Decrypts Vault**

Ansible opens `group_vars/all/vault.yml` with `.vault_pass.txt` and makes 4 secrets available as variables:
- `vault_ldap_admin_password`
- `vault_test_user_password`
- `vault_radius_service_password`
- `vault_radius_client_secret`

These are used by tasks that need passwords — the passwords are **never written into the playbook files**.

**Step 4 — Runs each role, in order**

### Role 1: `common` — prepare the machine

- Installs base packages (ansible, ufw, python3-apt)
- Sets up passwordless sudo for the user `hydro`
- Configures UFW:
  - default: deny incoming, allow outgoing
  - allow LDAP/LDAPS from private ranges
  - allow web (80/443) from private ranges
  - allow RADIUS only from `127.0.0.0/8` (localhost)
  - enable UFW
- Writes WSL settings (`/etc/wsl.conf`) for systemd and file metadata
- Verifies UFW is active

### Role 2: `openldap` — install and secure the directory

- Installs `slapd`, LDAP utilities
- Pre-answers Debian installer questions (domain, organization, admin password) so install is automatic
- Starts and enables the `slapd` service
- Creates a **private CA** and signs a server certificate (with SANs: `localhost`, `ldap.example.com`, `127.0.0.1`)
- Configures slapd to use those certificates → enables **StartTLS** and **LDAPS**
- Adds the CA to the system trust store
- Sets password hashing to `{SSHA}` in the frontend database
- Verifies: admin bind works, base DN is queryable

### Role 3: `ldap_init` — fill the directory

- Creates the three organizational units: `People`, `Groups`, `Services`
- Creates groups `administrators` and `students`
- Creates users `alice` and `bob` (with hashed passwords from Vault)
- Creates the `cn=radius` service account (password from Vault)
- Adds users to their groups
- Sets an ACL so `cn=radius` may read `userPassword`
- Verifies the structure with `ldapsearch`

### Role 4: `phpldapadmin` — the web interface

- Installs Apache, PHP, phpLDAPadmin, PHP-LDAP module
- Starts Apache; enables `ssl`, `rewrite`, `headers`, PHP module
- Creates a web server certificate signed by the same private CA
- Configures phpLDAPadmin:
  - LDAP host `127.0.0.1`
  - base DN `dc=example,dc=com`
  - admin bind DN and CA path
- Creates the HTTPS virtual host (port 443) with `Require ip` private ranges
- Creates the HTTP virtual host (port 80) that redirects to HTTPS
- Verifies: config syntax OK, HTTPS returns 200, PHP can bind to LDAP

### Role 5: `freeradius` — the authentication service

- Installs FreeRADIUS, LDAP module, utilities
- Starts and enables FreeRADIUS
- Sets the RADIUS client shared secret (from Vault)
- Removes the old temporary test user (LDAP is now the source of truth)
- Enables and configures the LDAP module:
  - `server = ldaps://127.0.0.1`
  - `identity = cn=radius,...` + password from Vault
  - `base_dn = dc=example,dc=com`
  - CA file + `require_cert = demand`
- Enables LDAP in the default site's `authorize` section
- Verifies: config valid, ports 1812/1813 listening, `radtest` available

### Role 6: `security` — harden everything

- Replaces the LDAP ACL so anonymous users cannot read entries (but can still bind)
- Sets Apache `ServerTokens Prod` and `ServerSignature Off`
- Enables the `headers` module and installs a standalone security-headers config
- Adds `require_message_authenticator = yes` to FreeRADIUS (BlastRADIUS protection)
- Deletes `.bak` config files that could contain secrets
- Verifies: anonymous read denied, Apache config OK, FreeRADIUS config OK

**Step 5 — Handlers**

Some tasks say "notify: restart apache2" etc. Ansible waits until all roles finish, then runs those handlers **once**. This avoids restarting a service multiple times.

**Step 6 — Recap**

At the end Ansible prints:

```
PLAY RECAP
ldap-server : ok=93  changed=0  failed=0  ...
```

- `ok` = tasks that passed
- `changed` = tasks that modified something (should be `0` on a re-run)
- `failed` = should always be `0`

### Why "changed=0" matters (idempotency)

The first run changes many things (installs packages, writes configs).
Every run **after** that should change **nothing** — because everything is already in the desired state.
This is the main property of good Infrastructure-as-Code: **you can run it again and again safely**.

---

## PART 4 — HOW THE TESTS GET EXECUTED

### The four test suites

| Command | What it does |
|---|---|
| `bash tests/smoke_test_all.sh` | Fast check: services, LDAP binds/TLS, RADIUS auth, web, firewall → 17 checks |
| `bash tests/e2e_test.sh` | Creates a temporary user, tests LDAP bind + RADIUS + web path + TLS, deletes the user → 15 checks |
| `bash tests/deployment_test.sh` | Stops all services, runs `ansible-playbook site.yml`, checks recovery + idempotency + other suites → 15 checks |
| `bash tests/final_demo.sh` | Runs all three suites in sequence and prints one combined summary |

### What the E2E test proves (the strongest test)

```
create user "e2etest" in LDAP
        ↓
can this user bind to LDAP?          → YES
        ↓
does RADIUS accept this user?        → YES (Access-Accept)
        ↓
does PHP (phpLDAPadmin's method) see this user over LDAPS? → YES
        ↓
do both certificates chain to our CA? → YES
        ↓
is anonymous reading still blocked?   → YES
        ↓
delete the temporary user             → CLEAN
```

This proves all parts work **together**, not just individually.

### How tags work

You can run only one part:

```bash
ansible-playbook site.yml --tags security
ansible-playbook site.yml --tags common
```

Each role's tasks are tagged, so you can re-run just one piece.

---

## PART 5 — SECRETS AND SECURITY (SUMMARY)

| Secret | Where it lives | Used by |
|---|---|---|
| LDAP admin password | Vault | slapd install, phpLDAPadmin, tests |
| Test user password | Vault | alice/bob passwords, E2E test |
| RADIUS service password | Vault | FreeRADIUS LDAP bind |
| RADIUS client secret | Vault | FreeRADIUS client config, `radtest` |

To view them (only when needed):

```bash
ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt
```

**Rule:** no password is ever stored directly in a playbook, role, or script.

---

## PART 6 — WHERE EVERYTHING IS

| Path | What's inside |
|---|---|
| `README.md` | Quick overview and start commands |
| `docs/UNDERSTANDING_THE_PROJECT.md` | This document |
| `docs/ARCHITECTURE.md` | Diagrams and data flows |
| `docs/DEPLOYMENT.md` | Deploy guide and cloud migration |
| `docs/PROJECT_STATUS.md` | Phase tracker (all VERIFIED) |
| `docs/IMPLEMENTATION_LOG.md` | Detailed work journal |
| `docs/FINAL_REPORT.md` | Final academic summary |
| `ansible/site.yml` | The main playbook (role order) |
| `ansible/ansible.cfg` | Ansible settings |
| `ansible/inventory/hosts.yml` | The machine list (local) |
| `ansible/group_vars/all/all.yml` | Non-secret settings |
| `ansible/group_vars/all/vault.yml` | Encrypted secrets |
| `ansible/roles/` | The 6 main roles + `tls` |
| `tests/` | All automated scripts and manual checklists |
| `ldap/ldif/` | Reference LDIF files for directory data |

---

## PART 7 — THE SHORT VERSION (TL;DR)

1. **Ansible** reads `site.yml`, decrypts Vault, and runs 6 roles in order.
2. Those roles install **OpenLDAP** (the user database), **FreeRADIUS** (the password checker), and **phpLDAPadmin** (the web UI), then lock everything down.
3. At runtime, **RADIUS asks LDAP** to verify users over an encrypted connection; admins manage LDAP through the **HTTPS web UI**.
4. **Tests** prove it all works: 17 smoke checks, 15 E2E checks, 15 deployment checks.
5. Running the playbook again changes **nothing** — that's the sign of a well-automated system.
