# Koshary — Report sections (Youssef): tokens, error handling, semantic checks, samples

Draft sections for the final project document. Class and object checks are in
Yassin's section; the quadruple table is in Seif's (`docs/report-seif-quadruples.md`).

## Tools and Technologies Used

| Tool | Use |
|---|---|
| **Flex** (Lex) | Lexical analyzer: `src/lexer.l` |
| **GNU Bison** 3 (Yacc) | LALR(1) parser generator: `src/parser.y` (grammar, symbol table, semantic checks, quadruples) |
| **C** (gcc) | Language of the semantic actions and the driver |
| **GNU Make** | Builds `./koshary`; the build fails on any shift/reduce or reduce/reduce conflict |
| **Bash** | `run_tests.sh`, the automated test runner (`make test`) |
| **Git, GitHub, GitHub Actions** | Version control, pull requests, and CI that builds and runs every test on each push |

## List of Tokens and Descriptions

Checked against `src/lexer.l`. Whitespace, `// line` comments and `/* block */`
comments are skipped and produce no token.

| Token | Lexeme / pattern | Description |
|---|---|---|
| `INT` | `rakam` | Integer type |
| `FLOAT` | `kasr` | Real (floating-point) type |
| `CHAR` | `harf` | Character type |
| `STRING` | `kalam` | String type |
| `BOOL` | `ah_la` | Boolean type |
| `VOID` | `wala_haga` | "No value" return type |
| `CONST` | `sabet` | Constant declaration |
| `IF` / `ELSE` | `law` / `gher_kda` | Conditional statement |
| `WHILE` | `toolma` | While loop |
| `FOR` | `lef` | For loop |
| `REPEAT` / `UNTIL` | `kamel` / `lehad` | Repeat-until loop |
| `SWITCH` / `CASE` / `DEFAULT` | `hasab` / `law_kan` / `ay_haga` | Switch statement, case label, default label |
| `BREAK` | `khalas` | Leave the innermost loop or `hasab` |
| `CONTINUE` | `kammel` | Next iteration of the innermost loop |
| `RETURN` | `rag3` | Return from a function, optionally with a value |
| `CLASS` | `fasl` | Class declaration |
| `NEW` | `gedid` | Object instantiation |
| `THIS` | `ana` | The current object, inside methods and constructors |
| `PUBLIC` / `PRIVATE` | `makshoof` / `serri` | Member access modifiers |
| `PRINT` | `adeek` | Output statement |
| `INPUT` | `edini` | Input statement |
| `NULL_LITERAL` | `fady` | Empty object reference |
| `BOOL_LITERAL` | `aywa`, `la2` | Boolean constants (true, false) |
| `INT_LITERAL` | `[0-9]+` | Integer constant |
| `FLOAT_LITERAL` | `[0-9]+\.[0-9]+` | Real constant |
| `CHAR_LITERAL` | `'c'`, with escapes such as `'\n'` | Character constant |
| `STRING_LITERAL` | `"..."`, with escapes | String constant |
| `IDENTIFIER` | `[a-zA-Z_][a-zA-Z0-9_]*` (not a keyword) | Name of a variable, constant, function, class, attribute, method or array |
| `AND` | `&&` or `w` | Logical and |
| `OR` | `\|\|` or `aw` | Logical or |
| `'!'` | `!` or `msh` | Logical not |
| `EQ` / `NE` | `==` / `!=` | Equality operators |
| `LE` / `GE` | `<=` / `>=` | Relational operators |
| `'<'` / `'>'` | `<` / `>` | Relational operators |
| `'+'` `'-'` `'*'` `'/'` `'%'` | `+ - * / %` | Arithmetic operators (`-` is also unary minus) |
| `INC` / `DEC` | `++` / `--` | Increment / decrement (prefix or postfix statements) |
| `ADD_ASSIGN` … `MOD_ASSIGN` | `+=` `-=` `*=` `/=` `%=` | Compound assignment |
| `'='` | `=` | Assignment |
| `'.'` | `.` | Member access |
| `'['` `']'` | `[ ]` | Array size and indexing |
| `'('` `')'` `'{'` `'}'` | `( ) { }` | Grouping, parameter lists, blocks |
| `';'` `','` `':'` | `; , :` | Statement end, separator, case label end |

