# Manual verification — Phase 14: Jenkins CI

Automated result: `tests/test_phase14_jenkins.sh` → **12 passed, 0 failed** (build #6 SUCCESS).
Not executed by the agent at the user's request; provided for later review.

## Preparation

- Jenkins URL: `http://127.0.0.1:8080`
- User: `admin`
- Password: from Ansible Vault key `vault_jenkins_admin_password`:

  ```bash
  cd "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/ansible"
  ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt \
    | grep jenkins_admin_password
  ```

## Checks

- [ ] Sign in with the Vault password — dashboard loads, no setup wizard.
- [ ] Job `ldap-manager-ci` exists in the job list.
- [ ] Open the latest build (`#6` or newer) → console output shows stages: Prepare, Static checks, Build image, Container smoke test, Cleanup, and `Finished: SUCCESS`.
- [ ] Build history shows previous failed attempts followed by successful ones (normal: early attempts were configuration fixes).
- [ ] Docker images include `ldap-manager:ci-<build number>` matching the latest build.
- [ ] No leftover container named `ldap-manager-ci-smoke`.
- [ ] Edit nothing; click **Build Now** and confirm a fresh build also finishes SUCCESS.
- [ ] After the build, `docker ps` still shows only `jenkins` plus your normal services.

## Result

- Total: ____ / ____ PASS
- Issues:
  1.
