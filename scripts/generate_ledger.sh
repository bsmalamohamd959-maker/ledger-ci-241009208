#!/usr/bin/env bash
set -euo pipefail

target_dir="${1:-batches}"
maintainer_id="241009208"
high_value_limit=900

if [[ ! -d "$target_dir" ]]; then
  echo "Error: target directory '$target_dir' does not exist." >&2
  exit 1
fi

shopt -s nullglob
csv_files=("$target_dir"/*.csv)
shopt -u nullglob

if (( ${#csv_files[@]} == 0 )); then
  echo "Error: no .csv files found in '$target_dir'." >&2
  exit 1
fi

total_tx=0
approved_volume=0
total_issues=0
high_value_tx=0

declare -A cat_tx=()
declare -A cat_approved=()
declare -A cat_issues=()

for filepath in "${csv_files[@]}"; do
  while IFS=, read -r tx_id category status amount _extra; do
    amount="${amount%$'\r'}"
    [[ -z "$tx_id" ]] && continue

    total_tx=$((total_tx + 1))
    cat_tx["$category"]=$(( ${cat_tx["$category"]:-0} + 1 ))
    cat_approved["$category"]=${cat_approved["$category"]:-0}
    cat_issues["$category"]=${cat_issues["$category"]:-0}

    if [[ "$status" == "APPROVED" ]]; then
      approved_volume=$((approved_volume + amount))
      cat_approved["$category"]=$((cat_approved["$category"] + amount))
    elif [[ "$status" == "FLAGGED" || "$status" == "DECLINED" ]]; then
      total_issues=$((total_issues + 1))
      cat_issues["$category"]=$((cat_issues["$category"] + 1))
    fi

    if (( amount > high_value_limit )); then
      high_value_tx=$((high_value_tx + 1))
    fi
  done < "$filepath"
done

echo "# Payment Ledger Audit Report"
echo "-Maintainer ID: $maintainer_id"
echo "-Total Transactions: $total_tx"
echo "-Approved Volume: \$$approved_volume"
echo "-Flagged or Declined: $total_issues"
echo "-High-Value Transactions (>$high_value_limit): $high_value_tx"
echo ""
echo "## Breakdown by Category"

breakdown_lines=()
for category in "${!cat_tx[@]}"; do
  issues_count="${cat_issues[$category]:-0}"
  approved_amt="${cat_approved[$category]:-0}"
  tx_count="${cat_tx[$category]:-0}"

  if (( issues_count > 0 )); then
    status_tag="[REVIEW]"
  else
    status_tag="[CLEAR]"
  fi

  breakdown_lines+=("-${category}: ${tx_count} transactions (\$${approved_amt} approved, ${issues_count} issues) ${status_tag}")
done

if (( ${#breakdown_lines[@]} > 0 )); then
  printf '%s\n' "${breakdown_lines[@]}" | sort
fi
