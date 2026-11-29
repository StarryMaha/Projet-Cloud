#!/usr/bin/env bash
# Phase 16 — deploy LDAP Manager to minikube.
set -e

BASE="/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management"
CA_CERT="/etc/ssl/certs/ldap-ca.crt"

if ! minikube status >/dev/null 2>&1; then
  echo "Starting minikube..."
  minikube start --driver=docker
fi

if [ ! -f "$CA_CERT" ]; then
  echo "Missing LDAP CA certificate: $CA_CERT" >&2
  exit 1
fi

SECRET_KEY="$(cd "$BASE/ansible" && ansible-vault view group_vars/all/vault.yml \
  --vault-password-file .vault_pass.txt 2>/dev/null \
  | sed -n 's/vault_app_secret_key: "\(.*\)"/\1/p')"
if [ -z "$SECRET_KEY" ]; then
  echo "Could not read vault_app_secret_key from Ansible Vault" >&2
  exit 1
fi

echo "Creating ConfigMap ldap-ca..."
kubectl create configmap ldap-ca \
  --from-file=ldap-ca.crt="$CA_CERT" \
  --dry-run=client -o yaml | kubectl apply -f -

echo "Creating Secret ldap-manager-secret from Ansible Vault..."
kubectl create secret generic ldap-manager-secret \
  --from-literal=SECRET_KEY="$SECRET_KEY" \
  --dry-run=client -o yaml | kubectl apply -f -

echo "Applying Deployment and Service..."
kubectl apply -f "$BASE/k8s/deployment.yaml"
kubectl apply -f "$BASE/k8s/service.yaml"

echo "Waiting for rollout..."
kubectl rollout status deployment/ldap-manager --timeout=180s

echo
echo "Deployment ready."
kubectl get pods -l app=ldap-manager -o wide
echo
echo "Access URL:"
echo "http://$(minikube ip):30080"
echo "(or run: minikube service ldap-manager --url)"
