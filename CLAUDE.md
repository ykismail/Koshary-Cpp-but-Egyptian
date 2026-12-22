# Koshary — project context for Claude Code

Team project for **CMP(N)403 Languages and Compilers** (Cairo University, Faculty of Engineering).
Koshary is a small C++/Java-style language whose keywords are Egyptian Arabic in Franco
(`law` = if, `gher_kda` = else, `fasl` = class, ...). Built with **Flex (Lex) + Bison (Yacc) + C**.
The full language, keyword glossary and token table are in `docs/language-spec.md`; read it
before changing the grammar. The course requirements are in `docs/CMPN403_Project_Document.pdf`
(if present).

## Build and test
```bash
make            # builds ./koshary (bison fails the build on ANY shift/reduce or reduce/reduce conflict)
make test       # runs run_tests.sh: tests/valid/*.ksh must parse, tests/invalid/*.ksh must be rejected
./koshary file.ksh
make clean
```
CI (`.github/workflows/ci.yml`) runs `make` and `make test` on every push and pull request.

## Layout
- `src/lexer.l` — tokens. Keywords map to English token names (`"law"` → `IF`).
- `src/parser.y` — grammar. Token aliases (`%token IF "law"`) make error messages show Koshary words.
- Message wording (success, lexical/syntax/semantic error prefixes) lives in the `%code provides` block
  at the top of `src/parser.y`; bison copies it into `parser.tab.h`, so the lexer sees it too.
- `tests/valid/`, `tests/invalid/` — numbered `.ksh` test programs (`NN_short_description.ksh`).
- `tests/quads/` — `NN_name.ksh` plus `NN_name.quads`, the exact QUADRUPLES section it must print.
- `tests/syntax_errors/`, `tests/semantic_errors/` — error programs whose expectations are comments at
  the end of the file: `// syntax-errors: N` (exact count, >= 2 for recovery tests) and
  `// expect: [ERROR] line L: ...` (each must be printed, and no other `[ERROR]` may appear).
- Semantic checks for the core language are the `sem_check_*` helpers in the `[YOUSSEF]` block at the end
  of the first `%code` section of `src/parser.y`; syntax-error recovery rules are marked `[YOUSSEF] recovery`.
  After changing quad generation on purpose, check the new output by hand before updating a `.quads` file.
- Quad layout and helpers (`gen_binary`, `gen_store`, control-flow stack, ...) are documented in the
  `[SEIF] Quadruple generation helpers` block of `src/parser.y`; the opcode table is in
  `docs/report-seif-quadruples.md`.
- Class/object checks and quads (`make_attr_ref`, `make_method_call`, `make_new`, ...) are in the `[YASSIN]`
  block of `src/parser.y`; the opcode table is in `docs/report-yassin-classes.md`.
- `docs/language-spec.md` — the language reference; also source material for the final project document.

## Rules
- The grammar must stay at **zero conflicts**. Never "fix" a conflict by relying on bison's default resolution.
- Every grammar or lexer change gets at least one new test in `tests/valid/` and/or `tests/invalid/`.
- Keep `docs/language-spec.md` in sync with the grammar (glossary, syntax sections, token table).
- Every error message must include the line number and the real reason, using the message macros in `src/parser.y`.
- The submission is **only `src/lexer.l` and `src/parser.y`**: they must build on their own. Never add another
  source or header file that they depend on.
- Quadruple opcodes stay in **English** (`ADD`, `JMP`, `JZ`, ...) so they are easy to document and grade.
- Keywords and Franco spelling are decided by the team; don't rename or add keywords without being asked.
- Assignment is a statement, not an expression. `++`/`--`/`+=` etc. are also statements (usable in `lef` updates).
- Work on a feature branch and open a pull request; don't commit directly to `main`.

## Status
- **Phase 1 (due week 11): done** — lexer + parser for all required constructs plus extras
  (arrays, declaration lists, `++`/`+=`, `fady` null, `edini`/`adeek` I/O, `makshoof`/`serri`,
  word operators `w`/`aw`/`msh`). 38 tests passing.
- **Phase 2 (due week 14): next.** Required:
  1. **Symbol table** — extensible format with scope information (stack of scopes) supporting
     variables, constants, functions, classes, class attributes, methods, objects (and arrays).
     Must be printable: the program has to display it.
  2. **Quadruples** — action rules in the grammar that emit quadruples for every construct,
     including class/object operations (attribute get/set, method call, `gedid`).
  3. **Syntax error handler** — `error` recovery rules so the parser reports multiple errors
     instead of stopping at the first.
  4. **Semantic analyzer** — required checks: redeclaration in the same scope; type misuse;
     use before initialization and unused variables; duplicate class declarations; undeclared
     classes/objects; undeclared attributes/methods; type compatibility when assigning to
     attributes; number and types of method-call arguments.
     Bonus: type-conversion quadruples (int → float), `khalas`/`kammel` outside loops,
     `rag3` outside functions, assigning to a `sabet`, accessing `serri` members from outside the class.
- Program output for evaluation: quadruples, syntax errors, semantic errors, symbol table.
- Final document: overview, tools, token list, quadruple list with descriptions, class/object
  syntax description, class-related tokens and their quadruples.
