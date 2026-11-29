# Implementation Log

## Phase 0 — Environment Discovery and Project Initialization

### Environment assessment (2026-11-22)

**Host machine (Windows):**
- OS: Windows 11 Professionnel (10.0.26200), 64-bit
- Hardware: Lenovo 81X8, Intel Core i5-1135G7 @ 2.40GHz, 8 logical cores, ~12 GB RAM
- Network: Wi-Fi 10.140.6.43/8; multiple virtual adapters (Hyper-V/WSL); internet reachable.

**Target Linux environment (WSL2):**
- Distro: Ubuntu 24.04.3 LTS (Noble Numbat), kernel 6.6.87.2-microsoft-standard-WSL2
- User: hydro (uid 1000), groups include sudo, docker
- sudo: password required (not passwordless)
- systemd: enabled (PID 1 = systemd) — services can run under systemd
- Resources: 5.7 GiB RAM, 2 GiB swap, ~947 GiB free on /
- IP: 172.24.39.232/20 (NAT via WSL2), default gateway 172.24.32.1
- Internet: reachable (HTTP 200)

**Installed (relevant):**
- git 2.43.0, python3 3.12, pip, curl, wget, vim, openssl 3.0.13
- docker 29.1.3 (daemon running; one stopped minikube container)
- vagrant 2.4.9 (Windows, no providers/plugins installed)

**NOT installed (relevant):**
- ansible, openssh-server, ufw, slapd/openldap, freeradius, phpldapadmin, apache2/nginx, php

**Cloud CLIs:** none (aws/gcloud/az/doctl/…). **Vagrant:** 2.4.9 but no providers/plugins; no VirtualBox (`VBoxManage` absent).

**Constraints discovered:**
1. No cloud VM or cloud credentials → realistic target is the existing WSL2 Ubuntu instance. The same Ansible playbooks can later target a real cloud VM by changing only the inventory.
2. `sudo` requires a password (not passwordless) → unattended Ansible runs need either a one-time passwordless-sudo setup or a vaulted become password.
3. WSL2 IP is NAT'd and not publicly reachable → services reachable from the Windows host via localhost (WSL port forwarding) and within WSL; UFW still applies for defense-in-depth.
4. Project workspace created on the Windows side (`C:\Users\admin\Desktop\Projet Cloud\centralized-user-management`), accessible from WSL via `/mnt/c/...` (verified).

### Files created
- Directory structure per master prompt (ansible/, configs/, ldap/ldif/, scripts/, tests/, docs/).
- .gitignore, README.md
- ansible/ansible.cfg, inventory/hosts.yml, group_vars/all.yml, site.yml
- Role skeleton task files (placeholders).
- docs/PROJECT_STATUS.md, docs/IMPLEMENTATION_LOG.md

### Verification
- Directory tree present and readable from both Windows and WSL. ✓
- YAML syntax valid. ✓
- No existing data/services touched. ✓
- Phase 0 environment report recorded in `docs/IMPLEMENTATION_LOG.md`. ✓

### Remaining issues / open questions for user
- Confirm target host strategy: WSL2 Ubuntu (recommended) vs. provision a cloud VM.
- sudo password handling for Ansible become.
- Whether to install openssh-server for SSH-based Ansible control.

---

## Phase 1 — Infrastructure and Network Preparation

### Objective
Prepare the Linux (WSL2 Ubuntu) environment: update packages, configure passwordless sudo for `hydro`, install and configure UFW, establish a basic security baseline, and validate Ansible local privileged execution. No LDAP/RADIUS/phpLDAPadmin/Apache/PHP/SSH installed.

### Decisions taken
- Hostname left as `DESKTOP-6V7EEQB`. Rationale: WSL2 hostname is coupled to the Windows computer name and WSL regenerates `/etc/hosts`; changing it risks breaking host resolution. The Ansible inventory uses `127.0.0.1` with `local` connection, so the OS hostname does not affect deployment. Documented as WSL-specific.
- SSH server NOT installed (per user decision); Ansible uses `local` connection.
- UFW installed and ENABLED after verifying DNS/internet/Docker remain functional (see verification).
- WSL2-specific change: enabled `metadata` automount option in `/etc/wsl.conf` so chmod works on `/mnt/c` (required for Ansible to accept the project directory as a trusted config source). This is WSL-only; a real cloud VM would not need it.

### Files created / modified
- `/etc/sudoers.d/90-hydro-nopasswd` (passwordless sudo for hydro) — WSL bootstrap applied as root via `wsl -u root`; reproducible via Ansible in Phase 7.
- `/etc/default/ufw` (DEFAULT_FORWARD_POLICY=ACCEPT for Docker compatibility).
- UFW rule set (see below).
- `/etc/wsl.conf` (automount metadata option) — WSL-specific.
- Project: `ansible/ansible.cfg`, `verify_phase1.yml`, `inventory/hosts.yml`, `group_vars/all.yml`.

### Commands executed (representative)
- `apt-get update` and `apt-get upgrade -y` (239 packages upgraded; 0 remaining).
- `apt-get install -y ansible ufw python3-apt`.
- Created sudoers drop-in; validated with `visudo -cf`.
- `ufw --force reset`, set defaults (deny incoming / allow outgoing / allow routed), added restricted rules, `ufw --force enable`.
- `wsl --shutdown` to apply `/etc/wsl.conf` metadata option.
- `ansible-playbook verify_phase1.yml` (become elevated to root successfully).
- `ansible-playbook --syntax-check` on site.yml and verify_phase1.yml.

### UFW rules (restricted to private/RFC1918 ranges; nothing exposed publicly)
- Loopback: allow any.
- LDAP 389/tcp, LDAPS 636/tcp: 127.0.0.0/8, 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16.
- Web admin 80/tcp, 443/tcp: 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16, 127.0.0.0/8.
- RADIUS 1812/udp, 1813/udp: 127.0.0.0/8 only.
- Default incoming: deny. Default outgoing: allow. Default routed: allow (Docker).

### Verification results
- System packages updated: 0 upgradable packages remaining. ✓
- Passwordless sudo: `sudo -n id` → uid=0(root), exit 0. ✓
- Ansible local privileged task: playbook ran, become elevated to root, all 6 tasks ok, 0 failed. ✓
- UFW configured & active; behavior understood in WSL2: DNS resolution, HTTPS, ICMP, and Docker daemon all remain functional with UFW enabled. ✓
- Network connectivity and DNS resolution still work (getent/ping/curl → 200). ✓
- Existing Docker functionality remains operational (docker ps responds). ✓
- Ansible inventory and playbook configuration valid (syntax checks pass; host `ldap-server` parsed). ✓
- OS after upgrade: Ubuntu 24.04.5 LTS.

### WSL2 limitations noted
- UFW filters the WSL virtual interface; rules restricted to private ranges. Public exposure is not applicable on this NAT'd host. On a real cloud VM, the same rules apply but the host would additionally need cloud security-group rules.
- `/etc/wsl.conf` metadata option is WSL-only.
- No SSH server installed; Ansible uses `local` connection. For a cloud VM, install openssh-server and switch inventory to SSH.

### Remaining issues
- None blocking. Ansible Vault not yet configured (Phase 7). `group_vars/vault.yml` not created; `all.yml` references `vault_*` variables that will be defined then.

---

## Phase 2 — OpenLDAP Deployment

