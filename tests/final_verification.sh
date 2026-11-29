#!/usr/bin/env bash
# Phase 17 — one-command final verification across every automated suite.
# Usage:
#   bash tests/final_verification.sh          # all suites (including disruptive deployment test)
#   bash tests/final_verification.sh --fast   # skip deployment_test.sh (service restart)
set -u

BASE="/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management"
FAST=0
[ "${1:-}" = "--fast" ] && FAST=1

declare -a SUITES
SUITES+=("smoke_test_all.sh|17")
if [ "$FAST" -eq 0 ]; then
  SUITES+=("deployment_test.sh|15")
fi
SUITES+=("e2e_test.sh|15")
SUITES+=("test_app_local.sh|76")
SUITES+=("test_phase13_docker.sh|13")
SUITES+=("test_phase14_jenkins.sh|12")
SUITES+=("test_phase15_dockerhub.sh|12")
SUITES+=("test_phase16_minikube.sh|23")

PASS_SUITES=0
FAIL_SUITES=0
LOG_DIR="/tmp/phase17_logs"
mkdir -p "$LOG_DIR"

echo "============================================================"
echo " PHASE 17 — FINAL VERIFICATION"
echo " Mode: $([ "$FAST" -eq 1 ] && echo FAST || echo FULL)"
echo "============================================================"

for entry in "${SUITES[@]}"; do
  name="${entry%%|*}"
  expected="${entry##*|}"
  echo
  echo "--- $name (expect $expected checks) ---"
  if bash "$BASE/tests/$name" >"$LOG_DIR/$name.log" 2>&1; then
    result="$(grep -E 'RESULT:|ALL SUITES' "$LOG_DIR/$name.log" | tail -1)"
    [ -z "$result" ] && result="exit 0"
    echo "  PASS — $result"
    PASS_SUITES=$((PASS_SUITES+1))
  else
    result="$(grep -E 'RESULT:|FAIL|ERROR|error' "$LOG_DIR/$name.log" | tail -1)"
    echo "  FAIL — ${result:-non-zero exit}"
    echo "  Log: $LOG_DIR/$name.log"
    FAIL_SUITES=$((FAIL_SUITES+1))
  fi
done

echo
echo "============================================================"
echo " SUITES: $PASS_SUITES passed, $FAIL_SUITES failed"
echo " Logs:  $LOG_DIR"
echo "============================================================"
[ "$FAIL_SUITES" -eq 0 ]
