#!/usr/bin/env bash
# Runs every test program:
#   tests/valid/*   must parse successfully (exit code 0)
#   tests/invalid/* must be rejected        (non-zero exit code)
#   tests/quads/*.ksh must succeed and generate the quadruples in the matching .quads file
#   tests/syntax_errors/*   must report several syntax errors in one run (error recovery)
#   tests/semantic_errors/* must report exactly the semantic errors they expect
#
# Directives for syntax_errors / semantic_errors, written as comments in the test
# (at the end, so they do not shift line numbers):
#   // syntax-errors: N    exact number of lexical + syntax errors (default 0)
#   // expect: TEXT        TEXT must appear in the output, e.g. "[ERROR] line 3: ..."
# The number of [ERROR] lines must equal the number of "// expect: [ERROR]" lines,
# so an extra or cascading semantic error fails the test. Warnings are only
# checked when a directive names them.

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

# run_diag FILE MIN_SYNTAX_ERRORS
run_diag() {
    local file=$1 min_syntax=$2
    local src out=/tmp/cmp403_out.txt
    src=$(tr -d '\r' < "$file")
    $BIN "$file" 2>/dev/null | tr -d '\r' > "$out"
    local code=${PIPESTATUS[0]}

    local want_syn got_syn want_err got_err problems=""
    want_syn=$(printf '%s\n' "$src" | sed -n 's|^// syntax-errors: *\([0-9][0-9]*\).*|\1|p' | head -n 1)
    want_syn=${want_syn:-0}
    got_syn=$(awk '/^========== SYNTAX ERRORS/ { on = 1; next } /^==========/ { on = 0 } on && /^  /' "$out" | wc -l)
    want_err=$(printf '%s\n' "$src" | grep -c '^// expect: \[ERROR\]')
    got_err=$(grep -c '^  \[ERROR\]' "$out")

    [ "$want_syn" -ge "$min_syntax" ] || problems+="a recovery test needs at least $min_syntax syntax errors"$'\n'
    [ "$got_syn" -eq "$want_syn" ] || problems+="expected $want_syn lexical/syntax error(s), got $got_syn"$'\n'
    [ "$got_err" -eq "$want_err" ] || problems+="expected $want_err semantic error(s), got $got_err"$'\n'
    while IFS= read -r line; do
        grep -qF -- "$line" "$out" || problems+="missing: $line"$'\n'
    done < <(printf '%s\n' "$src" | sed -n 's|^// expect: ||p')
    if [ $((want_syn + want_err)) -gt 0 ] && [ "$code" -eq 0 ]; then
        problems+="expected a non-zero exit code"$'\n'
    elif [ $((want_syn + want_err)) -eq 0 ] && [ "$code" -ne 0 ]; then
        problems+="expected exit code 0, got $code"$'\n'
    fi

    if [ -z "$problems" ]; then
        echo "  PASS  $file"
        pass=$((pass + 1))
    else
        echo "  FAIL  $file"
        printf '%s' "$problems" | sed 's/^/        /'
        awk '/^========== SYNTAX ERRORS/ { on = 1 } /^========== SYMBOL TABLE/ { on = 0 } on' "$out" | sed 's/^/        | /'
        fail=$((fail + 1))
    fi
}

echo "Valid programs:"
for f in tests/valid/*;   do run "$f" ok;  done
echo "Invalid programs:"
for f in tests/invalid/*; do run "$f" err; done
echo "Quadruple programs:"
for f in tests/quads/*.ksh; do run_quads "$f"; done
echo "Syntax error recovery programs:"
for f in tests/syntax_errors/*.ksh; do run_diag "$f" 2; done
echo "Semantic error programs:"
for f in tests/semantic_errors/*.ksh; do run_diag "$f" 0; done

echo
echo "$pass passed, $fail failed"
[ $fail -eq 0 ]
