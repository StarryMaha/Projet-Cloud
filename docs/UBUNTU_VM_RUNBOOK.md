# Ubuntu VM runbook — “open the project tomorrow”

This is the **only page you need tomorrow**. You do not need to understand Linux.
Copy and paste the commands exactly. Do not type them from memory.

Everything runs inside the VirtualBox VM called **`cloud`**, not in WSL.

---

## The 60-second version

1. Start the VM in VirtualBox (double-click **cloud**, wait for the Ubuntu login screen).
2. On Windows, open **PowerShell** and paste:

```powershell
ssh -i 'C:\Users\admin\.ssh\opencode_vm_ed25519' -p 2222 ubuntucloud@127.0.0.1
```

3. You are now inside the VM. Paste this **one** command:

```bash
bash ~/centralized-user-management/scripts/demo_start_vm.sh
```

4. Wait until it prints **READY**. Then on Windows open:

| What | Exact URL |
|---|---|
| Web app login | `http://127.0.0.1:30080/login` |
| Web app health | `http://127.0.0.1:30080/health` |
| Jenkins | `http://127.0.0.1:8080` |
| phpLDAPadmin | `https://127.0.0.1:8443/` (needs the small tunnel in Step 4b) |

Even easier: after Step 3 prints READY, open a **new Windows PowerShell window** and paste this one line. It opens all the tabs plus the phpLDAPadmin tunnel for you:

```powershell
powershell -File 'C:\Users\admin\Desktop\Projet Cloud\centralized-user-management\scripts\open_demo_windows.ps1'
```

That is it. The rest of this page is only for problems or if you want to know what happened.

---

## Step by step, with no assumptions

### Step 1 — Start the virtual machine

1. Open **Oracle VM VirtualBox**.
2. In the left list, click **cloud**.
3. Click the green **Start** arrow.
4. Wait until you see the Ubuntu login screen. You do **not** log in on that screen.
5. Leave the VM window open.

### Step 2 — Connect from Windows

Open a **PowerShell** window on Windows (Start menu → type `powershell` → Enter).

Copy this whole line, then press Enter:

```powershell
ssh -i 'C:\Users\admin\.ssh\opencode_vm_ed25519' -p 2222 ubuntucloud@127.0.0.1
```

First time, it may ask `Are you sure you want to continue connecting?` — type `yes` and Enter.

You know it worked when the prompt looks like:

```text
ubuntucloud@cloud:~$
```

No password is asked. The SSH key is the password.

### Step 3 — Start everything in the VM

At the `ubuntucloud@cloud:~$` prompt, paste:

```bash
bash ~/centralized-user-management/scripts/demo_start_vm.sh
```

What you will see (in this order):

```text
=== 1/5 Base services (LDAP, RADIUS, web) ===
active
active
active
active
=== 2/5 minikube ===
=== 3/5 Application ===
=== 4/5 Expose app on Windows port 30080 ===
=== 5/5 Preflight ===
...
READY. Open these on Windows:
```

If a line says `active`, that service is healthy. If minikube was already running, the script says so and moves on.

### Step 4 — Open the links on Windows

Open Microsoft Edge or Chrome **on Windows** (not in the VM) and paste these one at a time:

1. `http://127.0.0.1:30080/login` — the web app.
2. `http://127.0.0.1:30080/health` — should show `"status":"ok"`.
3. `http://127.0.0.1:8080` — Jenkins.
### Step 4b — Only if you want phpLDAPadmin (30 seconds)

VirtualBox currently forwards only SSH, Jenkins and the app. For phpLDAPadmin, open a **second PowerShell window** and paste this, then leave it open:

```powershell
ssh -i 'C:\Users\admin\.ssh\opencode_vm_ed25519' -p 2222 -L 8443:127.0.0.1:443 -N ubuntucloud@127.0.0.1
```

Now open `https://127.0.0.1:8443/`. Your browser will warn about the certificate. Click **Advanced** → **Proceed** (expected: we made our own CA).

### Step 5 — Logins

Do **not** write these passwords down in slides or notes. Read them from the Vault when you need them.

Inside the VM, paste:

```bash
cd ~/centralized-user-management/ansible
ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt
```

Use these values:

| Where | Username / DN | Password key in Vault |
|---|---|---|
| Web app (normal user) | `alice` | `vault_test_user_password` |
| Web app (admin) | `admin` | `vault_ldap_admin_password` |
| Jenkins | `admin` | `vault_jenkins_admin_password` |
| phpLDAPadmin | `cn=admin,dc=example,dc=com` | `vault_ldap_admin_password` |

---

## VirtualBox ports (already configured, do not change)

| Windows port | VM port | What it reaches |
|---|---|---|
| `2222` | `22` | SSH (your terminal into the VM) |
| `8080` | `8080` | Jenkins |
| `30080` | `30080` | LDAP Manager web app |
| `8443` (via SSH tunnel) | `443` | phpLDAPadmin (HTTPS) |

Only the first three are configured in VirtualBox. The phpLDAPadmin tunnel is Step 4b above — it is simpler than changing VirtualBox settings while the VM is running.

If you ever need to check the three rules: VirtualBox → **Settings → Network → Advanced → Port Forwarding**.

---

## Problems and the exact fix

### “Connection refused” when I run ssh

The VM is not running or is still booting. Start it in VirtualBox and wait for the login screen, then try again.

### “Connection reset” when I run ssh

Wait 10 seconds and try again. The VM SSH service sometimes takes a moment after boot.

### The startup script stops at minikube

Minikube is downloading Kubernetes for the first time. It can take 5–10 minutes. Just wait. Do not press Ctrl+C. If it truly failed, run these two lines in the VM:

```bash
minikube delete --purge
minikube start --driver=docker --base-image=docker.io/kicbase/stable:v0.0.51
```

then run the one-command startup script again.

### `http://127.0.0.1:30080/login` shows nothing

The port-forward stopped. In the VM, run:

```bash
nohup kubectl port-forward --address 0.0.0.0 service/ldap-manager 30080:80 >/tmp/ldap-manager-port-forward.log 2>&1 &
```

Wait 3 seconds, then refresh the Windows browser.

### phpLDAPadmin does not open

Apache may need a restart:

```bash
sudo systemctl restart apache2
curl -sk -o /dev/null -w '%{http_code}\n' https://127.0.0.1/
```

Expected output: `200`.

### Jenkins asks for a password but Vault value does not work

This should not happen now, but if it does, tell the person running the demo; the password was synchronized with Vault in the VM.

### I want to shut down at the end of the day

Close the browser tabs. In the VM terminal you can type:

```bash
sudo poweroff
```

Then close the VM window. Next day, start from Step 1 again.

---

## What the one-command script actually did

1. Started `slapd` (LDAP), `freeradius` (network auth), `apache2` (phpLDAPadmin), `jenkins` (CI).
2. Started minikube if it was not already running.
3. Applied `k8s/deployment.yaml` and `k8s/service.yaml` so the app pod runs.
4. Opened a `kubectl port-forward` on VM port 30080, which VirtualBox forwards to Windows port 30080.
5. Ran `tests/demo_preflight.sh` — every line should say PASS.

For the plain-English explanation of every tool, see `docs/TOOLS_EXPLAINED.md`.
For the exact words to say during the presentation, see `docs/PRESENTATION_SCRIPT.md`.
