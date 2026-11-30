# What each tool does — explained like you have two brain cells left

No jargon first. Read the bold line, skip the rest if you want.

---

## The one-sentence version

**OpenLDAP keeps the user list. FreeRADIUS checks passwords for the network. The Flask app lets humans edit that list. Ansible installs everything. Docker packs the app. Jenkins builds and tests the pack. minikube runs the pack like a mini production.**

---

## VirtualBox and the VM `cloud`

**It is a fake computer running inside your Windows computer.**

- VirtualBox = the program that draws the fake computer.
- `cloud` = the name of that fake computer.
- Ubuntu 24.04 = the operating system inside it (like Windows, but Linux).
- We use a VM because the project needs a real server with `systemd`, firewalls, and services. WSL was only used while building it.

Nothing is lost if you close the VM window. Save = power off, then start again tomorrow.

---

## SSH

**It is a remote-control cable from Windows into the VM.**

Command you paste on Windows:

```powershell
ssh -i 'C:\Users\admin\.ssh\opencode_vm_ed25519' -p 2222 ubuntucloud@127.0.0.1
```

Plain English:

- `ssh` = “remote control into a machine”.
- `-i ...ed25519` = “use this key file instead of a password”.
- `-p 2222` = “ knock on Windows port 2222, which VirtualBox forwards to the VM’s port 22”.
- `ubuntucloud@127.0.0.1` = “log in as user `ubuntucloud` on the machine reached at 127.0.0.1 (this PC, then forwarded)”.

When it works you see `ubuntucloud@cloud:~$`. The `$` means “the computer is waiting for a command”.

---

## OpenLDAP / slapd

**It is the phone book of the whole project.**

- It stores users (`alice`, `bob`, `admin`), groups (`administrators`, `students`), and the service account used by RADIUS.
- Base DN = `dc=example,dc=com` — think of it as the company name in the phone book.
- `ou=People` = the “users” folder. `ou=Groups` = the “groups” folder.
- Service name: `slapd`.
- Passwords in LDAP are stored as `{SSHA}` hashes, not plain text.

We did **not** change LDAP ACLs. Permissions stay in LDAP.

---

## FreeRADIUS

**It is the doorman for network access.**

- When someone asks to join Wi-Fi/VPN, FreeRADIUS receives the username and password.
- It does **not** store passwords itself. It turns around and asks LDAP: “is this password correct?”
- That conversation happens over LDAPS (encrypted LDAP) on port 636.
- Ports: `1812` (authentication), `1813` (accounting).
- Service name: `freeradius`.

Test command: `radtest alice <password> 127.0.0.1 1812 <secret>` → expect `Access-Accept`.

Why PAP, not CHAP? LDAP only keeps one-way hashes, so FreeRADIUS cannot do the CHAP challenge math. PAP over encrypted LDAPS is safe here.

---

## phpLDAPadmin

**It is the mouse-and-click editor for the LDAP phone book.**

- URL: `https://127.0.0.1/`
- Runs inside Apache + PHP.
- Login DN: `cn=admin,dc=example,dc=com`; password from Vault key `vault_ldap_admin_password`.
- The browser warning is normal because we created our own certificate authority.

You click folders in a tree instead of typing LDAP commands.

---

## TLS / CA / certificates

**It is the ID card system so nobody can fake the server.**

- We created our own mini certificate authority (CA).
- It signed a certificate for LDAP (`ldap.example.com`) and one for the web page.
- `ldap-ca.crt` is the “master list of IDs we trust”.
- That CA file is given to FreeRADIUS, the Flask app, and Kubernetes so they all trust the same LDAP server.

Self-signed = our own CA = browser warning on first visit.

---

## Ansible

**It is the “click one button and the whole server is configured” tool.**

- The instructions live in `ansible/roles/*/tasks/main.yml`.
- The password-safe lives in `ansible/group_vars/all/vault.yml` (encrypted).
- Command from the VM:

```bash
cd ~/centralized-user-management/ansible
ansible-playbook site.yml \
  --extra-vars 'common_is_wsl=false common_sudo_user=ubuntucloud common_sudo_file=/etc/sudoers.d/90-ubuntucloud-nopasswd'
```

- “Idempotent” means: run it 10 times and the result is the same, not 10 broken copies.

It installs packages, writes config, starts services, and verifies each step.

---

## Ansible Vault

**It is the locked drawer where all passwords live.**

