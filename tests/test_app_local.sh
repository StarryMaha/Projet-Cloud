#!/usr/bin/env bash
# Phase 12 — Local application verification (before Docker).
# Starts the Flask app on 127.0.0.1:5000 and exercises HTTP + LDAP integration.
# Uses real login page + server-side sessions (no HTTP Basic Auth).

set -u
BASE="/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management"
APP="$BASE/app"
VENV="$APP/.venv"
COOKIES="/tmp/ldapapp.cookies"
cd "$BASE/ansible"

ADMIN_DN="cn=admin,dc=example,dc=com"
ADMIN_PW="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt 2>/dev/null | sed -n 's/vault_ldap_admin_password: "\(.*\)"/\1/p')"
TEST_PW="$(ansible-vault view group_vars/all/vault.yml --vault-password-file .vault_pass.txt 2>/dev/null | sed -n 's/vault_test_user_password: "\(.*\)"/\1/p')"
TEST_UID="apptest"
IMPORT_UID="csvtest"
CASE_UID="casetest"
GRP_NAME="apptestgroup"

PASS=0; FAIL=0
pass() { echo "  [PASS] $1"; PASS=$((PASS+1)); }
fail() { echo "  [FAIL] $1"; FAIL=$((FAIL+1)); }
section() { echo; echo "============================================================"; echo " $1"; echo "============================================================"; }

cleanup() {
  [ -n "${APP_PID:-}" ] && kill "$APP_PID" 2>/dev/null || true
  ldapdelete -x -D "$ADMIN_DN" -w "$ADMIN_PW" -H ldap://127.0.0.1 "uid=$TEST_UID,ou=People,dc=example,dc=com" 2>/dev/null || true
  ldapdelete -x -D "$ADMIN_DN" -w "$ADMIN_PW" -H ldap://127.0.0.1 "uid=$IMPORT_UID,ou=People,dc=example,dc=com" 2>/dev/null || true
  ldapdelete -x -D "$ADMIN_DN" -w "$ADMIN_PW" -H ldap://127.0.0.1 "uid=$CASE_UID,ou=People,dc=example,dc=com" 2>/dev/null || true
  ldapdelete -x -D "$ADMIN_DN" -w "$ADMIN_PW" -H ldap://127.0.0.1 "cn=$GRP_NAME,ou=Groups,dc=example,dc=com" 2>/dev/null || true
}
trap cleanup EXIT

section "1. PREPARE VENV"
if [ ! -d "$VENV" ]; then
  python3 -m venv "$VENV"
fi
"$VENV/bin/pip" install -q -r "$APP/requirements.txt" 2>&1 | tail -2
if [ -x "$VENV/bin/python" ]; then pass "venv ready"; else fail "venv creation failed"; exit 1; fi

section "2. START APP"
fuser -k 5000/tcp 2>/dev/null || true
rm -f "$COOKIES"
sleep 1
cd "$APP"
LDAP_HOST=localhost LDAP_PORT=636 LDAP_CA_CERT=/etc/ssl/certs/ldap-ca.crt \
  "$VENV/bin/python" app.py > /tmp/ldapapp.log 2>&1 &
APP_PID=$!
for i in $(seq 1 20); do
  curl -s http://127.0.0.1:5000/health >/dev/null 2>&1 && break
  sleep 1
done
if curl -s http://127.0.0.1:5000/health >/dev/null 2>&1; then pass "app responding on port 5000"; else fail "app did not start"; tail -20 /tmp/ldapapp.log; exit 1; fi

section "3. PUBLIC HEALTH ENDPOINT"
HEALTH="$(curl -s -w "\n%{http_code}" http://127.0.0.1:5000/health)"
CODE="$(echo "$HEALTH" | tail -1)"
BODY="$(echo "$HEALTH" | head -n -1)"
echo "  Body: $BODY"
[ "$CODE" = "200" ] && pass "GET /health → 200 (public)" || fail "GET /health → $CODE"
echo "$BODY" | grep -q '"status":"ok"' && pass "health reports LDAP ok" || fail "health status not ok"

