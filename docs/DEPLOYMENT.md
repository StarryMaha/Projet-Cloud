# Deployment Guide

## Overview

This project deploys a centralized user management stack: OpenLDAP (directory), phpLDAPadmin (web admin UI), FreeRADIUS (network authentication), with TLS, UFW firewall, and Ansible automation.

All components are installed and configured by a single Ansible playbook (`site.yml`). Secrets are stored in Ansible Vault.

## One-command deployment

From WSL Ubuntu:

```bash
cd "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/ansible"
ansible-playbook site.yml
```

The playbook is fully idempotent — a second run reports `changed=0`.

### Verify deployment

```bash
bash "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/tests/smoke_test_all.sh"
# Expected: RESULT: 17 passed, 0 failed
```

## Ansible structure

```
ansible/
├── ansible.cfg                  # local inventory, local connection, vault password file
├── site.yml                     # main playbook — runs all roles in order
├── inventory/
│   ├── hosts.yml                # WSL2 inventory (active)
│   └── hosts.cloud.yml.example  # cloud VM inventory template
├── group_vars/all/
│   ├── all.yml                  # non-secret config variables
│   └── vault.yml                # ENCRYPTED secrets
├── .vault_pass.txt              # vault decryption key (gitignored — NEVER commit)
└── roles/
    ├── common/       # Phase 1: packages, sudoers, UFW, WSL settings
    ├── openldap/     # Phase 2: slapd, TLS certs, LDAPS/StartTLS, password policy
    ├── ldap_init/    # Phase 3: OUs, users, groups, service account, ACL
    ├── phpldapadmin/ # Phase 4: Apache, PHP, phpLDAPadmin, web TLS, HTTP→HTTPS
    ├── freeradius/   # Phases 5–6: RADIUS server, clients, LDAP module, PAP auth
    ├── tls/          # reserved (TLS handled inside openldap/phpldapadmin)
    └── security/     # reserved for Phase 8
```

### Role order (in `site.yml`)

1. `common` — baseline packages, passwordless sudo, UFW rules
2. `openldap` — LDAP server + TLS certificates
3. `ldap_init` — directory structure and test data
4. `phpldapadmin` — web UI
5. `freeradius` — RADIUS server + LDAP integration

## Secret management

All passwords live in `group_vars/all/vault.yml` (encrypted with Ansible Vault). The decryption key is `.vault_pass.txt` (gitignored).

Keys stored in Vault:
- `vault_ldap_admin_password` — LDAP admin (`cn=admin,dc=example,dc=com`)
- `vault_test_user_password` — test users alice/bob
- `vault_radius_service_password` — LDAP service account (`cn=radius`)
- `vault_radius_client_secret` — RADIUS shared secret for localhost client

To view a secret:

```bash
cd "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/ansible"
ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt
```

To edit secrets:

```bash
ansible-vault edit group_vars/all/vault.yml --vault-password-file .vault_pass.txt
```

**Never** put plaintext passwords in `all.yml`, role defaults, or any committed file.

## WSL2 → Cloud VM migration

The deployment is designed to be portable. To move to a real cloud VM (Ubuntu 24.04):

1. **Copy the cloud inventory template:**
   ```bash
   cp inventory/hosts.cloud.yml.example inventory/hosts.yml
   ```

2. **Edit `inventory/hosts.yml`:**
   - Set `ansible_host` to the VM's IP address
   - Set `ansible_user` to your SSH username
   - Set `ansible_ssh_private_key_file` to your SSH key path
   - Keep `common_is_wsl: false` (skips WSL-specific config)

3. **Ensure passwordless sudo on the VM** for the Ansible user (or configure a vaulted `ansible_become_password`).

4. **Open cloud security group rules** matching the UFW rules (LDAP 389/636 from private ranges, web 80/443 from private ranges, RADIUS 1812/1813 from localhost only — do NOT expose RADIUS publicly).

5. **Update TLS SANs** in `group_vars/all/all.yml` (`tls_cn`, and the `openldap_tls_san_*` / web SAN variables in role defaults) to include the VM's hostname/IP.

6. **Run the playbook:**
   ```bash
   ansible-playbook site.yml
   ```

7. **Verify:** run the smoke test (adjust URLs/addresses for the VM).

### What changes between WSL2 and cloud

| Setting | WSL2 (current) | Cloud VM |
|---------|----------------|----------|
| `ansible_connection` | `local` | `ssh` |
| `ansible_host` | `127.0.0.1` | VM IP |
| `common_is_wsl` | `true` | `false` |
| `/etc/wsl.conf` | managed | skipped |
| Firewall | UFW only | UFW + cloud security group |
| Cert SANs | localhost/127.0.0.1 | VM hostname/IP |

## WSL2-specific notes

- Services are reachable from Windows via `https://localhost/` (WSL2 port forwarding).
- Self-signed certificates cause browser warnings unless the project CA (`/etc/ssl/certs/ldap-ca.crt`) is imported into Windows trust store.
- UFW is defense-in-depth on WSL2 (NAT'd network); it is not the only barrier.
- `/tmp` is cleared on WSL restart — all Ansible-generated intermediates now live in `/etc/ssl/`.

## Useful commands

```bash
# Full deploy / re-deploy
ansible-playbook site.yml

# Deploy with tags only
ansible-playbook site.yml --tags common
ansible-playbook site.yml --tags openldap
ansible-playbook site.yml --tags freeradius

# Syntax check
ansible-playbook --syntax-check site.yml

# Show all Vault secrets
ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt

# Restart all services
sudo -n systemctl restart slapd apache2 freeradius
```
