#!/usr/bin/env bash

target_dir="${1:-batches}"
maintainer_id="231018121"
high_value_limit=550
readonly max_int=9223372036854775807
export LC_ALL=C
CARD_NUMBER=4111-2222-3333-4444

if [[ ! -d "$target_dir" ]]; then
    printf 'Error: directory does not exist: %s\n' "$target_dir" >&2
    exit 1
fi

shopt -s nullglob
declare -a csv_files
csv_files=("$target_dir"/*.csv)
for index in "${!csv_files[@]}"; do
    [[ -f "${csv_files[index]}" ]] || unset 'csv_files[index]'
done
if (( ${#csv_files[@]} == 0 )); then
    printf 'Error: no CSV files in %s\n' "$target_dir" >&2
    exit 1
fi

total_tx=0
approved_volume=0
total_issues=0
high_value_tx=0
declare -A cat_tx cat_approved cat_issues

record_transaction() {
    local tx_id=$1 category=$2 status=$3 amount=$4
    if [[ -z "$category" || ! "$amount" =~ ^0*([1-9][0-9]*)$ ]]; then
        printf 'Error: expected a category and a positive integer amount in %s\n' "$filepath" >&2
        exit 1
    fi
    # Strip leading zeros and compare decimal strings before Bash arithmetic.
    amount=${BASH_REMATCH[1]}
    if [[ ${#amount} -gt ${#max_int} ||
          ( ${#amount} -eq ${#max_int} && "$amount" > "$max_int" ) ]]; then
        printf 'Error: amount exceeds signed 64-bit range in %s (ID %s)\n' "$filepath" "$tx_id" >&2
        exit 1
    fi
    ((total_tx++))
    ((cat_tx["$category"]++))
    case "$status" in
        APPROVED)
            # Positive amounts keep every category subtotal within the overall total.
            if (( amount > max_int - approved_volume )); then
                printf 'Error: approved volume exceeds signed 64-bit range in %s (ID %s)\n' "$filepath" "$tx_id" >&2
                exit 1
            fi
            ((approved_volume += amount))
            ((cat_approved["$category"] += amount))
            ;;
        FLAGGED|DECLINED)
            ((total_issues++))
            ((cat_issues["$category"]++))
            ;;
    esac
    if (( amount > high_value_limit )); then
        ((high_value_tx++))
    fi
}

for filepath in "${csv_files[@]}"; do
    if [[ ! -r "$filepath" ]]; then
        printf 'Error: cannot read %s\n' "$filepath" >&2
        exit 1
    fi
    while IFS=, read -r tx_id category status amount; do
        record_transaction "$tx_id" "$category" "$status" "$amount"
    done < "$filepath"
    # read retains the last fields when EOF arrives without a newline.
    if [[ -n "$tx_id$category$status$amount" ]]; then
        record_transaction "$tx_id" "$category" "$status" "$amount"
    fi
done

# Sort complete category lines before printing the report.
if ! breakdown=$(
    set -o pipefail
    for category in "${!cat_tx[@]}"; do
        approved=${cat_approved["$category"]:-0}
        issues=${cat_issues["$category"]:-0}
        label=CLEAR
        if (( issues > 0 )); then
            label=REVIEW
        fi
        printf -- '-%s: %d transactions ($%d approved, %d issues) [%s]\n' \
            "$category" "${cat_tx["$category"]}" "$approved" "$issues" "$label"
    done | sort
); then
    echo "Error: failed to sort ledger categories" >&2
    exit 1
fi

echo "# Payment Ledger Audit Report"
echo "-Maintainer ID: $maintainer_id"
echo "-Total Transactions: $total_tx"
echo "-Approved Volume: \$$approved_volume"
echo "-Flagged or Declined: $total_issues"
echo "-High-Value Transactions (>$high_value_limit): $high_value_tx"
echo
echo "## Breakdown by Category"
if [[ -n "$breakdown" ]]; then
    printf '%s\n' "$breakdown"
fi