section "4. LOGIN PAGE + SESSION AUTH"
CODE="$(curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:5000/)"
[ "$CODE" = "302" ] && pass "GET / without session → 302 redirect" || fail "expected 302, got $CODE"
CODE="$(curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:5000/login)"
[ "$CODE" = "200" ] && pass "GET /login → 200 (login page)" || fail "login page → $CODE"
CODE="$(curl -s -o /dev/null -w "%{http_code}" -X POST -d "username=admin&password=WrongPassword123" http://127.0.0.1:5000/login)"
[ "$CODE" = "200" ] && pass "POST /login bad password → 200 (re-prompt)" || fail "bad login → $CODE"
CODE="$(curl -s -o /dev/null -w "%{http_code}" -c "$COOKIES" -X POST \
  -d "username=admin&password=$ADMIN_PW" http://127.0.0.1:5000/login)"
[ "$CODE" = "302" ] && pass "POST /login admin → 302 redirect" || fail "login → $CODE"
CODE="$(curl -s -o /dev/null -w "%{http_code}" -b "$COOKIES" http://127.0.0.1:5000/)"
[ "$CODE" = "200" ] && pass "GET / with session → 200" || fail "expected 200, got $CODE"

section "5. READ OPERATIONS"
USERS="$(curl -s -b "$COOKIES" http://127.0.0.1:5000/api/users)"
echo "$USERS" | grep -q '"uid":"alice"' && pass "API lists alice" || fail "alice not in API"
echo "$USERS" | grep -q '"uid":"bob"' && pass "API lists bob" || fail "bob not in API"
CODE="$(curl -s -o /dev/null -w "%{http_code}" -b "$COOKIES" http://127.0.0.1:5000/groups)"
[ "$CODE" = "200" ] && pass "GET /groups → 200" || fail "GET /groups → $CODE"
CODE="$(curl -s -o /dev/null -w "%{http_code}" -b "$COOKIES" http://127.0.0.1:5000/users/apptest)"
[ "$CODE" = "404" ] && pass "unknown user → 404" || fail "expected 404, got $CODE"

section "6. SEARCH + DETAIL PAGES"
CODE="$(curl -s -o /dev/null -w "%{http_code}" -b "$COOKIES" "http://127.0.0.1:5000/search?q=alice")"
[ "$CODE" = "200" ] && pass "GET /search?q=alice → 200" || fail "search → $CODE"
SEARCH="$(curl -s -b "$COOKIES" "http://127.0.0.1:5000/search?q=alice")"
echo "$SEARCH" | grep -q '/users/alice' && pass "search finds alice" || fail "search did not find alice"
CODE="$(curl -s -o /dev/null -w "%{http_code}" -b "$COOKIES" http://127.0.0.1:5000/users/alice)"
[ "$CODE" = "200" ] && pass "GET /users/alice → 200" || fail "user detail → $CODE"
DETAIL="$(curl -s -b "$COOKIES" http://127.0.0.1:5000/users/alice)"
echo "$DETAIL" | grep -qi 'Member of' && pass "user detail shows groups" || fail "user detail missing groups"
CODE="$(curl -s -o /dev/null -w "%{http_code}" -b "$COOKIES" http://127.0.0.1:5000/groups/administrators)"
[ "$CODE" = "200" ] && pass "GET /groups/administrators → 200" || fail "group detail → $CODE"
GROUP_PAGE="$(curl -s -b "$COOKIES" http://127.0.0.1:5000/groups/administrators)"
echo "$GROUP_PAGE" | grep -qi 'Members' && pass "group detail shows members" || fail "group detail missing members"