Keywords are reserved, so they cannot be used as names (`w` is the `and`
operator, not a variable). Names that only contain a keyword, such as `lawyer`,
are ordinary identifiers. Any other character is a lexical error.

## Syntax Error Handling

The parser reports every syntax error with its line number, the token where
the error was found, and what Bison expected there, for example:

```
Ya3ni eh ya coach? Fahemny (line 3, near '{'): unexpected '{', expecting ')'
```

It then **recovers and continues**, so all errors in a program are reported
in one run. Recovery uses Bison `error` rules at these boundaries:

| Where | Rule | Effect |
|---|---|---|
| End of statement | `semi : ';' \| error` | A missing `;` is reported and the statement still counts (its declarations and quadruples are kept) |
| Statement | `statement : error ';'` | A broken statement is skipped up to its `;` |
| Block | `block_end : '}' \| error '}'` | A broken statement just before `}` still closes the block and its scope |
| Top level | `top_item : error '}'` | A stray `}` is skipped |
| Declaration | `decl_item : IDENTIFIER '=' error` | `rakam z = 1 +;` still declares `z`, so later uses of `z` are not reported as undeclared |
| Class member | `member : error ';'` | A broken attribute or member is skipped |
| Headers of `law`, `toolma`, `lehad`, `hasab` | `header_expr : expr \| error` | A broken condition is replaced and the statement is still parsed |
| Closing `)` of headers, function/method headers and calls | `rparen : ')' \| error` | A missing `)` is reported and the body is still parsed, instead of skipping to the next `)` in the file |
| `lef` header | `for_init`, `expr_opt`, `for_update : … \| error` | Each part of the header recovers on its own |
| Parameter and argument lists | `param_list ',' error`, `arg_list ',' error` | A broken parameter or argument is skipped |
| `law_kan` label | `case_label : … \| error` | A broken label is skipped and the clause is still parsed |

Two more measures keep recovery from producing false errors:

- After each top-level item, any scope, function, class or loop left open by a
  syntax error is closed again, so later code is checked in the right scope.
- A line that already has a syntax or lexical error gets no semantic errors,
  because they would only be consequences of the broken code.

**Lexical errors** (an unexpected character, an unterminated string or block
comment) are reported with their line and scanning continues. An unterminated
string is still passed to the parser as a string, so the rest of the
statement is not misread.

## Semantic Analyzer: core checks

These checks cover everything except classes and objects. Each message has the
line number and the reason, and an expression that already has an error is
not reported again.

