# Presentation script — read this, do not improvise

Total time: **12–15 minutes**. There are 9 slides. Each slide has:
**what to say**, **what to show**, and **what you should see**.

Open the links in the browser **on Windows**, not in the VM.

Before starting, run `bash ~/centralized-user-management/scripts/demo_start_vm.sh` in the VM and wait for **READY**.

---

## Slide 1 — Title (30 seconds)

**Say:**

> Good morning. This is a centralized user-management platform. One directory holds the users. Everything else — network login, a web admin tool, automated builds, and a Kubernetes deployment — reads from that one directory. I will show you the whole chain, then prove it is still working.

**Show:** GitHub repo `https://github.com/StarryMaha/Projet-Cloud` or the local `README.md`.

**Do not say yet:** how Ansible works. Save it for slide 3.

---

## Slide 2 — The big picture (90 seconds)

**Say:**

> Think of it as a company building. OpenLDAP is the employee phone book. FreeRADIUS is the security guard at the door — it asks the phone book if your password is right. phpLDAPadmin and our Flask web app are the HR desk where you add or edit people. Ansible is the construction crew that builds and configures all of it. Docker packs the web app into a box. Jenkins checks the box every time. minikube is a small copy of production where the box actually runs.

**Show:** `docs/ARCHITECTURE.md` diagram (or just the README bullet list).

**One line to memorize:** “One directory, many consumers.”

---

## Slide 3 — Base services (2 minutes)

In the VM terminal, paste:

```bash
sudo systemctl is-active slapd freeradius apache2
```

**Expected:** three lines saying `active`.

**Say:**

> These three services are the foundation. LDAP stores the identities, FreeRADIUS handles network authentication, and Apache serves the LDAP administration page.

Then run, in the VM:

```bash
cd ~/centralized-user-management/ansible
PW="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt | sed -n 's/vault_test_user_password: "\(.*\)"/\1/p')"
SECRET="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt | sed -n 's/vault_radius_client_secret: "\(.*\)"/\1/p')"
radtest alice "$PW" 127.0.0.1 1812 "$SECRET" | grep 'Access-Accept'
```

**Expected:** `Received Access-Accept`.

**Say:**

> That is a real network login. FreeRADIUS received the password and verified it against LDAP over an encrypted connection. We did not store a second password in FreeRADIUS.

**Fallback if you do not want to type:** just point at the `active` lines and say the preflight already proved the same thing.

---

## Slide 4 — phpLDAPadmin (1.5 minutes)

On Windows, in a **second PowerShell window**, start the tunnel (leave it open):

```powershell
ssh -i 'C:\Users\admin\.ssh\opencode_vm_ed25519' -p 2222 -L 8443:127.0.0.1:443 -N ubuntucloud@127.0.0.1
```

Then open `https://127.0.0.1:8443/`.

Browser warning → **Advanced** → **Proceed**.

Log in:

- DN: `cn=admin,dc=example,dc=com`
- Password: value of `vault_ldap_admin_password`

**Say:**

> This is the directory as a human sees it. Here is `ou=People` with Alice and Bob, and `ou=Groups` with administrators and students. We never changed LDAP's ACL rules — the structure stayed standard.

**Show:** click `ou=People`, then `uid=alice`.

---

## Slide 5 — The web app, normal user (2 minutes)

Open `http://127.0.0.1:30080/login`.

Log in as `alice`, password = `vault_test_user_password`.

**Say:**

> The app asks only for a uid. It does not have its own user table. It takes the password you type and binds to LDAP as you. Every page you open re-binds as Alice, so LDAP itself decides what she can see.

**Show:** dashboard → user list → click one user → search box → append `/health` to the URL.

**Expected health:** `{"status":"ok"}`.

**Say:**

> Alice can read, but she has no admin buttons. That is enforced by LDAP, not by a fragile check in the website.

---

## Slide 6 — The web app, admin (1.5 minutes)

Log out. Log in as `admin`, password = `vault_ldap_admin_password`.

**Say:**

> Logging in as the LDAP admin changes the identity behind the session. Now the admin-only links appear: create user, edit group, delete, and the audit log.

**Show:** one admin-only page (e.g. user form), then the audit log.

**Say:**

> Same app, same code. Only the LDAP identity changed. That is the key security design.

---

## Slide 7 — Jenkins CI (2 minutes)

Open `http://127.0.0.1:8080`. Log in as `admin`, password = `vault_jenkins_admin_password`.

Open job **`ldap-manager-ci`** → **Build with Parameters**. Leave `PUSH_TO_DOCKERHUB` **unchecked** → **Build**.

Show the newest build (green). Scroll through stages.

**Say:**

> Jenkins reads the pipeline from the project. It checks the source, builds the Docker image, starts a temporary container, calls the real `/health` endpoint against the real LDAP server, throws the container away, and finishes. Publishing to Docker Hub is a checkbox so practice builds do not push anything.

**Expected last line:** `Finished: SUCCESS`.

**If the build is still running:** say “the smoke test is currently calling `/health`; it takes about a minute the first time”, and move to slide 8, then come back.

---

## Slide 8 — Docker Hub + Kubernetes (2 minutes)

**Say, while opening** `https://hub.docker.com/u/hydroxide2`:

> This is the tested image, published as `latest`. Kubernetes pulls from here.

In the VM, paste:

```bash
kubectl get pods -l app=ldap-manager
kubectl get svc ldap-manager
curl -fsS http://127.0.0.1:30080/health
```

**Expected:** pod `1/1 Running`, service `NodePort 30080`, health `{"status":"ok"}`.

**Say:**

> Kubernetes owns the running copy. It injects the secret from Ansible Vault, mounts the LDAP CA certificate, maps `ldap.example.com` to the host gateway, and probes `/health`. If the container dies, Kubernetes replaces it automatically.

Optional resilience demo, if you have time:

```bash
kubectl delete pod -l app=ldap-manager
kubectl rollout status deployment/ldap-manager --timeout=180s
```

---

## Slide 9 — Verification and close (1 minute)

In the VM:

```bash
cd ~/centralized-user-management
bash tests/final_verification.sh --fast
```

**Expected:** `7/7 suites PASSED`.

**Say:**

> This is not a hand-waving demo. Seven automated suites re-check LDAP, RADIUS, the web app, Docker, Jenkins, and Kubernetes. The full version is eight out of eight and includes killing a service and letting Ansible bring it back.

End with the one-line summary:

> **One LDAP directory. One password source in Vault. Everything else is automation around it.**

---

## If something goes wrong mid-presentation

Do not debug live. Say one of these:

- “That is the expected self-signed certificate warning; I am proceeding.”
- “The first build downloads Python packages, so the smoke test takes a minute.”
- “The health check proves the running container can reach LDAP. That is the important part.”

Then move to the next slide. The preflight you ran before the talk already proved the stack works.

---

## Cheat sheet of exact URLs

| What | URL |
|---|---|
| Web app | `http://127.0.0.1:30080/login` |
| Health | `http://127.0.0.1:30080/health` |
| Jenkins | `http://127.0.0.1:8080` |
| phpLDAPadmin | `https://127.0.0.1:8443/` (with SSH tunnel) |
| Docker Hub | `https://hub.docker.com/u/hydroxide2` |
| GitHub | `https://github.com/StarryMaha/Projet-Cloud` |
