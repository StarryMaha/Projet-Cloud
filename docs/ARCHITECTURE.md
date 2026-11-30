# Architecture

## Overview

```
                          ┌──────────────────────────────┐
                          │   Windows host / browser     │
                          │  https://localhost:443       │
                          └──────────────┬───────────────┘
                                         │ HTTPS (self-signed, private CA)
                                         ▼
┌─────────────────────────────────────────────────────────────────────────┐
│                          WSL2 Ubuntu 24.04 host                        │
│                                                                         │
│  ┌──────────────────────┐         ┌───────────────────────────────────┐ │
│  │ Apache 2 + PHP 8.3   │         │ FreeRADIUS 3.2.5                  │ │
│  │ phpLDAPadmin         │         │ UDP 1812 (auth) / 1813 (acct)     │ │
│  │ TCP 443 / redirect 80│         │ localhost only (UFW)              │ │
│  └──────────┬───────────┘         └──────────────┬────────────────────┘ │
│             │ PHP LDAP over LDAPS                │ LDAP module (LDAPS)  │
│             │ (cn=admin bind)                    │ (cn=radius bind)      │
│             ▼                                    ▼                      │
│  ┌─────────────────────────────────────────────────────────────────────┐ │
│  │ OpenLDAP (slapd) — dc=example,dc=com                               │ │
│  │ TCP 389 (StartTLS) / TCP 636 (LDAPS) / ldapi:/// (local)           │ │
│  │                                                                   │ │
│  │  ou=People    → uid=alice, uid=bob  (inetOrgPerson, {SSHA})        │ │
│  │  ou=Groups    → administrators, students (groupOfNames)           │ │
│  │  ou=Services  → cn=radius (service account)                        │ │
│  └─────────────────────────────────────────────────────────────────────┘ │
│                                                                         │
│  ┌─────────────────────────────────────────────────────────────────────┐ │
│  │ Private CA (/etc/ssl/certs/ldap-ca.crt)                            │ │
│  │ Signs: ldap-server.crt (LDAP/LDAPS), web-server.crt (HTTPS)         │ │
│  └─────────────────────────────────────────────────────────────────────┘ │
│                                                                         │
│  ┌─────────────────────────────────────────────────────────────────────┐ │
│  │ UFW: default deny in; allow loopback; LDAP/web from private ranges; │ │
│  │      RADIUS from 127.0.0.0/8 only                                  │ │
│  └─────────────────────────────────────────────────────────────────────┘ │
└─────────────────────────────────────────────────────────────────────────┘
```

## Authentication flow (RADIUS → LDAP)

```
RADIUS client (radtest / NAS)
    │  Access-Request (User-Password, Message-Authenticator required)
    ▼
FreeRADIUS default site
    │  authorize: LDAP module enabled
    │  LDAP binds to ldaps://127.0.0.1:636 as cn=radius (Vault password)
    │  Search: (uid=<username>) in dc=example,dc=com
    │  Retrieves userPassword ({SSHA}...) via control:Password-With-Header
    ▼
FreeRADIUS PAP module
    │  Compares supplied password against {SSHA} hash
    ▼
Access-Accept / Access-Reject
```

## Web administration flow

```
Browser → HTTPS (443) → Apache vhost → phpLDAPadmin (PHP 8.3)
    → PHP ldap extension → LDAPS 127.0.0.1:636 (CA verified)
    → cn=admin bind (password from Vault via config.php)
    → Browse / create / modify entries in dc=example,dc=com
```

## Trust model

| Component | Identity | TLS | Secret source |
|---|---|---|---|
| phpLDAPadmin | `cn=admin,dc=example,dc=com` | LDAPS + CA file | Ansible Vault |
| FreeRADIUS LDAP module | `cn=radius,ou=Services,...` | LDAPS + CA, `require_cert=demand` | Ansible Vault |
| RADIUS client | shared secret | Message-Authenticator required | Ansible Vault |
| HTTPS web | server cert `web-server.crt` | private CA | on disk (0640 key) |

## Security controls (Phase 8)

- Anonymous LDAP **bind** allowed; anonymous LDAP **read** denied (`by users read by * none`).
- Apache `ServerTokens Prod`, `ServerSignature Off`; security headers (nosniff, DENY framing, Referrer-Policy, HSTS).
- FreeRADIUS `require_message_authenticator = yes` (BlastRADIUS mitigation).
- Plaintext config backups removed.
- UFW restricts all services; no public exposure.

## Why PAP over LDAPS?

OpenLDAP stores passwords as `{SSHA}` — a salted, **one-way** hash. CHAP and MSCHAPv2 require the server to recover a plaintext or NT-form password, which is impossible with `{SSHA}`. PAP lets FreeRADIUS's `pap` module compare the supplied password against the retrieved hash. The password travels from the RADIUS client to FreeRADIUS protected by the RADIUS shared secret; the LDAP leg is LDAPS-encrypted. **Production upgrade path:** EAP-TTLS/PAP tunnels the PAP exchange inside TLS.

## DevOps extension (Phases 12–17)

```
Developer / UI user
       │
       ├── LDAP Manager app (Flask, gunicorn)
       │       │  uid/password from login form
       │       └── rebind to LDAPS as that uid on every request
       │              → OpenLDAP ACLs authorize reads/writes
       │
       └── Jenkins (Docker, port 8080 → Windows)
               │  inline pipeline script (Jenkins UI)
               ├── python -m py_compile
               ├── docker build --network=host → ldap-manager:ci-$BUILD_NUMBER
               ├── run container + /health smoke test (LDAP via --add-host)
               ├── optional withCredentials → docker login/push
               │       → Docker Hub: hydroxide2/ldap-manager:<N> and :latest
               └── cleanup smoke container

minikube (Docker driver, Kubernetes v1.37.0)
       │  Deployment pulls hydroxide2/ldap-manager:latest
       │  Secret: SECRET_KEY from Ansible Vault
       │  ConfigMap: ldap-ca.crt mounted read-only
       │  hostAliases: ldap.example.com → 192.168.49.1 (WSL host gateway)
       └── NodePort Service 30080 → pod:5000
              → readiness/liveness probes call /health
              → Windows reaches it via `minikube service ldap-manager --url`
```

### Trust boundaries

| Component | Identity / secret | Source |
|---|---|---|
| LDAP Manager app | logged-in uid password (server-side session only) | user login |
| App admin gate | `APP_ADMIN_DNS` | Vault-backed `SECRET_KEY` signs session |
| Jenkins | admin user | Vault key `vault_jenkins_admin_password` |
| Docker Hub publish | username + access token | Jenkins credential `dockerhub-credentials` |
| minikube app | `SECRET_KEY` | Kubernetes Secret from Vault |
| LDAP CA | private CA cert | ConfigMap from `/etc/ssl/certs/ldap-ca.crt` |

The base LDAP directory, ACLs, FreeRADIUS configuration, and UFW rules were not changed by the DevOps extension.

