#!/usr/bin/env bash
# Runs every test program:
#   tests/valid/*   must parse successfully (exit code 0)
#   tests/invalid/* must be rejected        (non-zero exit code)
#   tests/quads/*.ksh must succeed and generate the quadruples in the matching .quads file

BIN=./koshary
pass=0
fail=0

run() {
    local file=$1 expect=$2
    $BIN "$file" > /tmp/cmp403_out.txt 2>&1
    local code=$?
    if { [ "$expect" = ok ] && [ $code -eq 0 ]; } || { [ "$expect" = err ] && [ $code -ne 0 ]; }; then
        echo "  PASS  $file"
        pass=$((pass + 1))
    else
        echo "  FAIL  $file (expected $expect, exit code $code)"
        sed 's/^/        /' /tmp/cmp403_out.txt
        fail=$((fail + 1))
    fi
}

# The QUADRUPLES section of the program's output (CR stripped for Windows checkouts).
quads_of() {
    tr -d '\r' | awk '/^========== QUADRUPLES/ { on = 1; next } /^==========/ { on = 0 } on'
}

# tests/quads/NN_name.ksh must succeed and print exactly the quads in NN_name.quads
run_quads() {
    local file=$1 expected=${1%.ksh}.quads
    $BIN "$file" > /tmp/cmp403_out.txt 2>&1
    local code=$?
    if [ ! -f "$expected" ]; then
        echo "  FAIL  $file (missing $expected)"
        fail=$((fail + 1))
    elif [ $code -eq 0 ] && diff <(quads_of < /tmp/cmp403_out.txt) <(tr -d '\r' < "$expected") > /tmp/cmp403_diff.txt; then
        echo "  PASS  $file"
        pass=$((pass + 1))
    elif [ $code -ne 0 ]; then
        echo "  FAIL  $file (expected ok, exit code $code)"
        sed 's/^/        /' /tmp/cmp403_out.txt
        fail=$((fail + 1))
    else
        echo "  FAIL  $file (quadruples differ from $expected)"
        sed 's/^/        /' /tmp/cmp403_diff.txt
        fail=$((fail + 1))
    fi
}

echo "Valid programs:"
for f in tests/valid/*;   do run "$f" ok;  done
echo "Invalid programs:"
for f in tests/invalid/*; do run "$f" err; done
echo "Quadruple programs:"
for f in tests/quads/*.ksh; do run_quads "$f"; done

echo
echo "$pass passed, $fail failed"
[ $fail -eq 0 ]
