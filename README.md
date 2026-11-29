# Centralized User Management

A complete identity and authentication stack, built and verified end to end:

- **OpenLDAP** — central user/group directory
- **FreeRADIUS** — network authentication against LDAP
- **phpLDAPadmin** — browser-based LDAP editor
- **Flask web app** — read/write user and group management
- **Ansible + Ansible Vault** — repeatable configuration and encrypted secrets
- **Docker / Docker Hub** — packaged and published application image
- **Jenkins** — CI pipeline with build, smoke test, and optional publish
- **minikube / Kubernetes** — local production-style deployment

**Status:** all 17 phases verified. Final verification: **8/8 suites passed**.

---

## How to run it

These instructions are generic: they work on a physical Ubuntu host, an Ubuntu
VirtualBox VM, or any Linux machine with systemd. No WSL-specific paths are used.

### 1. Prerequisites

- Ubuntu 24.04 (or similar Linux with `systemd`)
- `git`, `python3`, `pip`, `docker`, `ansible`
- A Vault password file (obtain it from the project owner — it is never committed)

### 2. Clone the project

```bash
git clone https://github.com/StarryMaha/Projet-Cloud.git
cd Projet-Cloud/centralized-user-management
```

### 3. Provide the secrets

Put the Vault password file at `ansible/.vault_pass.txt` and restrict it:

```bash
chmod 600 ansible/.vault_pass.txt
cd ansible
ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt
```

All passwords live only in Vault, Jenkins, or Kubernetes Secrets — never in
plain files, docs, or slides.

### 4. Configure the target host

Edit `ansible/inventory/hosts.yml` for your host/user, then install everything:

```bash
cd ansible
ansible-playbook site.yml \
  --extra-vars 'common_is_wsl=false common_sudo_user=<your-user> common_sudo_file=/etc/sudoers.d/90-<your-user>-nopasswd'
```

This installs and verifies LDAP, RADIUS, TLS, phpLDAPadmin, UFW, and the web app.

### 5. Run the web application

**Option A — Docker:**

```bash
cd app
docker build -t ldap-manager .
docker run --rm --network host ldap-manager
```

**Option B — minikube / Kubernetes:**

```bash
minikube start --driver=docker
bash k8s/deploy.sh
kubectl port-forward --address 0.0.0.0 service/ldap-manager 30080:80
```

### 6. Open the services

| Service | Default URL |
|---|---|
| Web app | `http://<host>:30080/login` |
| Health check | `http://<host>:30080/health` |
| Jenkins | `http://<host>:8080` |
| phpLDAPadmin | `https://<host>/` |

If you connect over SSH, forward ports locally, e.g.:

```bash
ssh -L 30080:127.0.0.1:30080 -L 8080:127.0.0.1:8080 -L 8443:127.0.0.1:443 <user>@<host>
```

Then use `http://127.0.0.1:30080/login` and `https://127.0.0.1:8443/`.

### 7. Verify

```bash
bash tests/demo_preflight.sh
bash tests/final_verification.sh --fast   # 7/7 suites
bash tests/final_verification.sh          # 8/8 suites
```

---

## Documentation

| File | Purpose |
|---|---|
| `docs/ARCHITECTURE.md` | Architecture and data flow |
| `docs/UBUNTU_VM_RUNBOOK.md` | Copy/paste walkthrough for an Ubuntu VM |
| `docs/TOOLS_EXPLAINED.md` | Plain-English explanation of every tool |
| `docs/PRESENTATION_SCRIPT.md` | Slide-by-slide demo script |
| `docs/LIVE_DEMO_GUIDE.md` | Live demo runbook with talking points |
| `docs/DEPLOYMENT.md` | Deployment details |
| `docs/IMPLEMENTATION_LOG.md` | Phase-by-phase implementation log |
| `docs/PHASE15_DOCKERHUB.md` | Docker Hub publishing |
| `docs/PROJECT_STATUS.md` | Project status |
| `docs/UNDERSTANDING_THE_PROJECT.md` | Beginner-friendly overview |
| `docs/FINAL_REPORT.md` | Final report, decisions, limitations, results |

---

## Security notes

- LDAP ACLs and directory structure were left standard; permission decisions stay in LDAP.
- The app re-binds to LDAP as the logged-in user on every request.
- Secrets live in Ansible Vault, Jenkins credentials, and Kubernetes Secrets only.
- TLS uses a locally generated CA shared by LDAP, FreeRADIUS, the app, and Kubernetes.

## Known limitations

- Self-signed certificates show a browser warning on first visit.
- RADIUS uses PAP over LDAPS because LDAP stores one-way password hashes.
- Docker Hub publishing is opt-in via the Jenkins `PUSH_TO_DOCKERHUB` parameter.
