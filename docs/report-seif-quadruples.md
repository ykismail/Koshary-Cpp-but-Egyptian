# Koshary — Report sections (Seif): Project Overview and Quadruples

Draft sections for the final project document. Class and object quadruples
(`CLASS_BEGIN`, `GET_ATTR`, `SET_ATTR`, `NEW`, `CALL_METHOD`, ...) belong to
Yassin's section and are not listed here.

## Project Overview

**Koshary** ("C++, but Egyptian") is a small statically typed, C++/Java-style
language whose keywords are Egyptian Arabic written in Franco: `law` is *if*,
`gher_kda` is *else*, `toolma` is *while*, `fasl` is *class*, `rag3` is
*return*, and so on. Like the dish, it mixes a bit of everything: variables and
constants of five basic types (`rakam`, `kasr`, `harf`, `kalam`, `ah_la`),
one-dimensional arrays, the usual arithmetic, relational and logical operators
(with the word forms `w`, `aw`, `msh`), `law`/`gher_kda`, three loops (`toolma`,
`kamel ... lehad`, `lef`), `hasab` switch statements with fallthrough,
functions with recursion, console input and output (`edini`, `adeek`), and
classes with attributes, methods, constructors and access modifiers.

The compiler is built with **Flex** (lexical analysis), **Bison** (LALR(1)
parsing) and **C**, and is submitted as exactly two files: `src/lexer.l` and
`src/parser.y`. The grammar has zero shift/reduce and zero reduce/reduce
conflicts; the build fails on any conflict.

The compiler works in a single pass. While Bison parses the program, the
grammar's semantic actions:

1. maintain a **symbol table** with a stack of nested scopes (global, class,
   function, method, constructor, block, loop and switch scopes);
2. run the **semantic checks** (redeclarations, type misuse, use before
   initialization, unused variables, class and member checks, call
   arguments);
3. **recover from syntax errors** so several errors are reported in one run;
4. generate **quadruples**, a three-address intermediate code in which every
   instruction has at most one operator, two operands and one result.

For every input program the compiler prints four sections: the generated
quadruples, the syntax errors, the semantic errors and warnings, and the full
symbol table with every scope.

### How quadruples are generated

- Each expression produces a *place*: a variable name, a literal, or a new
  temporary (`t0`, `t1`, ...) that holds its value. Operators emit one
  quadruple whose result is a new temporary.
- Control flow uses symbolic labels (`L0`, `L1`, ...) marked by `LABEL`
  quadruples. Jumps name a label, so no quadruple ever has to be backpatched.
  A control-flow stack keeps the labels of every open loop and `hasab`, which
  is how `khalas` (break) and `kammel` (continue) find their targets in nested
  statements.
- An array element `a[i]` is only loaded (`ARR_LOAD`) when its value is used;
  when it is the target of `=`, a compound assignment, `++`/`--` or `edini`,
  the result is written with `ARR_STORE`.
- When a `rakam` (int) value meets a `kasr` (float) value in arithmetic, a
  comparison, a `hasab` test, an assignment, a declaration, a function
  argument or a `rag3`,
  the compiler inserts an `INT_TO_FLOAT` conversion quadruple.

## Quadruples Reference Table

Each quadruple has four fields: `OP ARG1 ARG2 RESULT`. A field that is not used
is printed as `-`. In the table, `t` is a temporary, `L` a label, `x` a
variable, and `a`, `b`, `v` any operand (variable, temporary or literal).

### Arithmetic

| Quadruple | Description |
|---|---|
| `ADD a, b, t` | t = a + b |
| `SUB a, b, t` | t = a − b |
| `MUL a, b, t` | t = a × b |
| `DIV a, b, t` | t = a / b |
| `MOD a, b, t` | t = a % b (remainder) |
| `NEG a, -, t` | t = −a (unary minus) |

Compound assignment and increment write straight to the variable:
`x += v` is `ADD x, v, x`, `x %= v` is `MOD x, v, x`, `x++` and `++x` are
`ADD x, 1, x`, and `x--` and `--x` are `SUB x, 1, x`.

### Relational (result is `aywa` or `la2`)