section "7. AUDIT LOG + CSV"
CODE="$(curl -s -o /dev/null -w "%{http_code}" -b "$COOKIES" http://127.0.0.1:5000/audit)"
[ "$CODE" = "200" ] && pass "GET /audit → 200" || fail "audit → $CODE"
AUDIT="$(curl -s -b "$COOKIES" http://127.0.0.1:5000/audit)"
echo "$AUDIT" | grep -q 'LOGIN' && pass "audit records LOGIN" || fail "audit missing LOGIN"
CSV="$(curl -s -b "$COOKIES" http://127.0.0.1:5000/users/export)"
echo "$CSV" | grep -q '^uid,cn,sn,mail' && pass "CSV export has header" || fail "CSV export header missing"
echo "$CSV" | grep -q 'alice' && pass "CSV export includes alice" || fail "CSV export missing alice"
printf 'uid,cn,sn,mail,password\n%s,CSV Test,Test,%s@example.com,CsvPass123\n' "$IMPORT_UID" "$IMPORT_UID" > /tmp/ldapapp-import.csv
CODE="$(curl -s -o /dev/null -w "%{http_code}" -b "$COOKIES" -F "file=@/tmp/ldapapp-import.csv" http://127.0.0.1:5000/users/import)"
[ "$CODE" = "200" ] && pass "POST /users/import → 200" || fail "import → $CODE"
if ldapsearch -x -D "$ADMIN_DN" -w "$ADMIN_PW" -H ldap://127.0.0.1 \
    -b "ou=People,dc=example,dc=com" "(uid=$IMPORT_UID)" dn 2>/dev/null | grep -q "^dn:"; then
  pass "CSV import created user in LDAP"
else
  fail "CSV import user missing in LDAP"
fi

section "8. WRITE OPERATION (create + verify + reset password + delete)"
CODE="$(curl -s -o /dev/null -w "%{http_code}" -b "$COOKIES" -X POST \
  -d "uid=$TEST_UID&cn=App+Test&sn=Test&mail=apptest@example.com&password=AppTestPass123" \
  http://127.0.0.1:5000/users)"
[ "$CODE" = "302" ] && pass "POST /users (create) → 302 redirect" || fail "create → $CODE"
if ldapsearch -x -D "$ADMIN_DN" -w "$ADMIN_PW" -H ldap://127.0.0.1 \
    -b "ou=People,dc=example,dc=com" "(uid=$TEST_UID)" dn 2>/dev/null | grep -q "^dn:"; then
  pass "created user exists in LDAP"
else
  fail "created user missing in LDAP"
fi
CODE="$(curl -s -o /dev/null -w "%{http_code}" -b "$COOKIES" -X POST \
  -d "password=NewPass123&confirm=NewPass123" \
  http://127.0.0.1:5000/users/$TEST_UID/reset-password)"
[ "$CODE" = "302" ] && pass "POST reset-password → 302 redirect" || fail "reset-password → $CODE"
if ldapwhoami -x -D "uid=$TEST_UID,ou=People,dc=example,dc=com" -w "NewPass123" -H ldap://127.0.0.1 >/dev/null 2>&1; then
  pass "new password works for LDAP bind"
else
  fail "new password does not work"
fi
CODE="$(curl -s -o /dev/null -w "%{http_code}" -b "$COOKIES" -X POST \
  http://127.0.0.1:5000/users/$TEST_UID/delete)"
[ "$CODE" = "302" ] && pass "POST delete → 302 redirect" || fail "delete → $CODE"
if ldapsearch -x -D "$ADMIN_DN" -w "$ADMIN_PW" -H ldap://127.0.0.1 \
    -b "ou=People,dc=example,dc=com" "(uid=$TEST_UID)" dn 2>/dev/null | grep -q "^dn:"; then
  fail "user still exists after delete"
else
  pass "user removed from LDAP"
fi

section "9. UNIQUE LOGIN IDENTIFIER (uid only)"
U_COOKIES="/tmp/ldapapp-uid.cookies"
rm -f "$U_COOKIES"
CODE="$(curl -s -o /dev/null -w "%{http_code}" -c "$U_COOKIES" -X POST \
  --data-urlencode "username=  ALICE  " --data-urlencode "password=$TEST_PW" \
  http://127.0.0.1:5000/login)"
