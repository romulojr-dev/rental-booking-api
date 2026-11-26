#!/usr/bin/env bash
# Scorecard gates S1, S2, S4, S5 (README). Run after `./mvnw verify`.
# Fails unless each named test class ran with at least one test, and with
# 0 failures, 0 errors and 0 skips. S3 (coverage) is JaCoCo's check in
# pom.xml; S6 (live health) is the deploy-health CI job.
#
#   bash scripts/check-gates.sh [surefire-reports-dir]
set -euo pipefail

REPORTS="${1:-target/surefire-reports}"
GATES=(
  "S1:BookingConcurrencyTest"
  "S2:OverlapConstraintTest"
  "S4:ProtectedRoutesTest"
  "S5:ErrorContractTest"
)

# One attribute of the <testsuite> element in a Surefire XML report.
attr() { # file, name
  grep -o "<testsuite [^>]*" "$1" | head -n 1 | grep -oE " $2=\"[0-9]+\"" | grep -oE "[0-9]+" || echo 0
}

status=0
for gate in "${GATES[@]}"; do
  id="${gate%%:*}"
  name="${gate#*:}"
  # TEST-<package>.<Name>.xml; nested classes add $Inner, which we ignore.
  file="$(find "$REPORTS" -maxdepth 1 -name "TEST-*.${name}.xml" 2>/dev/null | head -n 1)"
  if [[ -z "$file" ]]; then
    echo "missing: $name ($id)"
    status=1
    continue
  fi
  tests="$(attr "$file" tests)"
  failures="$(attr "$file" failures)"
  errors="$(attr "$file" errors)"
  skipped="$(attr "$file" skipped)"
  if [[ "$tests" -eq 0 || "$failures" -ne 0 || "$errors" -ne 0 || "$skipped" -ne 0 ]]; then
    echo "failed: $name ($id): tests=$tests failures=$failures errors=$errors skipped=$skipped"
    status=1
  else
    echo "passed: $name ($id): $tests tests"
  fi
done
exit "$status"
