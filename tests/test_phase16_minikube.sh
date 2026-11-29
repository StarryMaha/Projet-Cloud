#!/usr/bin/env bash
# Phase 16 — minikube deployment verification.
set -u
BASE="/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management"

PASS=0; FAIL=0
pass() { echo "  [PASS] $1"; PASS=$((PASS+1)); }
fail() { echo "  [FAIL] $1"; FAIL=$((FAIL+1)); }
section() { echo; echo "============================================================"; echo " $1"; echo "============================================================"; }

section "1. MINIKUBE / KUBECTL"
if minikube status 2>/dev/null | grep -q 'apiserver: Running'; then
  pass "minikube control plane running"
else
  fail "minikube not running"
fi
CTX="$(kubectl config current-context 2>/dev/null || true)"
[ "$CTX" = "minikube" ] && pass "kubectl context is minikube" || fail "kubectl context is '$CTX'"

section "2. KUBERNETES OBJECTS"
kubectl get configmap ldap-ca >/dev/null 2>&1 && pass "ConfigMap ldap-ca exists" || fail "ConfigMap ldap-ca missing"
kubectl get secret ldap-manager-secret >/dev/null 2>&1 && pass "Secret ldap-manager-secret exists" || fail "Secret missing"
kubectl get secret ldap-manager-secret -o jsonpath='{.data.SECRET_KEY}' 2>/dev/null | grep -q . \
  && pass "Secret contains SECRET_KEY" || fail "Secret has no SECRET_KEY"
kubectl get deployment ldap-manager >/dev/null 2>&1 && pass "Deployment ldap-manager exists" || fail "Deployment missing"
kubectl get service ldap-manager >/dev/null 2>&1 && pass "Service ldap-manager exists" || fail "Service missing"

DEPLOY_YAML="$(kubectl get deployment ldap-manager -o yaml 2>/dev/null)"
echo "$DEPLOY_YAML" | grep -q 'image: hydroxide2/ldap-manager:latest' \
  && pass "Deployment uses hydroxide2/ldap-manager:latest" || fail "Wrong deployment image"
echo "$DEPLOY_YAML" | grep -q '192.168.49.1' \
  && pass "LDAP host alias points to minikube host gateway" || fail "LDAP host alias missing"
echo "$DEPLOY_YAML" | grep -q 'readinessProbe' && pass "Readiness probe configured" || fail "Readiness probe missing"
echo "$DEPLOY_YAML" | grep -q 'livenessProbe' && pass "Liveness probe configured" || fail "Liveness probe missing"
echo "$DEPLOY_YAML" | grep -q 'ldap-ca.crt' && pass "LDAP CA certificate mounted" || fail "CA mount missing"

NODE_PORT="$(kubectl get service ldap-manager -o jsonpath='{.spec.ports[0].nodePort}' 2>/dev/null)"
[ "$NODE_PORT" = "30080" ] && pass "Service NodePort is 30080" || fail "Service NodePort is '$NODE_PORT'"

section "3. POD"
READY="$(kubectl get deployment ldap-manager -o jsonpath='{.status.readyReplicas}' 2>/dev/null)"
[ "$READY" = "1" ] && pass "Deployment has 1 ready replica" || fail "Ready replicas = '$READY'"
POD_STATE="$(kubectl get pods -l app=ldap-manager -o jsonpath='{.items[0].status.phase}' 2>/dev/null)"
[ "$POD_STATE" = "Running" ] && pass "Pod is Running" || fail "Pod phase = '$POD_STATE'"
RESTARTS="$(kubectl get pods -l app=ldap-manager -o jsonpath='{.items[0].status.containerStatuses[0].restartCount}' 2>/dev/null)"
[ "$RESTARTS" = "0" ] && pass "App container has no restarts" || fail "Container restarts = '$RESTARTS'"

section "4. APPLICATION ENDPOINTS"
IP="$(minikube ip)"
HEALTH="$(curl -fsS "http://$IP:30080/health" 2>/dev/null || true)"
echo "$HEALTH" | grep -q '"status":"ok"' && pass "/health returns status ok" || fail "/health not ok: $HEALTH"
echo "$HEALTH" | grep -q 'LDAP reachable' && pass "Pod can reach LDAP through host alias" || fail "LDAP not reachable from pod"
CODE="$(curl -s -o /dev/null -w '%{http_code}' "http://$IP:30080/health/ui")"
[ "$CODE" = "200" ] && pass "/health/ui returns 200" || fail "/health/ui → $CODE"
CODE="$(curl -s -o /dev/null -w '%{http_code}' "http://$IP:30080/login")"
[ "$CODE" = "200" ] && pass "/login returns 200" || fail "/login → $CODE"

section "5. PROJECT FILES"
[ -f "$BASE/k8s/deployment.yaml" ] && pass "deployment.yaml exists" || fail "deployment.yaml missing"
[ -f "$BASE/k8s/service.yaml" ] && pass "service.yaml exists" || fail "service.yaml missing"
[ -f "$BASE/k8s/deploy.sh" ] && pass "deploy.sh exists" || fail "deploy.sh missing"

echo
echo "============================================================"
echo " RESULT: $PASS passed, $FAIL failed"
echo "============================================================"
[ "$FAIL" -eq 0 ]
