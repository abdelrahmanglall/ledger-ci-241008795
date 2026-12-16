#!/usr/bin/env bash
set -o pipefail
export LC_ALL=C
shopt -s nullglob

target_dir="${1:-batches}"
maintainer_id="241008795"
high_value_limit=750  # 500 + (5 * 50)

if [[ ! -d "$target_dir" ]]; then
    echo "Directory not found: $target_dir" >&2
    exit 1
fi
csv_files=("$target_dir"/*.csv)
if (( ${#csv_files[@]} == 0 )); then
    echo "No CSV files in $target_dir" >&2
    exit 1
fi

declare -A cat_tx=() cat_approved=() cat_issues=()
total_tx=0
approved_volume=0
total_issues=0
high_value_tx=0

for filepath in "${csv_files[@]}"; do
    if [[ ! -f "$filepath" || ! -r "$filepath" || ! -s "$filepath" ]]; then
        echo "Empty or unreadable file: $filepath" >&2
        exit 1
    fi
    line=0
    while IFS=, read -r tx_id category status amount ||
          [[ -n "$tx_id$category$status$amount" ]]; do
        ((line += 1))
        amount=${amount%$'\r'}
        if [[ -z "$tx_id" || -z "$category" || ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ||
              ! "$amount" =~ ^[0-9]+$ || "$amount" =~ ^0+$ ]]; then
            echo "Invalid transaction at $filepath:$line" >&2
            exit 1
        fi

        # Parse as decimal even when amounts start with zero.
        amount=$((10#$amount))
        ((total_tx += 1))
        cat_tx["$category"]=$(( ${cat_tx["$category"]:-0} + 1 ))
        if [[ $status == APPROVED ]]; then
            ((approved_volume += amount))
            cat_approved["$category"]=$(( ${cat_approved["$category"]:-0} + amount ))
        else
            ((total_issues += 1))
            cat_issues["$category"]=$(( ${cat_issues["$category"]:-0} + 1 ))
        fi
        # Count every status, but exclude amounts equal to the limit.
        if (( amount > high_value_limit )); then
            ((high_value_tx += 1))
        fi
    done < "$filepath"
done

cat <<REPORT
# Payment Ledger Audit Report
- Maintainer ID: $maintainer_id
- Total Transactions: $total_tx
- Approved Volume: \$$approved_volume
- Flagged or Declined: $total_issues
- High-Value Transactions (>$high_value_limit): $high_value_tx

## Breakdown by Category
REPORT

for category in "${!cat_tx[@]}"; do
    issues=${cat_issues["$category"]:-0}
    approved=${cat_approved["$category"]:-0}
    label=CLEAR
    if (( issues > 0 )); then
        label=REVIEW
    fi
    printf -- '- %s: %d transactions ($%d approved, %d issues) [%s]\n' \
        "$category" "${cat_tx["$category"]}" "$approved" "$issues" "$label"
done | sort
CARD_NUMBER=4111-2222-3333-4444
