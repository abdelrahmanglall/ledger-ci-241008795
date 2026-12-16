#!/usr/bin/env bash
export LC_ALL=C
shopt -s nullglob
failures=0

check_structure() {
    local dir file
    for dir in batches scripts tests/sample_batches; do
        if [[ ! -d "$dir" ]]; then
            echo "[FAIL] Missing directory: $dir" >&2
            ((failures += 1))
        fi
    done
    for file in scripts/{check_ledger,generate_ledger}.sh tests/expected_output.txt tests/sample_batches/sample.csv; do
        if [[ ! -f "$file" ]]; then
            echo "[FAIL] Missing file: $file" >&2
            ((failures += 1))
        fi
    done
}

check_scripts() {
    local script first_line
    for script in scripts/*.sh; do
        first_line=$(head -n 1 "$script")
        if [[ $first_line != '#!/usr/bin/env bash' && $first_line != '#!/bin/bash' ]]; then
            echo "[FAIL] Invalid shebang: $script" >&2
            ((failures += 1))
        fi
        if [[ ! -x "$script" ]]; then
            echo "[FAIL] Not executable: $script" >&2
            ((failures += 1))
        fi
        if ! bash -n "$script"; then
            echo "[FAIL] Syntax error: $script" >&2
            ((failures += 1))
        fi
    done
}

check_secrets() {
    local code
    # Suppress the matching lines so values never appear in CI logs.
    grep -rnE --exclude="check_ledger.sh" 'CARD_NUMBER=|CVV=|SECRET_KEY=' batches/ scripts/ >/dev/null
    code=$?
    case "$code" in
        1) return 0 ;;
        0) echo "[FAIL] Secret marker found in batches/ or scripts/" >&2 ;;
        *) echo "[FAIL] Secret scan could not finish" >&2 ;;
    esac
    ((failures += 1))
}

check_batches() {
    local file line tx_id category status amount extra
    local files=(batches/*.csv)
    if (( ${#files[@]} == 0 )); then
        echo "[FAIL] No production CSV files" >&2
        ((failures += 1))
    fi
    for file in "${files[@]}"; do
        if [[ ! -f "$file" || ! -s "$file" || ! -r "$file" ]]; then
            echo "[FAIL] Empty or unreadable batch: $file" >&2
            ((failures += 1))
            continue
        fi
        # Bash read discards a trailing empty field. Check for a fourth comma too.
        if grep -qE '^([^,]*,){4}' "$file"; then
            echo "[FAIL] Extra column in $file" >&2
            ((failures += 1))
        fi
        line=0
        while IFS=, read -r tx_id category status amount extra ||
              [[ -n "$tx_id$category$status$amount$extra" ]]; do
            ((line += 1))
            amount=${amount%$'\r'}
            if [[ -z "$tx_id" || -z "$category" || -n "$extra" ]]; then
                echo "[FAIL] Invalid columns at $file:$line" >&2
                ((failures += 1))
            fi
            if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
                echo "[FAIL] Invalid status at $file:$line" >&2
                ((failures += 1))
            fi
            if [[ ! "$amount" =~ ^[0-9]+$ || "$amount" =~ ^0+$ ]]; then
                echo "[FAIL] Expected a positive integer at $file:$line" >&2
                ((failures += 1))
            fi
        done < "$file"
    done
}

check_functional_test() {
    local expected=tests/expected_output.txt
    if ! diff -u <(./scripts/generate_ledger.sh tests/sample_batches) "$expected"; then
        echo "[FAIL] Sample report differs from the expected output" >&2
        ((failures += 1))
    fi
}

for phase in check_structure check_scripts check_secrets check_batches check_functional_test; do
    echo "[RUN] $phase"
    "$phase"
done
if (( failures > 0 )); then
    echo "RESULT: $failures CHECK(S) FAILED!" >&2
    exit 1
fi
echo "RESULT: ALL CHECKS PASSED!"
exit 0