| Quadruple | Description |
|---|---|
| `EQ a, b, t` | t = (a == b) |
| `NE a, b, t` | t = (a != b) |
| `LT a, b, t` | t = (a < b) |
| `GT a, b, t` | t = (a > b) |
| `LE a, b, t` | t = (a <= b) |
| `GE a, b, t` | t = (a >= b) |

### Logical

| Quadruple | Description |
|---|---|
| `AND a, b, t` | t = a && b (`&&` or `w`) |
| `OR a, b, t` | t = a \|\| b (`\|\|` or `aw`) |
| `NOT a, -, t` | t = !a (`!` or `msh`) |

### Assignment, arrays and conversion

| Quadruple | Description |
|---|---|
| `ASSIGN v, -, x` | x = v (assignment, initializer, constant definition) |
| `ARR_LOAD x, i, t` | t = x[i] (read an array element) |
| `ARR_STORE v, i, x` | x[i] = v (write an array element; also one per value of an `= {...}` initializer) |
| `INT_TO_FLOAT v, -, t` | t = v converted from `rakam` to `kasr` |

### Control flow

| Quadruple | Description |
|---|---|
| `LABEL -, -, L` | Marks position L as a jump target |
| `JMP -, -, L` | Unconditional jump to label L |
| `JZ c, -, L` | Jump to label L if c is false (zero) |

### Functions

| Quadruple | Description |
|---|---|
| `FUNC_BEGIN f, -, -` | Start of the body of function f |
| `FUNC_END f, -, -` | End of the body of function f |
| `PARAM v, -, -` | Pass v as the next argument of the following `CALL` |
| `CALL f, n, t` | Call f with the last n `PARAM` values; the return value goes to t (`-` for a `wala_haga` function) |
| `RET -, -, -` | Return from a `wala_haga` function (`rag3;`) |
| `RET v, -, -` | Return value v (`rag3 v;`) |

### Input and output

| Quadruple | Description |
|---|---|
| `PRINT v, -, -` | Print v (`adeek(v);`) |
| `INPUT -, -, x` | Read a value into x (`edini(x);`) |

### Statement patterns

| Statement | Quadruples |
|---|---|
| `law (c) S` | *c*; `JZ c, -, L1`; *S*; `LABEL L1` |
| `law (c) S gher_kda T` | *c*; `JZ c, -, L1`; *S*; `JMP L2`; `LABEL L1`; *T*; `LABEL L2` |
| `toolma (c) S` | `LABEL L1`; *c*; `JZ c, -, L2`; *S*; `JMP L1`; `LABEL L2` |
| `kamel S lehad (c);` | `LABEL L1`; *S*; `LABEL L2`; *c*; `JZ c, -, L1`; `LABEL L3` (repeats until c is true) |
| `lef (I; c; U) S` | *I*; `LABEL L1`; *c*; `JZ c, -, L2`; `JMP L3`; `LABEL L4`; *U*; `JMP L1`; `LABEL L3`; *S*; `JMP L4`; `LABEL L2` |
| `hasab (v) { law_kan k: S ... }` | for each `law_kan k`: `EQ v, k, t`; `JZ t, -, Lnext`; *S*. A body that does not end in `khalas` jumps over the next test into the next body (fallthrough). `ay_haga` has no test. |
| `khalas;` | `JMP` to the label after the innermost loop or `hasab` |
| `kammel;` | `JMP` to the next iteration of the innermost loop: the condition for `toolma`, the `lehad` condition for `kamel`, the update for `lef` |
| `f(a, b)` | *a*; *b*; `PARAM a`; `PARAM b`; `CALL f, 2, t` |

An empty `lef` condition (`lef (;;)`) emits no `JZ`, so the loop runs until a
`khalas` or `rag3`.

### Example

```
rakam fact(rakam n) {
    law (n <= 1) rag3 1;
    rag3 n * fact(n - 1);
}
adeek(fact(5));
```

```
#     OP               ARG1             ARG2             RESULT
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
11    PARAM            5                -                -
12    CALL             fact             1                t4
13    PRINT            t4               -                -
```
