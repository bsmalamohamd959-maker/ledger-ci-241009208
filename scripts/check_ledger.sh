#!/usr/bin/env bash
set -u

failures=0

check_structure() {
  local phase_ok=1
  local dirs=("batches" "scripts" "tests/sample_batches")
  local d

  for d in "${dirs[@]}"; do
    if [[ ! -d "$d" ]]; then
      echo "[FAIL] Missing required directory: $d" >&2
      phase_ok=0
    fi
  done

  if [[ ! -f "tests/expected_output.txt" ]]; then
    echo "[FAIL] Missing required file: tests/expected_output.txt" >&2
    phase_ok=0
  fi

  if (( phase_ok == 1 )); then
    echo "[PASS] Phase 1: Structure"
  else
    failures=$((failures + 1))
  fi
}

check_scripts() {
  local phase_ok=1
  local script first_line

  for script in scripts/*.sh; do
    [[ -e "$script" ]] || continue

    IFS= read -r first_line < "$script"
    first_line="${first_line%$'\r'}"
    if [[ "$first_line" != "#!/usr/bin/env bash" && "$first_line" != "#!/bin/bash" ]]; then
      echo "[FAIL] Invalid shebang in $script: $first_line" >&2
      phase_ok=0
    fi

    if [[ ! -x "$script" ]]; then
      echo "[FAIL] Script not executable: $script" >&2
      phase_ok=0
    fi

    if ! bash -n "$script" 2>/dev/null; then
      echo "[FAIL] Syntax error in $script" >&2
      phase_ok=0
    fi
  done

  if (( phase_ok == 1 )); then
    echo "[PASS] Phase 2: Script Hygiene & Syntax"
  else
    failures=$((failures + 1))
  fi
}

check_secrets() {
  local matches

  matches=$(grep -rnE --exclude="check_ledger.sh" '(CARD_NUMBER|CVV|SECRET_KEY)=' batches/ scripts/ 2>/dev/null || true)
  if [[ -n "$matches" ]]; then
    echo "[FAIL] Potential secret pattern found:" >&2
    echo "$matches" >&2
    failures=$((failures + 1))
  else
    echo "[PASS] Phase 3: Secret Scan"
  fi
}

check_batches() {
  local phase_ok=1
  local csv tx_id category status amount extra line_num

  for csv in batches/*.csv; do
    [[ -e "$csv" ]] || continue

    if [[ ! -s "$csv" ]]; then
      echo "[FAIL] Batch file is empty: $csv" >&2
      phase_ok=0
      continue
    fi

    line_num=0
    while IFS=, read -r tx_id category status amount extra; do
      line_num=$((line_num + 1))
      amount="${amount%$'\r'}"
      extra="${extra%$'\r'}"

      if [[ -z "$tx_id" && -z "$category" && -z "$status" && -z "$amount" && -z "$extra" ]]; then
        continue
      fi

      if [[ -z "$tx_id" || -z "$category" || -n "$extra" ]]; then
        echo "[FAIL] Invalid column count or empty required field in $csv:$line_num" >&2
        phase_ok=0
        continue
      fi

      if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
        echo "[FAIL] Invalid STATUS '$status' in $csv:$line_num" >&2
        phase_ok=0
      fi

      if [[ ! "$amount" =~ ^[0-9]+$ ]]; then
        echo "[FAIL] Invalid AMOUNT '$amount' in $csv:$line_num" >&2
        phase_ok=0
      fi
    done < "$csv"
  done

  if (( phase_ok == 1 )); then
    echo "[PASS] Phase 4: CSV Schema Validation"
  else
    failures=$((failures + 1))
  fi
}

check_functional_test() {
  if diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt >/dev/null; then
    echo "[PASS] Phase 5: Automated Functional Test"
  else
    echo "[FAIL] Functional test output differs from tests/expected_output.txt" >&2
    diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt >&2 || true
    failures=$((failures + 1))
  fi
}

check_structure
check_scripts
check_secrets
check_batches
check_functional_test

if (( failures == 0 )); then
  echo "RESULT: ALL CHECKS PASSED!"
  exit 0
else
  echo "RESULT: $failures CHECK(S) FAILED!" >&2
  exit 1
fi
