# Manual verification — Phase 13: Docker containerization

Automated result: `tests/test_phase13_docker.sh` → **13 passed, 0 failed**.
These are the human checks. Please run them and record PASS/FAIL.

## Preparation (WSL terminal)

1. Confirm Docker is running:

   ```bash
   docker version --format '{{.Server.Version}}'
   ```

2. Build the image (host networking is required here — the WSL Docker bridge has no working DNS resolver, so pip cannot reach PyPI):

   ```bash
   cd "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management"
   docker build --network=host -t ldap-manager:phase13 app
   ```

3. Start a container against the existing LDAPS server:

   ```bash
   HOST_IP="$(ip -4 addr show docker0 | grep -oP 'inet \K[0-9.]+' | head -1)"
   docker rm -f ldap-manager-manual >/dev/null 2>&1 || true
   docker run -d --name ldap-manager-manual \
     --add-host "ldap.example.com:$HOST_IP" \
     -v /etc/ssl/certs/ldap-ca.crt:/etc/ssl/certs/ldap-ca.crt:ro \
     -e "SECRET_KEY=manual-phase13-secret" \
     -e "APP_ADMIN_DNS=cn=admin,dc=example,dc=com" \
     -p 5001:5000 \
     ldap-manager:phase13
   ```

---

## Checks

### 1. Image build
- [ ] Build completes with no pip DNS errors and ends with `Successfully tagged ldap-manager:phase13`.
- [ ] Image size is reasonable (`docker images ldap-manager:phase13`).

### 2. Container runtime
- [ ] `docker ps` shows `ldap-manager-manual` Up and port `0.0.0.0:5001->5000/tcp`.
- [ ] `docker exec ldap-manager-manual id -u` prints `10001` (non-root).
- [ ] `docker inspect --format '{{range .Mounts}}{{.Source}} {{.Mode}}{{end}}' ldap-manager-manual` shows `ldap-ca.crt` with `ro`.

### 3. Health endpoint and healthcheck
- [ ] `curl -s http://127.0.0.1:5001/health` returns `{"app":"LDAP Manager","ldap":"LDAP reachable (base: dc=example,dc=com)","status":"ok"}`.
- [ ] After ~30 seconds, `docker inspect --format '{{.State.Health.Status}}' ldap-manager-manual` prints `healthy`.

### 4. Browser walkthrough through the container
- [ ] Open `http://127.0.0.1:5001/login` — the restyled login page appears (CSS and icons load from inside the image).
- [ ] Log in as `admin` with the Vault admin password → dashboard loads.
- [ ] Users page lists alice and bob; avatars, pills, toolbar and pagination render correctly.
- [ ] Groups, Audit log and Health pages all load with the new styling.
- [ ] Dark/Light toggle works inside the container and persists after reload.
- [ ] Logout works.

### 5. Persistence / restart behaviour
- [ ] `docker restart ldap-manager-manual` then reload the app — it comes back healthy (sessions are in `/app/.sessions`, audit DB in `/app/audit.db`).
- [ ] `docker logs ldap-manager-manual` shows gunicorn startup with no LDAP TLS errors.

### 6. Cleanup
- [ ] `docker rm -f ldap-manager-manual` removes the test container cleanly.

---

## Result

- Total: ____ / ____ PASS
- Issues found:
  1.
  2.
  3.
