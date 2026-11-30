# Phase 15 — Docker Hub publishing (setup guide)

Phase 15 adds an **optional** Docker Hub push stage to the Jenkins pipeline. Publishing is controlled by the job parameter `PUSH_TO_DOCKERHUB` (default `false`), so all existing CI checks keep working even before you have a Docker Hub account.

## What is already configured

- The inline Jenkins pipeline contains a `Docker Hub publish` stage.
- When `PUSH_TO_DOCKERHUB=true`, the stage uses Jenkins credentials with ID `dockerhub-credentials` (username + access token), logs in, tags the image as:
  - `<username>/ldap-manager:<BUILD_NUMBER>`
  - `<username>/ldap-manager:latest`
  and pushes both tags.
- When `PUSH_TO_DOCKERHUB=false`, the stage prints `Docker Hub push skipped` and the build still succeeds.
- The Jenkins job `ldap-manager-ci` now has a boolean build parameter `PUSH_TO_DOCKERHUB`.

## Steps to enable real publishing

1. Create a free Docker Hub account at https://hub.docker.com/signup.

2. Create an access token:
   - Docker Hub → **Account settings** → **Security** → **New access token**
   - Description: `jenkins-ldap-manager`
   - Access permissions: **Read, Write, Delete**
   - Copy the generated token (shown only once).

3. Add the credential in Jenkins:
   - `http://127.0.0.1:8080` → **Manage Jenkins** → **Credentials** → **System** → **Global credentials (unrestricted)** → **Add Credentials**
   - Kind: **Username with password**
   - Username: your Docker Hub username
   - Password: the access token from step 2
   - ID: `dockerhub-credentials` (must match exactly)
   - Description: `Docker Hub publishing for ldap-manager`

4. Run a build with publishing enabled:
   - Job `ldap-manager-ci` → **Build with Parameters**
   - Tick `PUSH_TO_DOCKERHUB`
   - Click **Build**
   - In the console you should see `Login Succeeded` and two `docker push` operations.

5. Verify on Docker Hub that `<username>/ldap-manager:<BUILD_NUMBER>` and `:latest` exist.

## Security notes

- The token is stored only in Jenkins credentials, never in project files or Ansible Vault.
- To revoke it, delete/replace the Jenkins credential and the Docker Hub token.
- Keep `PUSH_TO_DOCKERHUB=false` for ordinary CI builds so you do not publish on every test run.

## Automated verification

```bash
bash "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/tests/test_phase15_dockerhub.sh"
```

## Verification result

- Automated: **12 passed, 0 failed**.
- Jenkins credential configured with Docker Hub user `hydroxide2` (token stored in Jenkins only).
- Build #10 published `hydroxide2/ldap-manager:10` and `hydroxide2/ldap-manager:latest`.
- Docker Hub API confirmed both tags with digest `sha256:a5ded43a2ec70e227655d65ff605d586a19a68f4e2af344f11b75c1ccc1b3cef`.
- Manual checklist: `tests/manual_phase15_dockerhub.md` → **12/12 PASS**.
- Phase 15 status: **VERIFIED**.
