#!/usr/bin/env bash

failures=0

fail() {
    echo "FAIL: $1"
    failures=$((failures + 1))
}

pass() {
    echo "PASS: $1"
}

# Phase 1: Check structure
check_structure() {
    echo "Phase 1: Checking structure..."

    for dir in batches scripts tests/sample_batches; do
        if [[ -d "$dir" ]]; then
            pass "$dir exists"
        else
            fail "$dir is missing"
        fi
    done

    if [[ -f tests/expected_output.txt ]]; then
        pass "Expected output exists"
    else
        fail "Expected output is missing"
    fi
}

# Phase 2: Check scripts
check_scripts() {
    echo "Phase 2: Checking scripts..."

    local script
    local first_line
    local found=0

    for script in scripts/*.sh; do
        [[ -f "$script" ]] || continue
        found=1

        first_line=$(head -n 1 "$script")

        if [[ "$first_line" == "#!/usr/bin/env bash" || "$first_line" == "#!/bin/bash" ]]; then
            pass "$script has valid shebang"
        else
            fail "$script has invalid shebang"
        fi

        if [[ -x "$script" ]]; then
            pass "$script is executable"
        else
            fail "$script is not executable"
        fi

        if bash -n "$script"; then
            pass "$script syntax is valid"
        else
            fail "$script has syntax errors"
        fi
    done

    if (( found == 0 )); then
        fail "No scripts found"
    fi
}

# Phase 3: Check secrets
check_secrets() {
    echo "Phase 3: Checking secrets..."

    if grep -rnE --exclude="check_ledger.sh" \
        'CARD_NUMBER=|CVV=|SECRET_KEY=' batches/ scripts/; then
        fail "Secret detected"
    else
        pass "No secrets detected"
    fi
}

# Phase 4: Check CSV files
check_batches() {
    echo "Phase 4: Checking CSV files..."

    local file row tx_id category status amount extra
    local found=0

    for file in batches/*.csv; do
        [[ -f "$file" ]] || continue
        found=1

        if [[ ! -s "$file" ]]; then
            fail "$file is empty"
            continue
        fi

        row=0

        while IFS=, read -r tx_id category status amount extra || [[ -n "$tx_id$category$status$amount$extra" ]]; do
            row=$((row + 1))

            if [[ -z "$tx_id" || -z "$category" || -n "$extra" ]]; then
                fail "Invalid columns in $file row $row"
            elif [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
                fail "Invalid status in $file row $row"
            elif [[ ! "$amount" =~ ^[0-9]+$ ]]; then
                fail "Invalid amount in $file row $row"
            else
                pass "$file row $row is valid"
            fi
        done < "$file"
    done

    if (( found == 0 )); then
        fail "No CSV files found"
    fi
}

# Phase 5: Functional test
check_functional_test() {
    echo "Phase 5: Running functional test..."

    if diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then
        pass "Functional test passed"
    else
        fail "Functional test failed"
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

