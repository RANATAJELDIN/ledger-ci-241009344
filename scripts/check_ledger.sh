#!/usr/bin/env bash

failures=0

fail() {
    echo "FAIL: $1"
    ((failures++))
}

pass() {
    echo "PASS: $1"
}

# Phase 1: Check project structure
check_structure() {
    echo "Phase 1: Checking project structure..."

    local required_dirs=("batches" "scripts" "tests/sample_batches")

    for dir in "${required_dirs[@]}"; do
        if [[ -d "$dir" ]]; then
            pass "Directory $dir exists"
        else
            fail "Directory $dir is missing"
        fi
    done

    if [[ -f "tests/expected_output.txt" ]]; then
        pass "Expected output file exists"
    else
        fail "Expected output file is missing"
    fi
}

# Phase 2: Check scripts
check_scripts() {
    echo "Phase 2: Checking scripts..."

    local found=0
    local script
    local first_line

    for script in scripts/*.sh; do
        [[ -f "$script" ]] || continue
        found=1

        first_line=$(head -n 1 "$script")

        if [[ "$first_line" == "#!/usr/bin/env bash" || "$first_line" == "#!/bin/bash" ]]; then
            pass "$script has a valid shebang"
        else
            fail "$script has an invalid shebang"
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
        fail "No shell scripts found"
    fi
}

# Phase 3: Scan for secrets
check_secrets() {
    echo "Phase 3: Scanning for secrets..."

    if grep -rnE --exclude="check_ledger.sh" \
        'CARD_NUMBER=|CVV=|SECRET_KEY=' batches/ scripts/; then
        fail "Potential secret detected"
    else
        pass "No secrets detected"
    fi
}

# Phase 4: Validate CSV batches
check_batches() {
    echo "Phase 4: Validating CSV batches..."

    local found=0
    local file
    local tx_id category status amount extra
    local row=0

    for file in batches/*.csv; do
        [[ -f "$file" ]] || continue
        found=1

        if [[ ! -s "$file" ]]; then
            fail "$file is empty"
            continue
        fi

        pass "$file is not empty"
        row=0

        while IFS=, read -r tx_id category status amount extra || [[ -n "$tx_id$category$status$amount$extra" ]]; do
            ((row++))

            if [[ -z "$tx_id" || -z "$category" || -n "$extra" ]]; then
                fail "Invalid columns in $file at row $row"
                continue
            fi

            if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
                fail "Invalid status in $file at row $row"
                continue
            fi

            if [[ ! "$amount" =~ ^[0-9]+$ ]]; then
                fail "Invalid amount in $file at row $row"
                continue
            fi

            pass "$file row $row is valid"
        done < "$file"
    done

    if (( found == 0 )); then
        fail "No CSV batch files found"
    fi
}

# Phase 5: Run functional test
check_functional_test() {
    echo "Phase 5: Running functional test..."

    if diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then
        pass "Functional test passed"
    else
        fail "Functional test failed"
    fi
}

# Run all five phases
check_structure
check_scripts
check_secrets
check_batches
check_functional_test

# Final result
if (( failures == 0 )); then
    echo "RESULT: ALL CHECKS PASSED!"
    exit 0
else
    echo "RESULT: $failures CHECK(S) FAILED!" >&2
    exit 1
fi
