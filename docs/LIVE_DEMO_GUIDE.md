# Live demo runbook (for tomorrow)

Goal: show the complete chain in about **12–15 minutes**:

**LDAP/RADIUS → Web app → Docker → Jenkins → Docker Hub → minikube**

Do not try to type long explanations while presenting. Use the talking points below.

---

## 0. One hour before — preflight

In WSL:

```bash
cd "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management"
bash tests/demo_preflight.sh
```

Expected: every line says **PASS**. If something says FAIL, fix it before the demo.

Also start the minikube tunnel in a dedicated terminal and leave it open:

```bash
minikube service ldap-manager --url
```

It prints a URL like `http://127.0.0.1:36087`. Keep that terminal open. Use that URL in the browser.

---

## 1. Start (1 minute) — what the project is

Open the GitHub repo or `README.md` and say:

> This is a centralized identity platform. OpenLDAP is the single source of truth. FreeRADIUS uses it for network authentication, phpLDAPadmin and a Flask app administer it, and Ansible/Jenkins/Docker/Kubernetes automate and run everything.

Show the architecture diagram in `docs/ARCHITECTURE.md`.

---

## 2. Base infrastructure (3 minutes)

### Show LDAP directory

```bash
ldapsearch -x -H ldaps://ldap.example.com -D "cn=admin,dc=example,dc=com" \
  -w "$(cd ansible && ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt | sed -n 's/vault_ldap_admin_password: "\(.*\)"/\1/p')" \
  -b "dc=example,dc=com" "(objectClass=*)" dn 2>/dev/null | grep '^dn:'
```

Expected: shows `ou=People`, `ou=Groups`, `ou=Services`, `uid=alice`, `uid=bob`, etc.

Talking point:

> LDAP is the central directory. We did not change its ACLs or structure for the web app.

### Show RADIUS authentication

```bash
cd "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/ansible"
SECRET="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt | sed -n 's/vault_radius_client_secret: "\(.*\)"/\1/p')"
PW="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt | sed -n 's/vault_test_user_password: "\(.*\)"/\1/p')"
radtest alice "$PW" 127.0.0.1 1812 "$SECRET"
```

Expected: `Received Access-Accept`.

Talking point:

> FreeRADIUS authenticates the user by binding to LDAP over LDAPS. LDAP stores one-way `{SSHA}` hashes, so we use PAP over the encrypted LDAP/RADIUS legs.

### Show phpLDAPadmin

Open `https://localhost/` in the browser, accept the certificate warning, log in with DN:

```text
cn=admin,dc=example,dc=com
```

Password: `vault_ldap_admin_password`.

Show the tree: `ou=People`, `ou=Groups`.

---

## 3. Web application (3 minutes)

Open the minikube tunnel URL from step 0, e.g. `http://127.0.0.1:36087/login`.

Log in as `alice` with `vault_test_user_password`.

Show:
- dashboard
- user list (read-only for alice)
- search/filter
- `/health` page: append `/health` to the URL → `"status":"ok"`

Then log out and log in as `admin` with `vault_ldap_admin_password`.

Show:
- admin-only links
- create/edit/delete user or group form
- audit log

Talking points:

> Login accepts only a uid. The app stores the password in a server-side session and rebinds to LDAP as that user on every request. LDAP ACLs still enforce permissions. Admin identity comes from `APP_ADMIN_DNS`.

---

## 4. Docker + Jenkins CI (4 minutes)

Open `http://127.0.0.1:8080`, sign in as `admin` with `vault_jenkins_admin_password`.

Open job `ldap-manager-ci` → **Build with Parameters**.

Leave `PUSH_TO_DOCKERHUB` **unchecked** for the live demo, then click **Build**.

Show the console stages:

1. Prepare
2. Static checks
3. Build image
4. Container smoke test
5. Docker Hub publish (skipped)
6. Cleanup

Expected: `Finished: SUCCESS`.

Talking points:

> Jenkins compiles the Python, builds the Docker image, runs a temporary container, checks `/health` against the real LDAP server, then removes the container. Publishing is opt-in so test builds do not push.

If you want to show the real push result instead of running a new build, show build **#10** console: it has `Login Succeeded` and both `docker push` lines.

---

## 5. Docker Hub (1 minute)

Open:

```text
https://hub.docker.com/u/hydroxide2
```

Show repository `ldap-manager` → tags `latest` and `10`.

Talking point:

> The image Jenkins built and tested is published here. Minikube pulls `latest` from here.

---

## 6. minikube / Kubernetes (3 minutes)

In WSL:

```bash
kubectl get pods -l app=ldap-manager
kubectl get svc ldap-manager
kubectl get configmap ldap-ca
kubectl get secret ldap-manager-secret
```

Expected:
- pod `1/1 Running`
- Service `ldap-manager` NodePort `30080`
- ConfigMap and Secret exist

Then open the tunnel URL from step 0 and show the app + `/health`.

Talking points:

> Kubernetes owns the running copy. It pulls the Docker Hub image, injects the Vault-backed secret, mounts the LDAP CA, maps `ldap.example.com` to the host gateway, and probes `/health`. If the container dies, Kubernetes restarts it.

Optional resilience proof:

```bash
kubectl delete pod -l app=ldap-manager
kubectl rollout status deployment/ldap-manager --timeout=180s
curl -fsS "http://$(minikube ip):30080/health"
```

Expected: new pod runs and `/health` returns ok.

---

## 7. Closing (1 minute)

Run:

```bash
cd "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management"
bash tests/final_verification.sh --fast
```

Expected: **7/7 suites PASSED**.

Say:

> All 17 phases are verified. The full verification runs 8 suites including service recovery; the fast mode skips the disruptive restart test.

---

## Troubleshooting quick table

| Problem | Fix |
|---|---|
| Jenkins page does not open | `docker start jenkins`, then open `http://127.0.0.1:8080` |
| minikube page does not open | Restart the tunnel: `minikube service ldap-manager --url` |
| `/health` fails in pod | `minikube status`; confirm LDAP service is running: `sudo systemctl status slapd` |
| App health ok but login fails | Check Vault password; use uid only (`alice`, `admin`) |
| Jenkins build failed | Open console; usually a transient Docker build issue — rerun **Build with Parameters** |
| Browser rejects HTTPS cert | Expected self-signed CA — click Advanced → Proceed |

## Passwords reminder

All demo passwords come from:

```bash
cd "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/ansible"
ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt
```

Use:
- `vault_ldap_admin_password` → admin LDAP/app login
- `vault_test_user_password` → alice LDAP/RADIUS/app login
- `vault_radius_client_secret` → `radtest`
- `vault_jenkins_admin_password` → Jenkins UI
