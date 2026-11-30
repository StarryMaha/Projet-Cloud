# Centralized User Management Infrastructure

A complete, automated identity and authentication stack originally built and verified on **WSL2 Ubuntu 24.04 LTS**, now running in an **Ubuntu VirtualBox VM named `cloud`**, extended with a web management app, Docker packaging, Jenkins CI, Docker Hub publishing, and a local minikube deployment.

- **OpenLDAP** — central directory (`dc=example,dc=com`)
- **FreeRADIUS 3.2.5** — AAA, authenticating against LDAP over LDAPS
- **phpLDAPadmin** — graphical LDAP administration over HTTPS
- **Ansible** — one-command, idempotent deployment with Vault-managed secrets
- **TLS** — private CA issuing certs for LDAP and web
- **UFW** — host firewall with private-network-only rules
- **LDAP Manager Flask app** — read/write user and group management with per-user LDAP rebind
- **Docker / Jenkins / Docker Hub / minikube** — build, test, publish, and run pipeline

**Status:** All **17 phases VERIFIED**. Final verification: **8/8 suites PASSED**. Running in the Ubuntu VM `cloud`.

---

## ▶ Tomorrow's demo — start here (Ubuntu VM)

The project no longer runs in WSL. It runs in the VirtualBox VM **`cloud`**.

1. Start the VM in VirtualBox (double-click **cloud**, wait for the Ubuntu screen).
2. On **Windows**, open PowerShell and paste:

   ```powershell
   ssh -i 'C:\Users\admin\.ssh\opencode_vm_ed25519' -p 2222 ubuntucloud@127.0.0.1
   ```

3. Inside the VM, paste **one** command:

   ```bash
   bash ~/centralized-user-management/scripts/demo_start_vm.sh
   ```

4. Wait for `READY`, then on Windows open:

   - Web app: `http://127.0.0.1:30080/login`
   - Health: `http://127.0.0.1:30080/health`
   - Jenkins: `http://127.0.0.1:8080`
   - phpLDAPadmin: `https://127.0.0.1:8443/` (after the SSH tunnel in the runbook)

No passwords to remember: read them from Ansible Vault when needed (see the runbook).

**Full copy-paste runbook:** `docs/UBUNTU_VM_RUNBOOK.md`
**What every tool does:** `docs/TOOLS_EXPLAINED.md`
**Exact words to say:** `docs/PRESENTATION_SCRIPT.md`

---

## Quick start (legacy WSL reference)

```bash
cd "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/ansible"

# Deploy / re-deploy the base infrastructure (idempotent)
ansible-playbook site.yml

# Run every automated verification suite
bash "../tests/final_verification.sh"          # full, includes service-restart test
bash "../tests/final_verification.sh" --fast   # skips deployment_test.sh

# Clean temporary containers and old CI images
bash "../scripts/cleanup.sh"
```

## Access points

| What | URL | Notes |
|---|---|---|
| phpLDAPadmin | `https://localhost/` | Accept self-signed cert warning; login DN `cn=admin,dc=example,dc=com` |
| Jenkins | `http://127.0.0.1:8080` | User `admin`; password from Vault key `vault_jenkins_admin_password` |
| LDAP Manager (local Python) | `http://127.0.0.1:5000/login` | uid-only login, e.g. `admin` or `alice` |
| LDAP Manager (Docker) | `http://127.0.0.1:5001/login` | `ldap-manager:phase13` image |
| LDAP Manager (minikube) | run `minikube service ldap-manager --url` then open the printed URL | Windows cannot reach the minikube VM IP directly |
| Docker Hub | `https://hub.docker.com/u/hydroxide2` | `ldap-manager:latest` and `:10` published |

Vault secrets:

```bash
cd "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/ansible"
ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt
```

---

## Documentation

