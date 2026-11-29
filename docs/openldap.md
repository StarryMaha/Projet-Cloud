# OpenLDAP Role Documentation

## Role: `ansible/roles/openldap`

Deploys and configures OpenLDAP 2.6 on Ubuntu 24.04.

### Variables (group_vars)
- `ldap_domain` (DNS domain, e.g. `example.com`)
- `ldap_organization`
- `ldap_base_dn` (e.g. `dc=example,dc=com`)
- `ldap_admin_dn`, `ldap_admin_password` (vault-backed)
- TLS settings under `tls_*` in `group_vars/all/all.yml`

### What it does
1. Installs `slapd`, `ldap-utils`, `python3-ldap`, `debconf-utils`.
2. Preseeds debconf (domain, organization, admin password, MDB backend).
3. Ensures slapd enabled/running.
4. Generates a self-signed CA and a server certificate (SANs: localhost, ldap.example.com, 127.0.0.1) if not present.
5. Sets file permissions and adds `openldap` to `ssl-cert` group.
6. Configures TLS attributes in `cn=config` (CA, cert, key — cert+key set together).
7. Enables LDAPS in `/etc/default/slapd`.
8. Adds CA to system trust store and updates CA certificates.
9. Configures `/etc/ldap/ldap.conf` (`TLS_CACERT`).
10. Fixes the base entry `o` attribute.
11. Verifies slapd active, admin bind (ldapwhoami), base DN query.

### Secrets
Stored in `group_vars/all/vault.yml` (Ansible Vault). Vault password in `ansible/.vault_pass.txt` (gitignored).

### Idempotency
Second run reports 0 changed.