# Koshary 🍝 — C++, but Egyptian

> CMP(N)403 Languages & Compilers project — Cairo University, Faculty of Engineering.

A small C-style language with Egyptian Franco keywords (`law`, `gher_kda`, `toolma`, `fasl`...),
built with Lex & Yacc.

```
fasl Point {
    rakam x;
    wala_haga move(rakam dx) { x = x + dx; }
}
Point p = gedid Point();
law (p.x > 3 w p.x < 10) adeek("tamam"); gher_kda adeek("la2");
```

**Status:** Phase 2 done. `./koshary` prints the quadruples, the syntax errors, the semantic
errors and warnings, and the symbol table of a program. The whole compiler is `src/lexer.l` and `src/parser.y`.
The language (and a keyword glossary) is described in [`docs/language-spec.md`](docs/language-spec.md);
the final report is [`docs/Koshary-Phase-II.pdf`](docs/Koshary-Phase-II.pdf).

## Setup

Linux / WSL (recommended for Windows users):
```bash
sudo apt install flex bison build-essential
```
macOS: `brew install flex bison` (then make sure Homebrew's bison is first on your PATH).

## Build and run
```bash
make                          # builds ./koshary
./koshary tests/valid/08_classes.ksh
make test                     # runs every test program
make clean
```
The build fails if bison reports any shift/reduce or reduce/reduce conflict,
so conflicts can't sneak into `main`.

## GUI (optional)
```bash
make gui                      # or: python3 gui/koshary_gui.py [file.ksh]
```
A small window around the compiler (Python 3 with tkinter; no other packages):
- an editor with line numbers and keyword colouring, plus **Open**, **Save** and an
  **Examples** list with every test program
- **Compile (F5)** runs `./koshary` and shows its four sections in tabs: quadruples,
  lexical & syntax errors, semantic errors & warnings, and the symbol table
- lines with errors are red and lines with warnings yellow in the editor; clicking a
  message jumps to its line; the status bar shows the summary and the exit status
- **Build compiler** runs `make`

On Windows, run it with Windows Python (`python gui\koshary_gui.py`): when there is no
`koshary.exe`, it runs the `./koshary` built in WSL through `wsl`, and **Build compiler**
runs `make` in WSL. The GUI only runs the compiler; the compiler itself is still just
`src/lexer.l` and `src/parser.y`.

## Project layout
```
src/lexer.l          Lex specification (tokens)
src/parser.y         Yacc grammar
tests/valid/         .ksh programs that must parse
tests/invalid/       .ksh programs that must be rejected
tests/quads/         .ksh programs + the exact quadruples (.quads) they must generate
tests/syntax_errors/ .ksh programs with several syntax errors, all reported in one run
tests/semantic_errors/ .ksh programs + the exact semantic errors they must report (// expect: ...)
docs/                language spec, project document material
gui/koshary_gui.py   optional GUI (make gui)
run_tests.sh         test runner used by `make test` and CI
```

## Team workflow
1. Never push directly to `main`.
2. Create a branch per feature: `git checkout -b feat/<name>`.
3. Add a test program in `tests/valid/` or `tests/invalid/` for every grammar change.
4. Run `make test` locally, then open a Pull Request. CI runs the same tests.
5. Get one teammate's review, then merge.

## Phase plan
- **Phase 1 (week 11), done:** lexer + parser for all constructs, including classes and objects.
- **Phase 2 (week 14), done:** symbol table, quadruple generation, syntax error recovery,
  semantic analyzer, project document.
