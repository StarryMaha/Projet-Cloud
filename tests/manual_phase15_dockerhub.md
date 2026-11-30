# Manual verification — Phase 15: Docker Hub publishing

Automated result: `tests/test_phase15_dockerhub.sh` → **12 passed, 0 failed** (configuration + push-disabled build).

The checks below were completed at the user's request using Jenkins APIs and the Docker Hub API. The access token was stored only in Jenkins credential `dockerhub-credentials`; it is not recorded here.

## Part A — Configuration (no Docker Hub account required)

- [x] Jenkins is reachable at `http://127.0.0.1:8080` and sign-in works with the `admin` user from Vault.
- [x] Job `ldap-manager-ci` has the boolean parameter `PUSH_TO_DOCKERHUB`, default `false`.
- [x] Build with `PUSH_TO_DOCKERHUB=false` ran the `Docker Hub publish` stage, logged `Docker Hub push skipped`, and finished `SUCCESS`.
- [x] The inline Jenkins pipeline contains the publish stage with credential ID `dockerhub-credentials`.
- [x] Documentation exists at `docs/PHASE15_DOCKERHUB.md`.

**Part A result: PASS**

## Part B — Real publishing

- [x] Docker Hub account used: `hydroxide2`.
- [x] Jenkins credential created/updated with ID exactly `dockerhub-credentials` (username `hydroxide2`, token from the user; not stored in project files or Ansible Vault).
- [x] Build #10 was triggered with `PUSH_TO_DOCKERHUB=true`.
- [x] Console output shows `Login Succeeded`.
- [x] Console output shows both operations:
  - `docker tag ldap-manager:ci-10 hydroxide2/ldap-manager:10` + `docker push hydroxide2/ldap-manager:10`
  - `docker tag ldap-manager:ci-10 hydroxide2/ldap-manager:latest` + `docker push hydroxide2/ldap-manager:latest`
- [x] Pipeline ended with `Finished: SUCCESS`.
- [x] Docker Hub API confirms both tags on `hydroxide2/ldap-manager`:
  - `10` — digest `sha256:a5ded43a2ec70e227655d65ff605d586a19a68f4e2af344f11b75c1ccc1b3cef`
  - `latest` — same digest, published 2026-11-29T15:37:45Z
- [x] Smoke container `ldap-manager-ci-smoke` was removed by the Cleanup stage.

**Part B result: PASS**

## Overall

- Total: **12 / 12 PASS** (6 in Part A, 6 in Part B)
- Phase 15 status: **VERIFIED**
- Note: the real image pushed is `hydroxide2/ldap-manager:10` and `:latest`. Ordinary CI builds should keep `PUSH_TO_DOCKERHUB=false` so test runs do not publish.