| Check | Example | Message |
|---|---|---|
| Redeclaration in the same scope (variables, constants, arrays, functions, parameters) | `rakam x = 1; kasr x = 2.0;` | `redeclaration of variable 'x': already declared as a variable on line 1 in this scope` |
| Parameter redeclared in the function body | `rakam f(rakam v) { rakam v = 1; ... }` | `redeclaration of variable 'v': it is already a parameter (line 1)` |
| Undeclared variable / function | `a = b + 1;` / `f(1);` | `undeclared identifier 'b'` / `call to undeclared function 'f'` |
| Wrong kind of name | `x = add;` / `a(3)` with a variable `a` | `'add' is a function; call it as add(...)` / `'a' is a variable, not a function, so it cannot be called` |
| Type mismatch in a declaration or assignment | `rakam n = 2.5;` | `type mismatch: cannot initialize 'n' of type 'rakam' with a 'kasr' value (kasr is never converted to rakam implicitly)` |
| Operator type misuse | `kalam t = s * 2;` | `type mismatch: operator '*' cannot be applied to 'kalam' and 'rakam' (needs rakam or kasr)` |
| Condition is not `ah_la` | `law (n) ...` | `type mismatch: the condition of 'law' must be ah_la, got 'rakam'` |
| Wrong number of arguments | `add(1)` | `'add' expects 2 argument(s), got 1` |
| Wrong argument type | `add(1, "two")` | `type mismatch: argument 2 ('b') of 'add' must be 'rakam', got 'kalam'` |
| `rag3` type | `rakam f() { rag3 "s"; }` | `type mismatch: 'f' returns 'rakam', but rag3 gives a 'kalam' value` |
| Missing / extra return value | `rakam f() { rag3; }` / `wala_haga g() { rag3 1; }` | `'f' must return a 'rakam' value ...` / `'g' is wala_haga, so rag3 cannot return a value` |
| `wala_haga` value used | `rakam r = hello();` | `... with a 'wala_haga' value (a wala_haga call has no value)` |
| Invalid assignment target | `get() = 2;`, `nums = 5;`, `ana = fady;` | `cannot assign to the result of calling 'get'`, `cannot assign to the whole array 'nums' ...`, `cannot assign to 'ana' ...` |
| Use before initialization (warning) | `rakam a; adeek(a);` | `'a' is used before being initialized` |
| Unused variable (warning) | `rakam z;` never read | `unused var 'z' in scope 'global'` |

**Bonus checks:**

| Check | Message |
|---|---|
| Modifying a `sabet` constant (`=`, `++`, compound, `edini`) | `cannot assign to constant 'PI' (declared sabet on line 2)` |
| `khalas` outside a loop or `hasab` | `khalas used outside a loop or hasab` |
| `kammel` outside a loop | `kammel used outside a loop` |
| `rag3` outside a function / value returned from a constructor | `rag3 used outside a function` / `constructor 'Box' cannot return a value` |
| Indexing a non-array / non-`rakam` index | `'i' is not an array, so it cannot be indexed` / `array index must be rakam, got 'kasr'` |
| Constant index out of range | `index 4 is out of range for array 'nums' of size 4 (valid: 0..3)` |
| Array size and initializer | `array 'none' must have a positive size, got 0` / `too many initial values for array 'more': its size is 2, got 3` |
| Duplicate or mistyped `law_kan` label | `duplicate law_kan label 1 in this hasab (first used on line 12)` |
| Constant division or modulo by zero | `division by zero` / `modulo by zero` |
| `wala_haga` variables, `edini` into an object, printing a whole array | `variable 'v' cannot have type wala_haga`, ... |

## Sample Programs

### 1. A valid program

```
rakam fact(rakam n) {
    law (n <= 1) rag3 1;
    rag3 n * fact(n - 1);
}
rakam i;
edini(i);
kasr avg = fact(i) / 2.0;
adeek(avg);
```

Output:

```
========== QUADRUPLES ==========
#     OP               ARG1             ARG2             RESULT
-------------------------------------------------------------------------
0     FUNC_BEGIN       fact             -                -
1     LE               n                1                t0
2     JZ               t0               -                L0
3     RET              1                -                -
4     LABEL            -                -                L0
5     SUB              n                1                t1
6     PARAM            t1               -                -
7     CALL             fact             1                t2
8     MUL              n                t2               t3
9     RET              t3               -                -
10    FUNC_END         fact             -                -
11    INPUT            -                -                i
12    PARAM            i                -                -
13    CALL             fact             1                t4
14    INT_TO_FLOAT     t4               -                t5
15    DIV              t5               2                t6
16    ASSIGN           t6               -                avg
17    PRINT            avg              -                -

========== SYNTAX ERRORS ==========
(none)

========== SEMANTIC ERRORS & WARNINGS ==========
(none)

========== SYMBOL TABLE ==========

[Scope #0 | kind=global | name=global | depth=0 | parent=none]
  NAME             KIND     TYPE           CONST  INIT  USED  ACCESS    ARR    LINE  SID   PARAMS
  ------------------------------------------------------------------------------------------------------
  fact             func     rakam          no     yes   yes   default   -      1     0     rakam n
  i                var      rakam          no     yes   yes   default   -      5     0     -
  avg              var      kasr           no     yes   yes   default   -      7     0     -

[Scope #1 | kind=func | name=func:fact | depth=1 | parent=#0 global]
  NAME             KIND     TYPE           CONST  INIT  USED  ACCESS    ARR    LINE  SID   PARAMS
  ------------------------------------------------------------------------------------------------------
  n                param    rakam          no     yes   yes   default   -      1     1     -

[Scope #2 | kind=block | name=block#1 | depth=2 | parent=#1 func:fact]
  (no symbols)

Tamam ya basha! Eshta w fol 3alek ✔
```

