#!/usr/bin/env bash

failures=0
shopt -s nullglob

check_structure() {
    local dir
    for dir in batches scripts tests tests/sample_batches; do
        if [[ -d "$dir" ]]; then
            echo "[PASS] Found $dir/"
        else
            echo "[FAIL] Missing directory: $dir/"
            ((failures++))
        fi
    done
    if [[ -f tests/expected_output.txt && -s tests/expected_output.txt ]]; then
        echo "[PASS] Found tests/expected_output.txt"
    else
        echo "[FAIL] Missing or empty tests/expected_output.txt"
        ((failures++))
    fi
}

check_scripts() {
    local script shebang
    for script in scripts/generate_ledger.sh scripts/check_ledger.sh; do
        if [[ ! -f "$script" ]]; then
            echo "[FAIL] Missing script: $script"
            ((failures++))
        fi
    done
    for script in scripts/*.sh; do
        shebang=$(head -n 1 "$script")
        if [[ "$shebang" != '#!/usr/bin/env bash' && "$shebang" != '#!/bin/bash' ]]; then
            echo "[FAIL] Incorrect Bash shebang: $script"
            ((failures++))
        elif [[ ! -x "$script" ]]; then
            echo "[FAIL] Not executable: $script"
            ((failures++))
        elif ! bash -n "$script"; then
            echo "[FAIL] Bash syntax error: $script"
            ((failures++))
        else
            echo "[PASS] Shebang, permissions and syntax: $script"
        fi
    done
}

check_secrets() {
    local pattern='CARD_NUMBER=|CVV=|SECRET_KEY='
    # Show only filenames and line numbers, and check grep's own status.
    grep -rnE --exclude="check_ledger.sh" "$pattern" batches/ scripts/ | cut -d: -f1,2
    case ${PIPESTATUS[0]} in
        0)
            echo "[FAIL] Secret marker found in the files listed above"
            ((failures++))
            ;;
        1) echo "[PASS] No secret markers found" ;;
        *)
            echo "[FAIL] Could not complete the secret scan"
            ((failures++))
            ;;
    esac
}

check_batches() {
    local file line_number invalid tx_id category status amount extra
    local LC_ALL=C max_int=9223372036854775807 approved_volume=0
    local -a files=(batches/*.csv)

    if (( ${#files[@]} == 0 )); then
        echo "[FAIL] No production CSV files in batches/"
        ((failures++))
        return
    fi

    for file in "${files[@]}"; do
        if [[ ! -f "$file" || ! -s "$file" || ! -r "$file" ]]; then
            echo "[FAIL] Empty or unreadable CSV: $file"
            ((failures++))
            continue
        fi
        line_number=0
        invalid=0
        while IFS=, read -r tx_id category status amount extra || [[ -n "$tx_id$category$status$amount$extra" ]]; do
            ((line_number++))
            if [[ -z "$tx_id" || -z "$category" || -n "$extra" ||
                  ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ||
                  ! "$amount" =~ ^[0-9]+$ ]]; then
                echo "[FAIL] Invalid CSV row at $file:$line_number" >&2
                ((failures++))
                invalid=1
                continue
            fi

            # Remove the leading zero prefix without converting to a number.
            amount=${amount#"${amount%%[!0]*}"}
            if [[ -z "$amount" ]]; then
                echo "[FAIL] Invalid CSV row at $file:$line_number: amount must be positive" >&2
                ((failures++))
                invalid=1
                continue
            fi
            # Only use arithmetic after the normalized decimal fits in a signed integer.
            if [[ ${#amount} -gt ${#max_int} ||
                  ( ${#amount} -eq ${#max_int} && "$amount" > "$max_int" ) ]]; then
                echo "[FAIL] Amount exceeds signed 64-bit range at $file:$line_number" >&2
                ((failures++))
                invalid=1
                continue
            fi
            if [[ "$status" == APPROVED ]]; then
                if (( amount > max_int - approved_volume )); then
                    echo "[FAIL] Approved volume exceeds signed 64-bit range at $file:$line_number" >&2
                    ((failures++))
                    invalid=1
                else
                    ((approved_volume += amount))
                fi
            fi
        done < "$file"
        # read cannot distinguish an empty fifth field from an absent one.
        if (( invalid == 0 )) && grep -q ',$' "$file"; then
            echo "[FAIL] Invalid CSV row in $file: trailing empty column" >&2
            ((failures++))
            invalid=1
        fi
        if (( invalid == 0 )); then
            echo "[PASS] Valid CSV: $file"
        fi
    done
}

check_functional_test() {
    local diff_status generator_status
    diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt
    diff_status=$?
    # Bash stores the process substitution PID in $! independently of diff's status.
    wait "$!"
    generator_status=$?

    if (( generator_status != 0 )); then
        echo "[FAIL] Sample report generator exited with status $generator_status" >&2
        ((failures++))
    elif (( diff_status != 0 )); then
        echo "[FAIL] Sample report differs from expected output"
        ((failures++))
    else
        echo "[PASS] Sample report matches expected output"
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