| Document | Purpose |
|---|---|
| `docs/UNDERSTANDING_THE_PROJECT.md` | Plain-language guide — what the project is and how it executes |
| `docs/ARCHITECTURE.md` | Component diagrams, data flows, trust model, DevOps extension |
| `docs/DEPLOYMENT.md` | One-command deploy, Vault management, WSL→cloud migration |
| `docs/PROJECT_STATUS.md` | Phase-by-phase verification tracker (0–17) |
| `docs/IMPLEMENTATION_LOG.md` | Detailed implementation and verification journal |
| `docs/PHASE15_DOCKERHUB.md` | Docker Hub token and Jenkins credential setup |
| `docs/LIVE_DEMO_GUIDE.md` | Original WSL-flavoured live demo runbook (reference) |
| `docs/UBUNTU_VM_RUNBOOK.md` | **Start here tomorrow** — copy/paste runbook for the Ubuntu VM |
| `docs/TOOLS_EXPLAINED.md` | Plain-English explanation of every tool |
| `docs/PRESENTATION_SCRIPT.md` | Slide-by-slide script with exact words to say |
| `docs/FINAL_REPORT.md` | Final summary, decisions, limitations, results |

## Tests

| Test | Scope | Result |
|---|---|---|
| `tests/smoke_test_all.sh` | Fast regression across all base services | 17/17 |
| `tests/deployment_test.sh` | Service-stop → one-command recovery → idempotency | 15/15 |
| `tests/e2e_test.sh` | Temporary LDAP user → RADIUS → web → TLS → cleanup | 15/15 |
| `tests/test_app_local.sh` | Flask app, auth, admin gate, UI routes, health | 76/76 |
| `tests/test_phase13_docker.sh` | Docker build/run/health | 13/13 |
| `tests/test_phase14_jenkins.sh` | Jenkins container, job, successful build | 12/12 |
| `tests/test_phase15_dockerhub.sh` | Publish stage, credential ID, push/skip behaviour | 12/12 |
| `tests/test_phase16_minikube.sh` | Cluster objects, probes, LDAP reachability, endpoints | 23/23 |
| `tests/final_verification.sh` | Runs all of the above | 8/8 suites |
| `tests/manual_*.md` | Manual checklists for each phase (user-executed) | — |

## Directory layout

```
centralized-user-management/
├── ansible/                 # Playbook, inventory, Vault, roles
├── app/                     # Flask LDAP Manager + Dockerfile
├── ci/                      # Docker check Dockerfile (Jenkins pipeline is inline in the UI)
├── k8s/                     # minikube Deployment, Service, deploy.sh
├── scripts/                 # Helper scripts (cleanup.sh)
├── tests/                   # Automated suites + manual checklists
├── docs/                    # Documentation and logs
├── .gitignore
└── README.md
```

## Key design decisions

- **PAP over LDAPS** for FreeRADIUS — OpenLDAP stores `{SSHA}`; CHAP/MSCHAPv2 are incompatible.
- **No LDAP ACL changes** — the web app rebinds to LDAP as the logged-in uid on every request; LDAP ACLs remain the authorization layer.
- **Admin gate** — `APP_ADMIN_DNS` (default `cn=admin,dc=example,dc=com`); regular users get 403 and no admin links.
- **Secrets only in Ansible Vault / Jenkins credentials** — no plaintext passwords or tokens in source.
- **Jenkins pipeline is sandboxed** and stored inline in the Jenkins job configuration.
- **Docker Hub publishing is opt-in** via the `PUSH_TO_DOCKERHUB` boolean parameter.
- **minikube uses a host alias** `ldap.example.com → 192.168.49.1` so the pod reaches the existing LDAP server without changing LDAP config.

## WSL2 caveats

- Use `https://localhost/` from Windows for phpLDAPadmin; self-signed CA warning is expected.
- Jenkins uses bridge networking with `-p 8080:8080` because host networking was unreachable from the Windows browser.
- minikube's VM IP is not reachable from Windows; use `minikube service ldap-manager --url` to get a local tunnel URL.
- Docker builds use `--network=host` because the default bridge has no working DNS resolver for PyPI.
- AppArmor is inactive; UFW is defense-in-depth only.
- On a real cloud VM, enforce matching security groups and consider EAP-TTLS/PAP.

See `docs/FINAL_REPORT.md` for the complete summary.