### 2. Syntax error recovery

Three syntax errors are all reported in one run, and the program after them
is still translated. `y` is still declared although its initializer is broken,
and the `law` body is still parsed although its `)` is missing:

```
rakam x = 5
rakam y = x + * 2;
law (x > 3 {
    y = 1;
}
adeek(y);
```

Output (symbol table omitted):

```
========== QUADRUPLES ==========
#     OP               ARG1             ARG2             RESULT
-------------------------------------------------------------------------
0     ASSIGN           5                -                x
1     GT               x                3                t0
2     JZ               t0               -                L0
3     ASSIGN           1                -                y
4     LABEL            -                -                L0
5     PRINT            y                -                -

========== SYNTAX ERRORS ==========
  Ya3ni eh ya coach? Fahemny (line 2, near 'rakam'): unexpected rakam, expecting ',' or ';'
  Ya3ni eh ya coach? Fahemny (line 2, near '*'): unexpected '*'
  Ya3ni eh ya coach? Fahemny (line 3, near '{'): unexpected '{', expecting ')'

========== SEMANTIC ERRORS & WARNINGS ==========
(none)

Mesh tamam ya basha ✘ (0 lexical, 3 syntax, 0 semantic error(s), 0 warning(s))
```

The first error is a missing `;` at the end of line 1. Bison only notices it
at the next token, `rakam` on line 2, so that is the line it reports.

### 3. Semantic errors

```
rakam add(rakam a, rakam b) { rag3 a + b; }
sabet kasr PI = 3.14;
rakam count;
rakam count = 2;
rakam r = add(1, "two");
PI = 3.0;
law (count) adeek(total);
khalas;
```

Output (quadruples and symbol table omitted):

```
========== SYNTAX ERRORS ==========
(none)

========== SEMANTIC ERRORS & WARNINGS ==========
  [ERROR] line 4: redeclaration of variable 'count': already declared as a variable on line 3 in this scope
  [ERROR] line 5: type mismatch: argument 2 ('b') of 'add' must be 'rakam', got 'kalam'
  [ERROR] line 6: cannot assign to constant 'PI' (declared sabet on line 2)
  [WARNING] line 7: 'count' is used before being initialized
  [ERROR] line 7: type mismatch: the condition of 'law' must be ah_la, got 'rakam'
  [ERROR] line 7: undeclared identifier 'total'
  [ERROR] line 8: khalas used outside a loop or hasab
  [WARNING] line 2: unused const 'PI' in scope 'global'
  [WARNING] line 4: unused var 'count' in scope 'global'
  [WARNING] line 5: unused var 'r' in scope 'global'

Mesh tamam ya basha ✘ (0 lexical, 0 syntax, 6 semantic error(s), 4 warning(s))
```

## Tests

`make test` runs every program under `tests/`:

| Folder | What it checks |
|---|---|
| `tests/valid/` | Programs that must compile with no errors |
| `tests/invalid/` | Programs that must be rejected |
| `tests/quads/` | Programs whose quadruples must match the `.quads` file exactly |
| `tests/syntax_errors/` | Recovery: each program has several errors, and the exact number must be reported in one run with no cascading semantic errors |
| `tests/semantic_errors/` | Each program lists its expected errors as `// expect: [ERROR] line N: ...` comments; the output must contain each one and no other error |
