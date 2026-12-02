#!/usr/bin/env bash
# Runs every test program:
#   tests/valid/*   must parse successfully (exit code 0)
#   tests/invalid/* must be rejected        (non-zero exit code)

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

echo "Valid programs:"
for f in tests/valid/*;   do run "$f" ok;  done
echo "Invalid programs:"
for f in tests/invalid/*; do run "$f" err; done

echo
echo "$pass passed, $fail failed"
[ $fail -eq 0 ]
