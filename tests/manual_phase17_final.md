# Phase 17 — what to check (plain language)

Phase 17 added **no new functionality**. It only:
1. cleaned up temporary Docker containers/images,
2. added one command that runs all automated tests,
3. updated the documentation (README, status, final report, architecture).

So you are only confirming that the cleanup did not break anything and that the docs describe the final project.

Below are 6 simple checks. You do not need to read every document line by line.

---

## Check 1 — README looks current

Open:

```bash
code "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/README.md"
```

Confirm you see:
- “Phases 0–16 VERIFIED”
- a table of access URLs (Jenkins 8080, phpLDAPadmin https://localhost, minikube tunnel)
- a test table listing `final_verification.sh`

Mark: PASS / FAIL

---

## Check 2 — status table shows Phase 17

Open:

```bash
code "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/docs/PROJECT_STATUS.md"
```

Confirm:
- rows for Phases 0 through 17 exist
- Phases 0–16 say VERIFIED
- Phase 17 says AUTOMATED VERIFIED (this is expected until you confirm this checklist)

Mark: PASS / FAIL

---

## Check 3 — final report covers the whole project

Open:

```bash
code "/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management/docs/FINAL_REPORT.md"
```

Confirm the verification table includes rows for:
- Phase 12 — LDAP Manager Web Application
- Phase 13 — Docker containerization
- Phase 14 — Jenkins CI
- Phase 15 — Docker Hub publishing
- Phase 16 — minikube deployment
- Phase 17 — Final docs & cleanup

Mark: PASS / FAIL

---

## Check 4 — Jenkins still works

1. Open `http://127.0.0.1:8080`
2. Sign in as `admin` (password from Ansible Vault — same as before)
3. Confirm job **`ldap-manager-ci`** is visible in the job list.

Mark: PASS / FAIL

---

## Check 5 — Docker Hub image is still there

Open in a browser:

```
https://hub.docker.com/u/hydroxide2
```

Confirm repository **`ldap-manager`** exists and has tags **`latest`** and **`10`**.

Mark: PASS / FAIL

---

## Check 6 — minikube app still opens

In a WSL terminal:

```bash
minikube service ldap-manager --url
```

Keep the terminal open. Open the printed URL (e.g. `http://127.0.0.1:36087`) in the Windows browser.

Confirm:
- the LDAP Manager login page appears
- adding `/health` to the URL shows `"status":"ok"`

Mark: PASS / FAIL

---

## Optional check 7 — no leftover test containers

Run:

```bash
docker ps -a --format '{{.Names}}' | grep ldap-manager
```

Expected: either nothing, or only names you intentionally started. The temporary names `ldap-manager-manual`, `ldap-manager-test`, and `ldap-manager-ci-smoke` should be gone.

Mark: PASS / FAIL / NOT SURE

---

## Result

- Checks 1–6: **6 / 6 PASS**
  - Docs confirmed correct (user noted they may be rewritten later in a different style).
  - Jenkins opens.
  - Docker Hub image/tags verified via the commands above.
  - minikube app opens.
  - No leftover temporary containers confirmed.
- Check 7: **PASS**
- User confirmation: **"17: done"**

**Phase 17 status: VERIFIED. All 17 phases are VERIFIED.**
