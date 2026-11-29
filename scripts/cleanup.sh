#!/usr/bin/env bash
# Phase 17 — safe cleanup of temporary verification artifacts.
# Keeps Jenkins, minikube, the published Docker Hub images, and ldap-manager:phase13.
set -u

echo "Removing temporary LDAP Manager containers..."
for c in ldap-manager-manual ldap-manager-test ldap-manager-ci-smoke ldap-net-test; do
  if docker ps -a --format '{{.Names}}' | grep -qx "$c"; then
    docker rm -f "$c" >/dev/null && echo "  removed container: $c"
  fi
done

echo
echo "Removing old CI images (keeping the newest ldap-manager:ci-* tag)..."
KEEP="$(docker images --format '{{.Repository}}:{{.Tag}}' \
  | grep -E '^ldap-manager:ci-[0-9]+$' | sort -V | tail -1 || true)"
docker images --format '{{.Repository}}:{{.Tag}}' \
  | grep -E '^ldap-manager:ci-[0-9]+$' | sort -V | while read -r img; do
  if [ "$img" != "$KEEP" ]; then
    docker rmi "$img" >/dev/null 2>&1 && echo "  removed image: $img"
  fi
done
if [ -n "$KEEP" ]; then
  echo "  kept image: $KEEP"
fi

echo
echo "Cleanup complete."
echo "Preserved: jenkins container, minikube container, hydroxide2/ldap-manager:*, ldap-manager:phase13"
