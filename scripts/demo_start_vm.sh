#!/usr/bin/env bash
# One-command demo startup for the Ubuntu VirtualBox VM "cloud".
# Safe to run every morning. Everything is idempotent.
set -euo pipefail

BASE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$BASE"

echo "=== 1/5 Base services (LDAP, RADIUS, web) ==="
sudo systemctl start slapd freeradius apache2 jenkins
sudo systemctl is-active slapd freeradius apache2 jenkins

echo "=== 2/5 minikube ==="
if ! minikube status >/dev/null 2>&1; then
  minikube start --driver=docker --base-image=docker.io/kicbase/stable:v0.0.51
else
  echo "minikube already running"
fi

echo "=== 3/5 Application ==="
bash "$BASE/k8s/deploy.sh"

echo "=== 4/5 Expose app on Windows port 30080 ==="
# kubectl port-forward binds in the guest; VirtualBox forwards guest 30080 to Windows 30080.
if ! pgrep -f 'kubectl port-forward.*30080:80' >/dev/null 2>&1; then
  nohup bash -c 'while true; do kubectl port-forward --address 0.0.0.0 service/ldap-manager 30080:80; sleep 5; done' \
    >/tmp/ldap-manager-port-forward.log 2>&1 &
  sleep 4
else
  echo "port-forward already running"
fi

echo "=== 5/5 Preflight ==="
bash "$BASE/tests/demo_preflight.sh"

echo
echo "READY. Open these on Windows:"
echo "  Jenkins:          http://127.0.0.1:8080"
echo "  LDAP Manager:     http://127.0.0.1:30080/login"
echo "  Health:           http://127.0.0.1:30080/health"
echo "  phpLDAPadmin:     https://127.0.0.1:8443/ (after the SSH tunnel in the runbook)"