### Objective
Deploy and configure OpenLDAP 2.6 on WSL2 Ubuntu 24.04.5: install slapd + ldap-utils, configure domain/base DN/admin, enable TLS (StartTLS + LDAPS), automate via Ansible role.

### Domain / base DN decision
- Selected `dc=example,dc=com` (DNS domain `example.com`), organization "Example Organization".
- Rationale: dedicated directory suffix isolated from the WSL host domain (`DESKTOP-6V7EEQB.localdomain`); conventional in OpenLDAP documentation and tutorials; already declared in `group_vars`. For a production/cloud deployment, replace with a registered domain.

### TLS approach
- Evaluated LDAPS (port 636) vs StartTLS (port 389 + upgrade). Decision: enable BOTH for maximum client compatibility.
- Self-signed CA (`Centralized User Management CA`, 10-year validity) signs a server certificate with SANs: localhost, ldap.example.com, 127.0.0.1 (825-day validity).
- CA distributed to system trust store (`/usr/local/share/ca-certificates/`) and referenced in `/etc/ldap/ldap.conf` (`TLS_CACERT`).
- Initial online `ldapmodify` of `olcTLSCertificateFile`/`olcTLSCertificateKeyFile` failed individually (error 80) because OpenLDAP/GnuTLS validates the cert+key pair; setting both in a single modify operation succeeded. `olcTLSCACertificateFile` set separately first.

### Files created / modified
- System: `/etc/ldap/slapd.d` TLS attrs (olcTLSCACertificateFile, olcTLSCertificateFile, olcTLSCertificateKeyFile); `/etc/default/slapd` (SLAPD_SERVICES includes ldaps); `/etc/ldap/ldap.conf` (TLS_CACERT); `/usr/local/share/ca-certificates/ldap-ca.crt`; CA/server certs under `/etc/ssl/{certs,private}/`.
- Project: `ansible/roles/openldap/{defaults,tasks,handlers}/`, `group_vars/all/all.yml` + `group_vars/all/vault.yml` (Ansible Vault), `ansible/site.yml` (enabled openldap role), `ansible/ansible.cfg` (vault_password_file).
- Secrets: `vault_ldap_admin_password`, `vault_radius_service_password`, `vault_radius_client_secret` stored in Ansible Vault (`.vault_pass.txt` gitignored).