[ "$CODE" = "302" ] && pass "login '  ALICE  ' → 302 (lowercase + strip)" || fail "uppercase login → $CODE"
rm -f "$U_COOKIES"
CODE="$(curl -s -o /dev/null -w "%{http_code}" -c "$U_COOKIES" -X POST \
  --data-urlencode "username=uid=alice,ou=People,dc=example,dc=com" --data-urlencode "password=$TEST_PW" \
  http://127.0.0.1:5000/login)"
[ "$CODE" = "200" ] && pass "full DN as username rejected → 200" || fail "full DN login → $CODE"
BADLOGIN="$(curl -s -c "$U_COOKIES" -X POST --data-urlencode "username=uid=alice,ou=People,dc=example,dc=com" --data-urlencode "password=$TEST_PW" http://127.0.0.1:5000/login)"
echo "$BADLOGIN" | grep -q 'Invalid username or password' && pass "generic error message used" || fail "generic error missing"
CODE="$(curl -s -o /dev/null -w "%{http_code}" -b "$COOKIES" -X POST \
  -d "uid=CaseTest&cn=Case+Test&sn=Test&mail=casetest@example.com&password=CasePass123" \
  http://127.0.0.1:5000/users)"
[ "$CODE" = "302" ] && pass "create with mixed-case uid → 302" || fail "mixed-case create → $CODE"
if ldapsearch -x -D "$ADMIN_DN" -w "$ADMIN_PW" -H ldap://127.0.0.1 \
    -b "ou=People,dc=example,dc=com" "(uid=casetest)" dn 2>/dev/null | grep -q "^dn: uid=casetest"; then
  pass "uid stored lowercase in LDAP"
else
  fail "uid not normalized in LDAP"
fi
DUP="$(curl -s -L -b "$COOKIES" -c "$COOKIES" --data-urlencode "uid=casetest" \
  --data-urlencode "cn=Duplicate" --data-urlencode "sn=Test" --data-urlencode "password=DupPass123" \
  http://127.0.0.1:5000/users)"
echo "$DUP" | grep -q 'Username already taken' && pass "duplicate uid → 'Username already taken'" || fail "duplicate flash missing"
DUPCOUNT="$(ldapsearch -x -D "$ADMIN_DN" -w "$ADMIN_PW" -H ldap://127.0.0.1 \
  -b "dc=example,dc=com" "(uid=casetest)" dn 2>/dev/null | grep -c '^dn:')"
[ "$DUPCOUNT" = "1" ] && pass "only one casetest entry exists" || fail "duplicate entry count = $DUPCOUNT"
DUPCHECK="$(bash "$BASE/tests/check_duplicate_uids.sh" 2>&1)"
echo "$DUPCHECK" | grep -q 'no duplicate uid' && pass "duplicate-uid script reports clean" || fail "duplicate-uid script: $DUPCHECK"

section "10. GROUP MANAGEMENT"
CODE="$(curl -s -o /dev/null -w "%{http_code}" -b "$COOKIES" -X POST \
  -d "cn=$GRP_NAME&description=App+Test+Group&members=alice" \
  http://127.0.0.1:5000/groups)"
[ "$CODE" = "302" ] && pass "POST /groups (create) → 302" || fail "group create → $CODE"
if ldapsearch -x -D "$ADMIN_DN" -w "$ADMIN_PW" -H ldap://127.0.0.1 \
    -b "ou=Groups,dc=example,dc=com" "(cn=$GRP_NAME)" dn 2>/dev/null | grep -q "^dn:"; then
  pass "group exists in LDAP"
else
  fail "group missing in LDAP"
fi
CODE="$(curl -s -o /dev/null -w "%{http_code}" -b "$COOKIES" -X POST \
  -d "uid=bob" "http://127.0.0.1:5000/groups/$GRP_NAME/members/add")"
