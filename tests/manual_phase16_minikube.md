# Manual verification — Phase 16: minikube deployment

Automated result: `tests/test_phase16_minikube.sh` → **23 passed, 0 failed**.

## Access from the Windows browser

Minikube's VM IP (`192.168.49.2`) is not directly reachable from Windows. Use the minikube tunnel instead:

1. In a WSL terminal, run:

   ```bash
   minikube service ldap-manager --url
   ```

2. Keep that terminal open. It prints a URL like `http://127.0.0.1:36087`.
3. Open that URL in the Windows browser.

If a tunnel is already running from the agent session, the current URL is in `/tmp/minikube_service_url.txt`.

## Checks

- [ ] `minikube status` shows Running / Running / Running / Configured.
- [ ] `kubectl get pods -l app=ldap-manager` shows `1/1 Running` with 0 restarts.
- [ ] `kubectl get svc ldap-manager` shows NodePort `30080`.
- [ ] `kubectl describe configmap ldap-ca` and `kubectl describe secret ldap-manager-secret` both exist.
- [ ] Browser opens the tunnel URL and shows the LDAP Manager login page.
- [ ] Append `/health` to the URL: JSON shows `"status":"ok"` and `LDAP reachable`.
- [ ] Append `/health/ui` to the URL: page returns 200.
- [ ] Log in as `admin` (or `alice`) with the password from Ansible Vault; the dashboard loads.
- [ ] Stop/restart the app container and confirm Kubernetes brings it back:

  ```bash
  kubectl delete pod -l app=ldap-manager
  kubectl rollout status deployment/ldap-manager --timeout=180s
  curl -fsS http://$(minikube ip):30080/health
  ```

- [ ] Run `bash tests/test_phase16_minikube.sh` again → 23/23 PASS.

## Result

- Total: ____ / ____ PASS
- Issues:
  1.