- File: `ansible/group_vars/all/vault.yml` (encrypted, safe to commit).
- Password to unlock: `ansible/.vault_pass.txt` (never commit this).
- Read it with:

```bash
cd ~/centralized-user-management/ansible
ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt
```

Rule: if a password appears anywhere else (docs, slides, git), that is a mistake.

---

## UFW

**It is the bouncer at the VM door.**

- Default: deny incoming.
- Allowed: SSH (22), LDAP/LDAPS (389/636), web (80/443), RADIUS from localhost (1812/1813 UDP), app (30080).
- Check with `sudo ufw status`.

It is defense in depth; VirtualBox NAT is the first barrier.

---

## Flask app (“LDAP Manager”)

**It is the friendly website that lets you add/edit users and groups in LDAP.**

- Code: `app/`.
- Login takes only a **uid** (e.g. `alice`), then asks LDAP for the password.
- Every request re-binds to LDAP **as that user**. So LDAP ACLs still decide what they can see.
- `admin` sees extra buttons because `APP_ADMIN_DNS` matches `cn=admin,dc=example,dc=com`.
- `/health` is the “I am alive” page. It must say `{"status":"ok"}`.

Read/write = it can display and also create, edit, and delete LDAP entries.

---

## Docker

**It is a lunch box for the app: code + Python + settings in one sealed package.**

- `app/Dockerfile` = the recipe.
- `docker build` = cook the lunch box (image).
- `docker run` = open one lunch box and run it (container).
- `docker ps` = list open lunch boxes.
- `--network=host` lets the container reach the LDAP server on the VM network.

The app image is also published as `hydroxide2/ldap-manager:latest`.

---

## Jenkins

**It is the robot assembler that rebuilds and tests the lunch box every time code changes.**

- URL: `http://127.0.0.1:8080`; user `admin`; password from Vault.
- Job: `ldap-manager-ci`.
- The pipeline script is typed directly in the Jenkins job configuration (inline script).
- Stages: Prepare → Static checks → Build image → Container smoke test → Docker Hub publish (skipped by default) → Cleanup.
- Green `Finished: SUCCESS` means all stages passed.

`PUSH_TO_DOCKERHUB` is a checkbox. Leave it unchecked for practice builds.

---

## Docker Hub

**It is the public shelf where the finished lunch box is stored.**

- Account: `hydroxide2`, repository `ldap-manager`.
- Tags: `latest` and `10`.
- Kubernetes pulls from there, so the running app is the exact image Jenkins tested.

---

## minikube and Kubernetes

**minikube = a tiny Kubernetes data center inside the VM. Kubernetes = the manager that keeps the app running.**

- You say: “I want 1 copy of the app.” Kubernetes makes it happen.
- If the container dies, Kubernetes starts a new one.
- `kubectl` is the remote control for Kubernetes.
- `k8s/deployment.yaml` describes the app (image, secrets, health check).
- `k8s/service.yaml` exposes it on port 30080.
- `k8s/deploy.sh` applies it all with one command.

The pod finds LDAP via a host alias: `ldap.example.com → 192.168.49.1` (the Docker bridge gateway). No LDAP config change needed.

---

## kubectl port-forward

**It is a temporary pipe from your browser into the Kubernetes app.**

```bash
kubectl port-forward --address 0.0.0.0 service/ldap-manager 30080:80
```

VirtualBox forwards Windows `30080` → VM `30080`, and this pipe forwards VM `30080` → app port `80`. That is why `http://127.0.0.1:30080/login` works on Windows.

---

## Tests / preflight

**They are the spell-checker before the presentation.**

- `scripts/demo_start_vm.sh` — starts everything.
- `tests/demo_preflight.sh` — 12 quick checks; every line should say PASS.
- `tests/final_verification.sh --fast` — 7 bigger suites; should say 7/7.
- `tests/final_verification.sh` — full 8/8, includes a service-restart test.

If any line says FAIL, fix it before presenting, not during.

---

## The 10 commands you will actually type tomorrow

```powershell
# On Windows, in PowerShell:
ssh -i 'C:\Users\admin\.ssh\opencode_vm_ed25519' -p 2222 ubuntucloud@127.0.0.1
```

```bash
# Inside the VM, after SSH:
bash ~/centralized-user-management/scripts/demo_start_vm.sh
cd ~/centralized-user-management/ansible
ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt
```

Everything else is clicking in a browser.