[ "$CODE" = "302" ] && pass "add member → 302" || fail "add member → $CODE"
GROUPDN="$(ldapsearch -x -D "$ADMIN_DN" -w "$ADMIN_PW" -H ldap://127.0.0.1 \
  -b "ou=Groups,dc=example,dc=com" "(cn=$GRP_NAME)" member 2>/dev/null)"
echo "$GROUPDN" | grep -q 'uid=bob' && pass "bob added to group" || fail "bob missing from group"
CODE="$(curl -s -o /dev/null -w "%{http_code}" -b "$COOKIES" -X POST \
  "http://127.0.0.1:5000/groups/$GRP_NAME/members/bob/remove")"
[ "$CODE" = "302" ] && pass "remove member → 302" || fail "remove member → $CODE"
GROUPDN="$(ldapsearch -x -D "$ADMIN_DN" -w "$ADMIN_PW" -H ldap://127.0.0.1 \
  -b "ou=Groups,dc=example,dc=com" "(cn=$GRP_NAME)" member 2>/dev/null)"
echo "$GROUPDN" | grep -q 'uid=bob' && fail "bob still in group" || pass "bob removed from group"
BTN="$(curl -s -b "$COOKIES" http://127.0.0.1:5000/users)"
echo "$BTN" | grep -q 'aria-label="Reset password for ' && pass "Reset password rendered as icon button" || fail "Reset password button missing"

section "10b. NEW UI ROUTES (health page + group edit/delete)"
CODE="$(curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:5000/health/ui)"
[ "$CODE" = "200" ] && pass "GET /health/ui → 200 (public)" || fail "health/ui → $CODE"
HEALTHUI="$(curl -s http://127.0.0.1:5000/health/ui)"
echo "$HEALTHUI" | grep -q 'LDAP connection' && pass "health page renders status cards" || fail "health page missing cards"
echo "$HEALTHUI" | grep -q 'Last checked:' && pass "health page shows last checked" || fail "health page missing timestamp"
CODE="$(curl -s -o /dev/null -w "%{http_code}" -b "$COOKIES" http://127.0.0.1:5000/groups/$GRP_NAME/edit)"
[ "$CODE" = "200" ] && pass "GET group edit → 200" || fail "group edit → $CODE"
CODE="$(curl -s -o /dev/null -w "%{http_code}" -b "$COOKIES" -X POST -d "description=Edited+By+Test" http://127.0.0.1:5000/groups/$GRP_NAME/edit)"
[ "$CODE" = "302" ] && pass "POST group edit → 302" || fail "group edit POST → $CODE"
ldapsearch -x -D "$ADMIN_DN" -w "$ADMIN_PW" -H ldap://127.0.0.1 -b "ou=Groups,dc=example,dc=com" "(cn=$GRP_NAME)" description 2>/dev/null | grep -q 'Edited By Test' \
  && pass "group description updated in LDAP" || fail "group description not updated"
CODE="$(curl -s -o /dev/null -w "%{http_code}" -b "$COOKIES" -X POST http://127.0.0.1:5000/groups/$GRP_NAME/delete)"
[ "$CODE" = "302" ] && pass "POST group delete → 302" || fail "group delete → $CODE"
ldapsearch -x -D "$ADMIN_DN" -w "$ADMIN_PW" -H ldap://127.0.0.1 -b "ou=Groups,dc=example,dc=com" "(cn=$GRP_NAME)" dn 2>/dev/null | grep -q '^dn:' \
  && fail "group still exists after delete" || pass "group removed from LDAP"

section "11. ROLE GATING (regular user)"
ALICE_COOKIES="/tmp/ldapapp-alice.cookies"
rm -f "$ALICE_COOKIES"
CODE="$(curl -s -o /dev/null -w "%{http_code}" -c "$ALICE_COOKIES" -X POST \
  -d "username=alice&password=$TEST_PW" http://127.0.0.1:5000/login)"
