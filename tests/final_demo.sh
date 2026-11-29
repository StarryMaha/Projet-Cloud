#!/usr/bin/env bash
# Phase 11 — Final Demonstration
# Runs all verification suites in sequence and prints a combined summary.

set -u
BASE="/mnt/c/Users/admin/Desktop/Projet Cloud/centralized-user-management"

echo "############################################################"
echo "#  FINAL DEMONSTRATION — Centralized User Management        #"
echo "############################################################"
echo
echo "Date: $(date)"
echo "Host: $(hostname)"
echo

SUITES=(
  "Smoke test|smoke_test_all.sh"
  "End-to-end test|e2e_test.sh"
  "Deployment recovery test|deployment_test.sh"
)

RESULTS=()
OVERALL_OK=1

for entry in "${SUITES[@]}"; do
  name="${entry%%|*}"
  script="${entry##*|}"
  echo "============================================================"
  echo " $name"
  echo "============================================================"
  output="$(bash "$BASE/tests/$script" 2>&1)"
  echo "$output" | grep -E "RESULT:|\[FAIL\]" || true
  if echo "$output" | grep -qE "RESULT: [0-9]+ passed, 0 failed"; then
    RESULTS+=("PASS  $name")
  else
    RESULTS+=("FAIL  $name")
    OVERALL_OK=0
  fi
  echo
done

echo "============================================================"
echo " COMBINED SUMMARY"
echo "============================================================"
for r in "${RESULTS[@]}"; do echo "  $r"; done
echo
if [ "$OVERALL_OK" -eq 1 ]; then
  echo "  ALL SUITES PASSED — system fully verified."
else
  echo "  ONE OR MORE SUITES FAILED — review output above."
fi
echo "============================================================"
[ "$OVERALL_OK" -eq 1 ]