### Verification results
- slapd active. ✓
- Ports 389 and 636 listening (IPv4 + IPv6). ✓
- Root DSE: namingContexts = dc=example,dc=com. ✓
- Admin bind: ldapwhoami → dn:cn=admin,dc=example,dc=com. ✓
- Base DN query: dc=example,dc=com, o=Example Organization. ✓
- StartTLS (ldap:// + -ZZ): result 0 Success. ✓
- LDAPS (ldaps://): result 0 Success. ✓
- Certificate permissions: keys 640 root:openldap; certs 644 root:openldap. ✓
- `openssl verify`: OK. ✓
- slapd logs: clean startup. ✓
- Ansible idempotency: second run → 0 changed, 0 failed. ✓

### WSL2 limitations noted
- AppArmor not enabled in this WSL kernel; profile present but inactive. On a cloud VM, apparmor may enforce; cert paths already under allowed abstractions.
- Hostname unchanged (WSL-specific); TLS SAN includes localhost/127.0.0.1 for local verification.

### Remaining issues
- None blocking. User/group directory structure deferred to Phase 3. FreeRADIUS/phpLDAPadmin not yet installed.
---

## Two-Level Verification Framework (introduced during Phase 2)

Every phase now requires two independent verification levels:

- **Level 1 — Automated verification**: commands/tests executed by the agent; service status, config validation, logs, connectivity, Ansible idempotency; real outputs reported.
- **Level 2 — Manual verification**: a practical checklist executed by the user; exact commands, expected outputs, common errors.

A phase becomes **VERIFIED** only when:
- Implementation = COMPLETE
- Automated verification = PASSED
- Manual verification = PASSED

Statuses are tracked separately in `docs/PROJECT_STATUS.md`.

### Phase 2 manual verification status
- Checklist: `tests/manual_phase2_openldap.md`
- Automated verification: PASSED (see Phase 2 section above).
- Manual verification: **PASSED** (all 9 tests passed; evidence reviewed by user on 2026-11-22).
- Overall Phase 2 status: **VERIFIED.**

The user must execute the manual checklist and report PASS/FAIL per test with terminal output. The agent will review the evidence before approving Phase 3.
---

## Phase 3 — LDAP Directory Structure

### Objective
Create an organized directory tree: OUs (People, Groups, Services), standard schemas (core/cosine/nis/inetOrgPerson already loaded), test users (alice, bob), groups (administrators, students), a dedicated FreeRADIUS service account (cn=radius), and a basic ACL allowing the service account to read People.

### Implementation
- Added `vault_test_user_password` to Ansible Vault.
- Created `roles/ldap_init` (defaults + tasks) using `community.general.ldap_entry` / `ldap_attrs`.
- Created reference LDIFs under `ldap/ldif/` (01_ous, 02_groups, 03_users, 04_services).
- Enabled `ldap_init` role in `site.yml`.
- ACL: added `olcAccess` entry on `olcDatabase={1}mdb,cn=config` allowing `cn=radius,ou=Services` read access to `userPassword`/`shadowLastChange` (plus default anonymous auth); idempotent via grep check.

### Automated verification results
- Role run: 9 tasks ok, 7 changed, 0 failed (first run); idempotency run: 0 changed, 0 failed.
- OUs present: People, Groups, Services. ✓
- Groups present: administrators, students. ✓
- Users present: alice, bob (inetOrgPerson). ✓
- Service account present: cn=radius (binds successfully). ✓
- Group membership: alice+bob in administrators; bob in students. ✓
- Test user bind (alice) succeeds. ✓
- ACL: radius service account can read People entries. ✓
- Passwords hashed by OpenLDAP (SSHA default). ✓

### Manual verification
- Checklist: `tests/manual_phase3_ldap.md`.
- Automated verification: PASSED.
- Manual verification: PASSED (all 8 tests passed; Test 7 re-run confirmed `{SSHA}` hashing after fix).
- Overall Phase 3 status: VERIFIED.

### WSL2 limitations noted
- None new. ACL applied via cn=config (ldapi EXTERNAL as root).
### Phase 3 follow-up: password hashing fix
- Finding: manual Test 7 showed userPassword stored in plaintext (base64) because `olcPasswordHash` was unset.
- Fix: set `olcPasswordHash: {SSHA}` in `cn=config` (added to both `openldap` and `ldap_init` roles); re-hashed alice, bob, radius passwords via `ldappasswd` (admin password already {SSHA} in olcRootPW).
- Verification: `slapcat` now shows `{SSHA}` hashes; alice/radius binds still succeed.
- Manual Test 7 should be re-run to confirm `{SSHA}` output.
---

## Phase 4 — phpLDAPadmin Deployment

### Objective
Deploy phpLDAPadmin behind Apache with HTTPS, connect it to OpenLDAP (base DN dc=example,dc=com, admin bind), restrict access to private networks, and automate via Ansible role.

### Implementation
- Installed apache2, php 8.3, php-ldap, php-xml, php-mbstring, php-curl, libapache2-mod-php, phpldapadmin.
- Generated a web server TLS certificate (web-server.crt/key) signed by the existing LDAP CA (SANs: localhost, ldap.example.com, 127.0.0.1).
- Configured phpLDAPadmin `config.php`: host 127.0.0.1, base dc=example,dc=com, bind_id cn=admin,..., TLS enabled with CA cert path.
- Configured Apache: enabled ssl/rewrite/headers modules, SSL vhost on 443 (DocumentRoot /usr/share/phpldapadmin/htdocs, Require ip private ranges), HTTP→HTTPS redirect on 80.
- Created `roles/phpldapadmin` (packages, modules, cert generation, config edits, vhost, verify tasks).
- Enabled role in `site.yml`.

### Automated verification results
- Role run: 20 tasks ok, 0 failed, 0 changed (idempotent on second run). ✓
- HTTPS endpoint: HTTP 200 on https://127.0.0.1/. ✓
- HTTP → HTTPS redirect: 301. ✓
- PHP LDAP bind test: "BIND OK as cn=admin,dc=example,dc=com", 3 OUs found. ✓
- Apache configtest: Syntax OK. ✓
- Idempotency: second run 0 changed, 0 failed. ✓

### Manual verification
- Checklist: `tests/manual_phase4_phpldapadmin.md`.
- Automated verification: PASSED.
- Manual verification: PASSED (all 8 tests passed; user confirmed HTTPS login, tree browse, create/delete via UI, access restriction, HTTP->HTTPS redirect).
- Overall Phase 4 status: VERIFIED.

### WSL2 limitations noted
- Self-signed web cert (browser warning expected; CA not in Windows trust store). Access via https://localhost/ (WSL port forwarding).
- UFW already restricts 80/443 to private ranges (Phase 1).
---

## Phase 5 — FreeRADIUS Deployment

### Objective
Install FreeRADIUS 3.2.5, configure the service, an authorized localhost client with a strong shared secret, listening ports, and a temporary local test user for independent testing before LDAP integration.

### Implementation
- Installed freeradius, freeradius-utils, freeradius-ldap (3.2.5).
- Configured localhost client secret (vault_radius_client_secret) in clients.conf (all occurrences).
- Added temporary test user `radtestuser` (Cleartext-Password) to authorize file via Ansible blockinfile.
- Created `roles/freeradius` (packages, service, client secret, test user, ownership, validation, verify tasks).
- Enabled role in `site.yml`.

### Automated verification results
- Service: active (running). ✓
- Config validation: `freeradius -C` → OK. ✓
- Listening: 1812 and 1813 (IPv4 + IPv6). ✓
- radtest valid credentials → Access-Accept. ✓
- radtest wrong password → Access-Reject. ✓
- radtest nonexistent user → Access-Reject. ✓
- Role run: 10 tasks ok, 3 changed, 0 failed (first); idempotency: 0 changed, 0 failed. ✓

### Manual verification
- Checklist: `tests/manual_phase5_freeradius.md`.
- Automated verification: PASSED.
- Manual verification: PASSED (all 8 tests passed: service active, config valid, ports 1812/1813, Access-Accept, Access-Reject wrong password, Access-Reject unknown user, no reply on bad secret, Accounting-Response).
- Overall Phase 5 status: VERIFIED.

### WSL2 limitations noted
- Service listens on 0.0.0.0 (all interfaces); UFW restricts 1812/1813 to 127.0.0.0/8 (Phase 1). On a cloud VM, restrict further.

---

## Phase 6 — OpenLDAP and FreeRADIUS Integration

### Objective
Wire FreeRADIUS to OpenLDAP so that RADIUS authentication uses real directory accounts (not the temporary local test user). Use the dedicated `cn=radius` service account over TLS, store its password in Ansible Vault, and select an authentication method compatible with OpenLDAP's `{SSHA}` password hashes.

### Authentication method decision
- Selected **PAP** (User-Password) with the LDAP module retrieving `userPassword` into `control:Password-With-Header`; the FreeRADIUS `pap` module compares the supplied password against the `{SSHA}` hash.
- Rationale: `{SSHA}` is a salted SHA-1 hash — **not** reversible. CHAP / MSCHAPv2 / PEAP-MSCHAPv2 require plaintext or NT hashes and would not work directly with LDAP SSHA. EAP-TTLS/PAP would also work (tunnels PAP inside TLS) but adds configuration complexity; documented as the production upgrade path.
- Limitation: PAP sends the password from the RADIUS client to the server protected only by the RADIUS shared secret. Appropriate for this lab; production should use EAP-TTLS/PAP.

### Implementation
- Enabled the FreeRADIUS LDAP module (`mods-enabled/ldap` → `mods-available/ldap`).
- Configured the LDAP module (`mods-available/ldap`):
  - `server = 'ldaps://127.0.0.1'` (implicit TLS on 636)
  - `identity = 'cn=radius,ou=Services,dc=example,dc=com'`
  - `password` sourced from `vault_radius_service_password` (Vault, never plaintext in source)
  - `base_dn = 'dc=example,dc=com'`
  - `ca_file = /etc/ssl/certs/ldap-ca.crt`, `require_cert = 'demand'`
- Default virtual site already contains `-ldap` in `authorize`; module activation completed the flow.
- Extended `roles/freeradius/tasks/main.yml` with idempotent LDAP-integration tasks (module enable, settings, config validation, port/ radtest checks). Fixed the client-secret task to use `ansible.builtin.replace` (the earlier `replaceAll` parameter is not valid for `lineinfile`).
- ACL from Phase 3 allows the radius service account to read `userPassword` in `ou=People`.

### Automated verification results
- `freeradius -C` → exit 0 (config valid). ✓
- FreeRADIUS service active after restart. ✓
- Debug log shows `Connecting to ldaps://127.0.0.1:636` and `Bind successful` for the service account. ✓
- `radtest alice <vault password>` → **Access-Accept**. ✓
- `radtest alice WrongPassword` → **Access-Reject**. ✓
- `radtest nouser AnyPass` → **Access-Reject**. ✓
- Debug log for alice confirms genuine LDAP use: search `(uid=alice)` in `dc=example,dc=com`, `User object found at DN "uid=alice,ou=People,dc=example,dc=com"`, `control:Password-With-Header += '{SSHA}...'`, `pap: Comparing with "known-good" SSHA-Password`, `User authenticated successfully`. ✓
- Ansible role re-run: 0 changed, 0 failed (idempotent). ✓

### Manual verification
- Checklist: `tests/manual_phase6_integration.md`.
- Automated verification: PASSED.
- Manual verification: PASSED (8/8 tests, evidence reviewed 2026-11-23). Tests: module config, LDAPS bind (debug-mode re-run after correcting Test 2 command), alice/bob Access-Accept, wrong-password Access-Reject, unknown-user Access-Reject, no local alice entry, debug log LDAP search + SSHA comparison.
- Overall Phase 6 status: **VERIFIED**.

### Known limitations / notes
- FreeRADIUS logs a warning that libldap uses GnuTLS while FreeRADIUS uses OpenSSL (Ubuntu packaging mismatch). Non-fatal in this lab; all tests pass. Production should align TLS libraries.
- The temporary local user `radtestuser` was removed in Phase 7 (Ansible Automation) after LDAP auth was confirmed by manual verification.
- RADIUS client secret and LDAP service password remain in Ansible Vault; no plaintext secrets in project source.

---

## End-to-End Smoke Test (Phases 0-6)

### Objective
Consolidated script `tests/smoke_test_all.sh` exercising all deployed components in one run, reusable after future phases.

### Result
**17 passed, 0 failed.** Categories:
- Services (3): slapd, apache2, freeradius all active.
- OpenLDAP (7): simple bind, StartTLS bind, LDAPS bind, service-account bind, base DN query, People entries (2), Groups entries (2).
- FreeRADIUS LDAP-backed auth (4): alice/bob Access-Accept, wrong-password Access-Reject, unknown-user Access-Reject.
- Web (2): HTTPS 200, HTTP→HTTPS 301.
- Firewall (1): UFW active.

### Issues found and corrected (test-script bugs only, no system regressions)
1. StartTLS: default host (`localhost`) fails with `ldap_start_tls: Connect error (-11)` after WSL restart (IPv6 resolution); explicit `-H ldap://127.0.0.1` succeeds. Script corrected to use explicit host. LDAPS and PAP/RADIUS integration unaffected.
2. Group filter: groups are `groupOfNames`, not `posixGroup`; script filter corrected.
3. `ufw status` requires root; script now uses `sudo -n ufw status`.

### Note
slapd log shows a deprecation warning: `olcPasswordHash: value #0: setting password scheme in the global entry is deprecated ... please move it to the frontend database instead`. Non-fatal (password hashing works — SSHA confirmed). Can be cleaned up in a later phase.

### Idempotency fix (pre-Phase 7 review)
- Finding: full `site.yml` run reported 4 changed after each WSL restart. Root cause: intermediate SAN configs and CSRs stored in `/tmp` (wiped on WSL restart). Final certificates were never regenerated (correct `creates:` guards) — purely a reporting issue.
- Fix: moved `/tmp/openldap-san.cnf`, `/tmp/ldap-server.csr`, `/tmp/web-san.cnf`, `/tmp/web-server.csr` to persistent `/etc/ssl/` in `openldap` and `phpldapadmin` roles (all 10 references updated).
- Verification: two consecutive runs after fix → 0 changed, 0 failed. Smoke test re-run → 17/17 PASS.
- Master manual verification guide created: `tests/manual_verification_master.md` (consolidated Phases 0–6 re-check before Phase 7).

### Master manual verification (Phases 0–6) — user executed
- All sections A–E passed: services/firewall, OpenLDAP binds + directory + SSHA hashing, phpLDAPadmin (login page + PHP bind, 3 OUs, 301 redirect), FreeRADIUS LDAP auth (accept/reject ×4, no local entry, LDAPS bind), Ansible idempotency (0 changed, no plaintext secrets). Smoke test 17/17 PASS.
- Two guide errors corrected during review (not system problems): (1) B5 `slapcat` base64-encodes LDIF so `{SSHA}` appears as `e1NTSEF9` — decoded hash confirmed to match Phase 6 debug log exactly; (2) the `olcPasswordHash deprecated` stderr warning is harmless.
- All phases 0–6 remain VERIFIED. Ready for Phase 7 approval.

---

## Phase 7 — Ansible Automation

### Objective
Consolidate the automation layer: implement the `common` role (Phase 1 was done manually), fix the deprecated password-hash configuration, remove the temporary RADIUS test user, add cloud VM migration documentation, and verify full idempotency.

### Implementation
1. **`common` role implemented** (`roles/common/defaults/main.yml` + `tasks/main.yml`):
   - Installs baseline packages (ansible, ufw, python3-apt)
   - Manages passwordless sudo drop-in for `hydro` (with `visudo -cf` validation)
   - Sets UFW defaults (deny incoming, allow outgoing/routed), allows loopback, LDAP 389/636 + web 80/443 from private ranges, RADIUS 1812/1813 from localhost only
   - Manages `/etc/wsl.conf` (gated by `common_is_wsl` variable — skipped on cloud VMs)
   - Verifies UFW active
   - Fixed two bugs during development: `interface` requires `direction: in`; RADIUS loop used `item.0` on plain integers → changed to `item`.
2. **Password hash policy moved to non-deprecated location**:
   - Removed `olcPasswordHash` from global `cn=config` (source of deprecation warning at every slapd start)
   - Set `olcPasswordHash: {SSHA}` on `olcDatabase={-1}frontend,cn=config` (supported by `olcFrontendConfig` schema)
   - Updated both `openldap` and `ldap_init` roles to use the frontend DB
3. **Temporary `radtestuser` removed** from FreeRADIUS authorize file (LDAP auth proven in Phase 6); role changed from `blockinfile` present → absent.
4. **Cloud VM inventory template** created: `inventory/hosts.cloud.yml.example` (SSH connection, `common_is_wsl: false`, cloud IP placeholders).
5. **Deployment documentation** created: `docs/DEPLOYMENT.md` (one-command deploy, role structure, Vault management, WSL→cloud migration guide, useful commands).
6. **Junk files removed**: two malformed `:USERPROFILE\Desktop\ldap-ca.crt*` artifacts from a failed Nov 22 WSL command.

### Automated verification results
- Playbook syntax check: valid. ✓
- Full playbook run 1: 82 ok, 3 changed, 0 failed (the 3 intended changes: pwhash move, radtestuser removal, radtest verification). ✓
- Full playbook run 2: 81 ok, **0 changed**, 0 failed (idempotent). ✓
- Common role standalone: 14 ok, 0 changed, both runs. ✓
- `olcPasswordHash`: absent from global cn=config, present `{SSHA}` on frontend DB. ✓
- `radtestuser`: count 0 in authorize file. ✓
- slapd restart: no deprecation warning. ✓
- SSHA hashing: 3 hashed passwords still present. ✓
- Smoke test: 17/17 PASS after all changes. ✓
- Ansible ping: `ldap-server | SUCCESS => ping: pong`. ✓

### Manual verification
- Checklist: `tests/manual_phase7_ansible.md`.
- Automated verification: PASSED.
- Manual verification: PASSED (user confirmed "it all works" and ran smoke test 17/17 PASS).
- Overall Phase 7 status: **VERIFIED**.

---

## Phase 8 — Security Hardening

### Objective
Reduce the attack surface of the deployed services: deny anonymous LDAP reads, hide Apache version information, add browser security headers, enable BlastRADIUS mitigation, and remove plaintext config backup files that may contain secrets. All changes must be Ansible-driven and idempotent.

### Security inspection findings (before changes)
1. LDAP ACL `olcAccess: {3}to * by * read` allowed **anonymous read** of the entire directory (confirmed: anonymous search returned alice/bob DNs, cn, sn, mail).
2. Apache `ServerTokens OS` and `ServerSignature On` leaked version information; no security headers were set on the HTTPS vhost.
3. FreeRADIUS had backup files `clients.conf.bak` and `mods-config/files/authorize.bak` containing config/secret material.
4. `require_message_authenticator` was not explicitly enabled (BlastRADIUS / CVE-2024-3596 mitigation).

### Implementation
- Created `roles/security` (defaults, tasks, handlers) and enabled it in `site.yml` after `freeradius`.
- **LDAP ACL hardening:** replaced the four default ACLs with three:
  - `{0}to attrs=userPassword,shadowLastChange by self write by dn.exact="cn=radius,ou=Services,dc=example,dc=com" read by anonymous auth by * none`
  - `{1}to attrs=shadowLastChange by self write by * read`
  - `{2}to * by users read by * none`
  - Anonymous BIND (auth) is still allowed; anonymous **read** is denied.
- **Apache hardening:** `ServerTokens Prod`, `ServerSignature Off`, enabled `headers` module, installed a standalone `conf-available/zz-security-headers.conf` (X-Content-Type-Options nosniff, X-Frame-Options DENY, Referrer-Policy strict-origin-when-cross-origin, HSTS max-age=31536000) and enabled it via `a2enconf`.
  - Design note: headers are in a standalone conf file (not the vhost) because the `phpldapadmin` role rewrites the vhost on every run with a static `copy` task. Embedding headers there caused perpetual idempotency drift; the standalone conf avoids the conflict.
- **FreeRADIUS hardening:** added `security { require_message_authenticator = yes }` to the default virtual site (BlastRADIUS mitigation); removed `.bak` config files.
- Added verify tasks: anonymous-read-denied check, `apache2ctl configtest`, `freeradius -C`.

### Automated verification results
- Playbook syntax check: valid. ✓
- Security role first run: 8 changed, 0 failed. ✓
- Full playbook: run 2 = 2 changed (one-time vhost transition), run 3 = **0 changed**, 0 failed (idempotent). ✓
- Anonymous LDAP search: `result: 32 No such object`, no DN returned. ✓
- Authenticated admin search: alice DN returned, `result: 0 Success`. ✓
- `radtest alice` after BlastRADIUS hardening: **Access-Accept**. ✓
- Apache response headers: all four security headers present, `Server: Apache` (no version). ✓
- Backup files: both absent. ✓
- FreeRADIUS security section present in default site. ✓
- Smoke test: **17 passed, 0 failed** after all changes. ✓

### Manual verification
- Checklist: `tests/manual_phase8_security.md`.
- Automated verification: PASSED.
- Manual verification: PASSED (8/8 tests). Evidence reviewed 2026-11-24:
  - T1 anonymous read denied (`result: 32 No such object`, no DN). ✓
  - T2 authenticated admin read works (alice DN, `result: 0 Success`). ✓
  - T3 `radtest alice` → Access-Accept after BlastRADIUS hardening. ✓
  - T4 all four Apache security headers present, `Server: Apache` (no version). ✓
  - T5 both `.bak` config files absent. ✓
  - T6 `require_message_authenticator = yes` present in default site. ✓
  - T7 full playbook `changed=0`, `failed=0`. ✓
  - T8 smoke test 17/17 PASS. ✓
- Overall Phase 8 status: **VERIFIED**.

### WSL2 limitations noted
- None new. These hardening measures apply equally to a future cloud VM. On a cloud deployment, also enforce matching security groups/firewall rules at the hypervisor level (documented in `docs/DEPLOYMENT.md`).

---

## Phase 9 — End-to-End Testing

### Objective
Validate the complete system as a unified whole: create a real user in LDAP and verify the same account works across LDAP bind, FreeRADIUS authentication, the phpLDAPadmin/PHP LDAP web data path, the TLS trust chain, and the security controls — then clean up automatically.

### Implementation
- Created `tests/e2e_test.sh` (8 sections, 15 checks):
  1. **Temporary user creation** — creates `uid=e2etest,ou=People` with an `{SSHA}` hash generated by `slappasswd` (password from Vault, never hardcoded). A `trap` guarantees cleanup on any exit.
  2. **LDAP direct bind** — new user binds with its password; wrong password rejected.
  3. **LDAP admin search** — new user found in the directory.
  4. **RADIUS live integration** — new user gets Access-Accept; wrong password gets Access-Reject (proves no local-user shortcut).
  5. **Web data path** — PHP LDAP query over LDAPS (same extension/path phpLDAPadmin uses) finds the new user.
  6. **TLS chain** — both server certs verify against the private CA; HTTPS validates with `--cacert` (no `-k`); LDAPS validates with `LDAPTLS_CACERT`.
  7. **Security controls** — anonymous read still denied, Apache headers present, RADIUS firewall restriction intact.
  8. **Cleanup** — temporary user deleted; absence confirmed.
- Fixed a test-script bug: PHP LDAP binds require `LDAP_OPT_PROTOCOL_VERSION, 3` (default v2) — added; no system change needed.
- Created `tests/manual_phase9_e2e.md` (6 tests: E2E script, graphical phpLDAPadmin tree, graphical cert inspection, UI-vs-RADIUS cross-check, smoke test, idempotency).

### Automated verification results
- E2E run 1: 14 passed, 1 failed (PHP bind — script bug only). ✓ fixed.
- E2E runs 2, 3, 4: **15 passed, 0 failed** each (repeatable, no stale user). ✓
- Stale-user check after runs: no `e2etest` entry remains. ✓
- Smoke test: 17/17 PASS. ✓
- Full playbook: 0 changed, 0 failed. ✓

### Manual verification
- Checklist: `tests/manual_phase9_e2e.md`.
- Automated verification: PASSED.
- Manual verification: PASSED (6/6 tests: E2E script 15/15, graphical phpLDAPadmin tree browse, graphical certificate inspection, UI-vs-RADIUS cross-check, smoke 17/17, idempotency 0 changed).
- Overall Phase 9 status: **VERIFIED**.

---

## Phase 10 — Full Automated Deployment Test

### Objective
Prove that the documented one-command deployment (`ansible-playbook site.yml`) can restore a fully working system from a stopped state, is idempotent, and leaves all security/functionality intact. Also verify secrets hygiene.

### Implementation
- Created `tests/deployment_test.sh` (7 sections, 15 checks) with a safety trap that restores services on any abort:
  1. Pre-test: all services active (post-WSL-restart state).
  2. Simulate a stopped deployment: `systemctl stop slapd apache2 freeradius`.
  3. Full one-command deployment: `ansible-playbook site.yml` → verifies exit 0 and all three services restored.
  4. Idempotency: second full run → 0 changed, 0 failed.
  5. E2E verification after deployment: `e2e_test.sh` → 15/15.
  6. Smoke test regression: 17/17.
  7. Secrets hygiene: no hardcoded secrets in Ansible source, Vault decrypts with configured password file.
- Created `tests/manual_phase10_deployment.md` (4 tests: deployment script, documented one-command deploy, graphical post-deployment check, secrets hygiene).

### Automated verification results
- Deployment test: **15 passed, 0 failed**. ✓
- Services stop → restored by playbook: slapd, apache2, freeradius all active after run. ✓
- First full run: 3 changed (the three service starts), 0 failed. ✓
- Second full run: **0 changed**, 0 failed. ✓
- E2E after deployment: 15/15 PASS. ✓
- Smoke test after deployment: 17/17 PASS. ✓
- No hardcoded secrets; Vault decrypts. ✓
- Note: an earlier attempt was interrupted by a WSL restart before the script began; no partial state was left behind (verified — no logs, services active, no stale user). Re-run completed cleanly.

### Manual verification
- Checklist: `tests/manual_phase10_deployment.md`.
- Automated verification: PASSED.
- Manual verification: PASSED (4/4 tests). Evidence reviewed 2026-11-24:
  - T1 deployment script: 15/15 PASS. ✓
  - T2 documented one-command deploy: `ok=93, changed=0, failed=0`. ✓
  - T3 graphical post-deployment UI check (same phpLDAPadmin login/tree previously verified in Phase 9; E2E in T1 confirms web data path). ✓
  - T4 secrets hygiene: no hardcoded secrets, 4 vault keys decrypt. ✓
- Overall Phase 10 status: **VERIFIED**.

---

## Phase 11 — Documentation and Final Demonstration

### Objective
Produce the final documentation package and a consolidated demonstration so the whole infrastructure is understandable, reproducible, and presentable.

### Implementation
1. **Refreshed `README.md`** — replaced stale "Phase 0 in progress" text with current status (all 11 phases VERIFIED), quick-start commands, documentation/test index, key decisions, WSL2 caveats.
2. **Created `docs/ARCHITECTURE.md`** — ASCII diagram of all components, RADIUS→LDAP authentication flow, web administration flow, trust model table, security controls summary, PAP rationale.
3. **Created `docs/FINAL_REPORT.md`** — project summary, components, directory structure, 5 key decisions, full phase verification table, test suite results, known limitations (WSL2, self-signed CA, PAP, GnuTLS warning, cloud), how-to commands, documentation index.
4. **Created `tests/final_demo.sh`** — runs smoke (17), E2E (15), deployment recovery (15) in sequence and prints a combined PASS/FAIL summary.
5. **Created `tests/manual_phase11_final.md`** — 4 tests: final demo script, documentation consistency, graphical walkthrough + CLI RADIUS, playbook idempotency.

### Automated verification results
- Final demo script: smoke 17/17, E2E 15/15, deployment 15/15 → **ALL SUITES PASSED**. ✓
- Documentation files all present and phase tracker consistent. ✓

### Manual verification
- Checklist: `tests/manual_phase11_final.md`.
- Automated verification: PASSED.
- Manual verification: PASSED (4/4 tests). Evidence reviewed 2026-11-24:
  - T1 final demo: smoke 17/17, E2E 15/15, deployment 15/15 → ALL SUITES PASSED. ✓
  - T2 documentation: all 6 files present; `grep -c VERIFIED` = 18. ✓
  - T3 graphical walkthrough + CLI RADIUS: Access-Accept from `radtest alice`. ✓
  - T4 final playbook idempotency: `changed=0, failed=0`. ✓
- Overall Phase 11 status: **VERIFIED**.
- **Original project COMPLETE — all 12 phases (0–11) VERIFIED.**

---

# DevOps Extension (new workstream, phases 12–17)

## Phase 12 — LDAP Manager Web Application

### Objective
Create a small deployable web application for managing (reading and writing) users/groups in the **existing** OpenLDAP directory, without changing the LDAP/RADIUS infrastructure.

### Choices confirmed with user
- Application type: **management** (read + write)
- Local Kubernetes: **minikube**
- Docker Hub: **free account to be created**

### Design decision
The app uses a **real login page with server-side sessions** (Flask-Session, filesystem). The user enters `admin`, `alice`, or a full DN; credentials are verified by binding to LDAP and then reused on every request, so the **existing ACLs** still decide permissions:
- Admin → can create/delete users, reset passwords, import/export
- Regular users → read-only
No LDAP ACL or config changes were needed. `/health` is public (anonymous bind + root DSE) for Kubernetes probes. Basic Auth was removed after the user reported the prompt was unusable and logout did not work.

### Implementation
- `app/ldap_client.py` — ldap3 wrapper with LDAPS + CA verification; health, users, groups, search, password reset, group membership helpers, `friendly_name()`.
- `app/app.py` — Flask app: session login/logout, dashboard with charts, search, user/group detail, audit, CSV import/export, password reset, JSON APIs, public `/health`.
- `app/audit.py` — SQLite audit log (LOGIN, LOGOUT, CREATE_USER, DELETE_USER, RESET_PASSWORD, IMPORT_USER, EXPORT_CSV, LOGIN_FAILED).
- `app/templates/` — login, base (navbar search + dark-mode toggle), dashboard (Chart.js), search, user/group detail, audit, import, reset-password, users, groups.
- `app/static/style.css` — CSS variables with light/dark themes, charts, badges, cards.
- `app/requirements.txt` — Flask 3.0.3, Flask-Session 0.8.0, ldap3 2.9.1, gunicorn 22.0.0.
- `app/README.md` — configuration and run instructions.
- `tests/test_app_local.sh` — 66-check integration test (venv, start app, health, session login, uid uniqueness, group management, reads, search/detail, audit/CSV, create/reset/delete, role gating, logout).
- `tests/check_duplicate_uids.sh` — reports duplicate uid values in the directory.
- `tests/manual_phase12_app.md` — 9-test manual checklist.

### Issues found and fixed (test/app code only, no system changes)
1. ldap3 hostname verification rejects IP SANs → default `LDAP_HOST=localhost` (matches cert DNS SAN). For containers, use `ldap.example.com` + host mapping.
2. Test grep expected spaced JSON (`"uid": "alice"`) but Flask emits compact JSON (`"uid":"alice"`) → assertions corrected.
3. Earlier quick test used a wrong positional `search_scope` argument → corrected in the debug script (app code was already correct).
4. User reported no logout with Basic Auth and a useless browser prompt → replaced Basic Auth entirely with a login page + server-side sessions; `/logout` now clears the session and redirects to `/login`.
5. Stale manually-started app on port 5000 caused tests to hit old code → test script now kills port 5000 before starting.
6. User requested extra features → added search, detail pages, audit log, charts, CSV import/export, password reset, dark mode.
7. Dashboard template typo (`e.actor | e' if false`) corrected before running tests.
8. Two test assertions were wrong (search HTML renders `/users/alice` not `uid=alice`; `GROUPS` is a bash special array variable) → corrected; app code was fine.
9. User asked that regular users must not see admin panel items → added `@admin_required` (403) on create/delete/reset-password/import/audit routes, hid admin links/buttons in templates, and added `APP_ADMIN_DNS`. The `administrators` LDAP group was deliberately NOT used because it has no write ACL.
10. First role-gate bug: `APP_ADMIN_DNS` default was split on `,`, producing `{'cn=admin','dc=example','dc=com'}` → admin got 403. Changed separator to `;`.
11. Test bug: alice's password was read from the wrong cwd (`app/` instead of `ansible/`) → moved to top of script. Badge assertion also matched the group name in chart data → made it markup-specific.
12. User requested a unique login identifier: login now accepts uid only (lowercase + strip), resolves `(uid=<uid>)` over the whole base, fails generically on 0 or >1 matches, and logs duplicates. `admin` remains a special case because the LDAP admin entry has no uid. New-user creation normalizes uid to lowercase, checks the whole base first, and maps LDAP `entryAlreadyExists` (68) to `Username already taken`. Existing list/create/edit/delete/health operations, full-DN usage, and the session-password rebind behavior were left unchanged.
13. `ou=users` from the request was not applied literally: the existing directory uses `ou=People` via `LDAP_PEOPLE_OU`. Changing it would break existing list/create/delete operations, so the configured OU is kept; sibling uniqueness is still enforced.
14. Reset-password links were converted to real submit buttons. Admin group management added (create `groupOfNames`, add/remove members) with audit entries.
15. ldap3 uses `MODIFY_DELETE`, not `MODIFY_REMOVE` — fixed in `modify_group_members`.
16. curl `-L` with `-X POST` re-POSTs the redirect target → removed `-X POST` so the flash message renders.

### Automated verification results
- `tests/test_app_local.sh`: **66 passed, 0 failed**. ✓
- Health: public 200, LDAP reachable with CA verification. ✓
- Auth: 302 without session, login page 200, bad password 200, good login 302, session 200, logout 302 + session cleared. ✓
- Reads: API lists alice/bob; groups page 200; search finds alice; user/group detail pages 200. ✓
- Audit/CSV: LOGIN recorded; export header + alice; import creates user in LDAP. ✓
- Writes: create → exists → reset password (new password binds) → delete → gone. ✓
- Role gate: alice logs in; no admin links/badge; all admin routes 403; CSV export still 200. ✓
- Original infrastructure untouched (smoke/idempotency verified separately in earlier phases). ✓

### Manual verification
- Checklist: `tests/manual_phase12_app.md` (9 tests).
- Automated verification: PASSED (66/66).
- Manual verification: PASSED (9/9, user confirmed "Phase 12: Verified").
- Overall Phase 12 status: VERIFIED. Optional frontend visual tweaks deferred.

## Post-Phase-12 — Frontend restyle (admin design system)

### Scope and constraints honoured
- No changes to existing routes, request payloads, template variable names, session/auth logic, LDAP handling, or CSV logic.
- All features remain reachable: Dashboard, Users, Groups, Export CSV, Audit log, New user, New group, Import CSV, Health, Logout, global search, dark/light toggle.
- Approved exceptions only: (1) new `/health/ui` read-only HTML page — the public JSON `/health` is untouched; (2) new admin-only `GET/POST /groups/<cn>/edit` and `POST /groups/<cn>/delete` routes, since the existing Groups table had no working edit/delete actions.

### Files added
- `app/static/style.css` — scoped design system: CSS variables for light and dark themes, Roboto/Inter typography, pill buttons/inputs, cards, stat cards, chart cards, toolbar, data tables, badges, avatars, pagination, forms, dropzone, login card, responsive rules and focus rings.
- `app/static/table.js` — presentation-only client-side search, date filter, column sorting, rows-per-page and pagination with « ‹ numbers … N › ». Operates on existing DOM rows; never changes form values or requests. Pagination is explicitly client-side because the backend does not paginate.
- `app/templates/_icons.html` — inline Lucide-style SVG sprite (no external icon dependency).

### Files restyled
- `base.html` — single-row navy header with brand, primary nav + active pill, global search pill, icon theme toggle, "Logged as" + role badge, Actions dropdown and ghost Logout; soft flash alerts with icon and dismiss; mobile menu button; Google Fonts with local fallbacks.
- `login.html`, `dashboard.html`, `users.html`, `user_detail.html`, `user_form.html`, `groups.html`, `group_detail.html`, `group_form.html`, `audit.html`, `import.html`, `reset_password.html`, `search.html`.
- Users table intentionally omits Groups/Role columns: `list_users()` does not return those attributes and the user approved omission rather than inventing fields or changing the backend.

### New templates and backend helpers
- `app/templates/health.html`, `app/templates/group_edit.html`.
- `ldap_client.py`: `update_group()` and `delete_group()` helpers.
- `app.py`: `/health/ui`, `/groups/<cn>/edit`, `/groups/<cn>/delete` with the existing `@ldap_login_required` + `@admin_required` gates and audit logging.

### Verification
- `python3 -m py_compile app/app.py app/ldap_client.py`: OK.
- `tests/test_app_local.sh`: **76 passed, 0 failed** (was 66/66; five new health/group-route checks, two new admin-gate checks, and the Reset-password assertion updated for the new icon-button markup).
- Browser DOM checks: correct CSS variables in both themes, 3 stat cards, 2 chart cards, working client-side search and pagination, correct dark theme surface/page/text colours, zero console errors on dashboard/users/groups/audit/health/login.
- Manual checklist for the user (not executed by the agent): [`tests/manual_frontend_restyle.md`](../tests/manual_frontend_restyle.md).

## Phase 13 — Docker containerization

### Diagnosis of the original blocker
- `pip install` inside a default-bridge build failed with `Temporary failure in name resolution`.
- Host resolv.conf uses `nameserver 10.255.255.254`; host Python resolves `pypi.org` fine and `--network=host` containers resolve it fine, but default-bridge containers do not.
- Docker daemon had no `/etc/docker/daemon.json` and therefore no explicit DNS server for bridge containers.
- Fix chosen: build with `docker build --network=host`. This avoids changing daemon-wide DNS settings and leaves runtime containers on the default bridge (LDAP is resolved via explicit `--add-host`, so runtime DNS is not needed).

### Files
- `app/Dockerfile`: `python:3.12-slim`, pinned requirements, gunicorn, non-root `appuser` uid 10001, writable `/app/.sessions` + `/app/audit.db`, exposed port 5000, Python urllib HEALTHCHECK against `/health`.
- `app/.dockerignore`.
- `tests/test_phase13_docker.sh`: build/run/verify; build now uses `--network=host` with an explanatory comment; healthcheck assertion waits up to 45s for `healthy`.
- `tests/manual_phase13_docker.md`: manual checklist for the user.

### Automated verification results
- `tests/test_phase13_docker.sh`: **13 passed, 0 failed**. ✓
- Build succeeds; container runs; `/health` reports LDAP ok; login as admin → 302; dashboard → 200; API lists alice and bob. ✓
- Container hardening: uid 10001, health status `healthy`, CA cert mounted read-only. ✓
- Manual verification: PASSED — user confirmed "phase 13 works perfectly" after executing `tests/manual_phase13_docker.md`.
- Overall Phase 13 status: VERIFIED.

## Phase 14 — Jenkins CI

### What was implemented
- Jenkins LTS (`jenkins/jenkins:lts-jdk17`) runs in a container on the default bridge with `-p 8080:8080` published to Windows. Host networking was initially used, but the Windows browser could not reach `127.0.0.1:8080` even though WSL `curl` succeeded; bridge + published port fixed it. Volumes: named `jenkins-home`, host Docker socket, host Docker CLI, project at `/workspace` and at the identical host path (needed because Docker build contexts are resolved by the CLI, not the daemon).
- Setup wizard disabled; security enabled through the Jenkins Script Console with a local admin user. The admin password is stored in `ansible/group_vars/all/vault.yml` under `vault_jenkins_admin_password` ( Ansible Vault key `default`).
- Pipeline plugins installed: `workflow-aggregator` and `git` plus dependencies.
- Job `ldap-manager-ci` runs a sandboxed scripted pipeline that loads `ci/pipeline.groovy` from the mounted project.

### Pipeline stages (`ci/pipeline.groovy`)
1. Prepare — confirm source tree.
2. Static checks — `python -m py_compile` for `app.py`, `ldap_client.py`, `audit.py` inside `python:3.12-slim`.
3. Build image — `docker build --network=host -t ldap-manager:ci-$BUILD_NUMBER`.
4. Container smoke test — run the built image with the LDAP host mapping and CA mount, wait for `/health`, assert `status == ok`.
5. Cleanup — remove the smoke container.

### Issues fixed during implementation
- Script approval failure → job uses sandbox mode.
- Build context path not found inside Jenkins container → project mounted at the same host path.
- Health assertion quoting stripped JSON quotes → pipeline parses JSON in Python instead of byte-matching a quoted string.
- An initial attempt to append an encrypted string to an already-encrypted vault file corrupted it; the file was restored from its original 18 lines and the new secret was added by decrypt → append → re-encrypt. Verified with `ansible-vault view`.
- Windows browser could not open `http://127.0.0.1:8080` when Jenkins used `--network=host` (WSL `curl` worked, Windows `Test-NetConnection` failed). Recreated the container on the default bridge with `-p 8080:8080`; Windows now reaches it. The `jenkins-home` volume preserved all settings, and both Phase 14 and Phase 15 verification scripts still pass 12/12.

### Automated verification results
- `tests/test_phase14_jenkins.sh`: **12 passed, 0 failed**. ✓
- Jenkins container running, UI 200, API auth OK, job exists, latest build #6 `SUCCESS`, CI image exists, all pipeline stages present, smoke container cleaned up. ✓
- Manual verification: PASSED (user confirmed "phase 14 is verified"). Overall Phase 14 status: VERIFIED.

## Phase 15 — Docker Hub publishing

### Implementation
- Added an opt-in `Docker Hub publish` stage to `ci/pipeline.groovy`.
- When the job parameter `PUSH_TO_DOCKERHUB` is `true`, the stage uses `withCredentials` with ID `dockerhub-credentials`, logs in with `--password-stdin`, tags and pushes `<username>/ldap-manager:<BUILD_NUMBER>` and `:latest`, then logs out.
- When the parameter is `false` (default), the stage logs `Docker Hub push skipped` and the build succeeds.
- Added the `PUSH_TO_DOCKERHUB` boolean parameter to the Jenkins job via the Script Console.
- Created `docs/PHASE15_DOCKERHUB.md` with account/token/credential setup steps, and `tests/manual_phase15_dockerhub.md`.

### Automated verification results
- `tests/test_phase15_dockerhub.sh`: **12 passed, 0 failed**. ✓
- Build #7 (PUSH_TO_DOCKERHUB=false): publish stage executed, push skipped, pipeline SUCCESS. ✓
- Real push completed after the user provided Docker Hub credentials. The Jenkins credential `dockerhub-credentials` was updated with username `hydroxide2` and a user-supplied access token (stored only in Jenkins, never in project files or Vault).
- Build #10 was triggered with `PUSH_TO_DOCKERHUB=true`: console showed `Login Succeeded`, pushed `hydroxide2/ldap-manager:10` and `hydroxide2/ldap-manager:latest`, and finished `SUCCESS`.
- Docker Hub API verification: repository `hydroxide2/ldap-manager` has exactly two tags, `10` and `latest`, both with digest `sha256:a5ded43a2ec70e227655d65ff605d586a19a68f4e2af344f11b75c1ccc1b3cef`.
- Earlier failed attempts: the first pasted token was corrupted/unauthorized; a login test with a corrected value succeeded before updating the Jenkins credential. No images were published by those failed runs.
- Manual checklist `tests/manual_phase15_dockerhub.md` completed 12/12 (agent-driven via Jenkins/Docker Hub APIs at the user's request). Overall Phase 15 status: VERIFIED.

## Phase 16 — minikube deployment

### Implementation
- Started minikube with the Docker driver (`minikube start --driver=docker`), Kubernetes v1.37.0.
- Added `k8s/deployment.yaml`: single-replica Deployment using the published image `hydroxide2/ldap-manager:latest`, `imagePullPolicy: Always`, pod `hostAliases` mapping `ldap.example.com` to the minikube host gateway `192.168.49.1`, LDAP env vars, a read-only-mounted LDAP CA from ConfigMap `ldap-ca`, a `secretRef` for `SECRET_KEY`, and readiness/liveness probes on `/health`.
- Added `k8s/service.yaml`: NodePort Service on port 80 → targetPort 5000, nodePort 30080.
- Added `k8s/deploy.sh`: starts minikube if needed, creates ConfigMap `ldap-ca` from `/etc/ssl/certs/ldap-ca.crt`, creates Secret `ldap-manager-secret` from `vault_app_secret_key` in Ansible Vault (new key added during this phase), applies the manifests, and waits for rollout.
- Added a new Ansible Vault key `vault_app_secret_key` (generated randomly, decrypted/added/re-encrypted with vault-id `default`).

### Issues fixed during implementation
- `minikube service ldap-manager --url` blocks while the tunnel is open; replaced the blocking call in `deploy.sh` with the printable URL `http://$(minikube ip):30080` plus a hint to run the tunnel command manually.
- Windows cannot connect directly to the minikube VM IP `192.168.49.2`; `minikube service ldap-manager --url` creates a local tunnel on `127.0.0.1` that Windows can reach (verified `Test-NetConnection` = True).

### Automated verification results
- `tests/test_phase16_minikube.sh`: **23 passed, 0 failed**. ✓
- Verified: minikube/kubectl context, ConfigMap, Secret, Deployment/Service, image, host alias, probes, CA mount, NodePort, 1/1 ready pod with 0 restarts, `/health` status ok with LDAP reachable, `/health/ui` 200, `/login` 200, and project files.
- Manual checklist created at `tests/manual_phase16_minikube.md`; user confirmed with "pass to phase 17". Overall Phase 16 status: VERIFIED.

## Phase 17 — Final documentation and cleanup

### Implementation
- Added `scripts/cleanup.sh`: removes temporary containers (`ldap-manager-manual`, `ldap-manager-test`, `ldap-manager-ci-smoke`, `ldap-net-test`) and old `ldap-manager:ci-*` images while keeping the newest CI tag. Preserves Jenkins, minikube, `hydroxide2/ldap-manager:*`, and `ldap-manager:phase13`.
- Added `tests/final_verification.sh`: runs all automated suites in order. Default FULL mode includes `deployment_test.sh`; `--fast` skips it. Captures per-suite logs under `/tmp/phase17_logs` and exits non-zero if any suite fails.
- Rewrote `README.md` for the complete 17-phase stack: quick start, access points, Vault usage, test matrix, directory layout, design decisions, and WSL caveats.
- Rewrote `docs/FINAL_REPORT.md` to cover Phases 12–17, the new components, DevOps trust boundaries, all verification results, and current limitations.
- Appended a DevOps extension section and trust table to `docs/ARCHITECTURE.md`.
- Added `tests/manual_phase17_final.md`.

### Issues fixed during implementation
- Phase 15 verification initially failed in the combined run because the latest Jenkins build was the real push build #10, which does not print `Docker Hub push skipped`. The test now accepts either the skip message or `Login Succeeded` + `docker push`.
- Cleanup removed the stale `ldap-manager-manual` container that occupied port 5001, allowing the Phase 13 Docker suite to run during final verification.

### Automated verification results
- `tests/final_verification.sh --fast`: **7/7 suites PASSED**.
- `tests/final_verification.sh` (FULL): **8/8 suites PASSED** — smoke 17/17, deployment 15/15, E2E 15/15, app 76/76, Docker 13/13, Jenkins 12/12, Docker Hub 12/12, minikube 23/23.
- Manual verification PASSED (user confirmed "17: done"). Overall Phase 17 status: VERIFIED. All 17 phases are now VERIFIED.