[ "$CODE" = "302" ] && pass "alice can log in → 302" || fail "alice login → $CODE"
DASH="$(curl -s -b "$ALICE_COOKIES" http://127.0.0.1:5000/)"
echo "$DASH" | grep -q 'Logged as: <strong>alice</strong>' && pass "alice dashboard shows short name" || fail "alice name missing"
echo "$DASH" | grep -q '<span class="role">administrator</span>' && fail "alice sees administrator badge" || pass "alice has no administrator badge"
echo "$DASH" | grep -q 'Audit log' && fail "alice sees Audit log nav link" || pass "alice has no Audit log link"
echo "$DASH" | grep -q '+ New user' && fail "alice sees + New user link" || pass "alice has no + New user link"
echo "$DASH" | grep -q '+ New group' && fail "alice sees + New group link" || pass "alice has no + New group link"
echo "$DASH" | grep -q 'Recent activity' && fail "alice sees recent activity" || pass "alice has no recent activity"
USERPAGE="$(curl -s -b "$ALICE_COOKIES" http://127.0.0.1:5000/users)"
echo "$USERPAGE" | grep -q 'Reset pw' && fail "alice sees Reset pw buttons" || pass "alice has no Reset pw buttons"
echo "$USERPAGE" | grep -q 'Delete' && fail "alice sees Delete buttons" || pass "alice has no Delete buttons"
DETAIL="$(curl -s -b "$ALICE_COOKIES" http://127.0.0.1:5000/users/bob)"
echo "$DETAIL" | grep -q 'Reset password' && fail "alice sees reset form link" || pass "alice has no reset form link"
for ROUTE in "/audit" "/users/new" "/users/import" "/users/bob/reset-password" "/groups/new" "/groups/administrators/edit"; do
  CODE="$(curl -s -o /dev/null -w "%{http_code}" -b "$ALICE_COOKIES" "http://127.0.0.1:5000$ROUTE")"
  [ "$CODE" = "403" ] && pass "alice GET $ROUTE → 403" || fail "alice GET $ROUTE → $CODE"
done
CODE="$(curl -s -o /dev/null -w "%{http_code}" -b "$ALICE_COOKIES" -X POST \
  -d "uid=hack&cn=Hack&sn=Hack&password=Hack123" http://127.0.0.1:5000/users)"
[ "$CODE" = "403" ] && pass "alice POST /users → 403" || fail "alice POST /users → $CODE"
CODE="$(curl -s -o /dev/null -w "%{http_code}" -b "$ALICE_COOKIES" -X POST \
  http://127.0.0.1:5000/users/bob/delete)"
[ "$CODE" = "403" ] && pass "alice POST delete → 403" || fail "alice POST delete → $CODE"
CODE="$(curl -s -o /dev/null -w "%{http_code}" -b "$ALICE_COOKIES" -X POST http://127.0.0.1:5000/groups/administrators/delete)"
[ "$CODE" = "403" ] && pass "alice POST group delete → 403" || fail "alice POST group delete → $CODE"
CODE="$(curl -s -o /dev/null -w "%{http_code}" -b "$ALICE_COOKIES" http://127.0.0.1:5000/users/export)"
[ "$CODE" = "200" ] && pass "alice can still export CSV (read-only)" || fail "alice CSV export → $CODE"

section "12. LOGOUT"
CODE="$(curl -s -o /dev/null -w "%{http_code}" -b "$COOKIES" http://127.0.0.1:5000/logout)"
[ "$CODE" = "302" ] && pass "GET /logout → 302 redirect" || fail "logout → $CODE"
CODE="$(curl -s -o /dev/null -w "%{http_code}" -b "$COOKIES" http://127.0.0.1:5000/)"
[ "$CODE" = "302" ] && pass "GET / after logout → 302 (session cleared)" || fail "expected 302, got $CODE"

echo
echo "============================================================"
echo " RESULT: $PASS passed, $FAIL failed"
echo "============================================================"
[ "$FAIL" -eq 0 ]
