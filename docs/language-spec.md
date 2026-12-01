# Koshary 🍝 — Language Specification (Draft, Phase 1)

Koshary is a small C/Java-style language whose keywords are Egyptian Arabic written in
Franco (Latin letters). Like the dish, it mixes a bit of everything.

- Source files use the `.ksh` extension.
- Statements end with `;` and blocks use `{ }`.
- The top level may contain class (`fasl`) declarations, function declarations and statements.

## Keyword glossary

| Koshary | Meaning | Usual equivalent |
|---|---|---|
| `rakam` | number | `int` |
| `kasr` | fraction | `float` |
| `harf` | letter | `char` |
| `kalam` | talk / words | `string` |
| `ah_la` | yes/no | `bool` |
| `wala_haga` | nothing | `void` |
| `sabet` | fixed | `const` |
| `aywa` / `la2` | yes / no | `true` / `false` |
| `law` | if | `if` |
| `gher_kda` | otherwise | `else` |
| `toolma` | as long as | `while` |
| `lef` | loop around | `for` |
| `kamel` ... `lehad` | keep going ... until | `repeat` ... `until` |
| `hasab` | depending on | `switch` |
| `law_kan` | if it was | `case` |
| `ay_haga` | anything | `default` |
| `khalas` | enough, stop | `break` |
| `kammel` | carry on | `continue` |
| `rag3` | give back | `return` |
| `fasl` | classroom / class | `class` |
| `gedid` | new | `new` |
| `ana` | me | `this` |
| `etba3` | print it | `print` |

## Types
`rakam`, `kasr`, `harf`, `kalam`, `ah_la`, `wala_haga`, and any declared `fasl` name.

## Declarations
```
rakam a;
rakam b = 5;
sabet kasr PI = 3.14;
Point p = gedid Point(1, 2);
```

## Expressions
| Precedence (low → high) | Operators | Assoc. |
|---|---|---|
| 1 | `\|\|` | left |
| 2 | `&&` | left |
| 3 | `==` `!=` | left |
| 4 | `<` `>` `<=` `>=` | left |
| 5 | `+` `-` | left |
| 6 | `*` `/` `%` | left |
| 7 | unary `-`, `!` | right |
| 8 | `.` member access, calls | left |

Assignment is a statement (`x = expr;`), not an expression.

## Control flow
```
law (cond) stmt
law (cond) stmt gher_kda stmt              // gher_kda binds to the nearest law
toolma (cond) stmt
kamel stmt lehad (cond);
lef (init; cond; update) stmt           // init: assignment or "type id = expr"; all parts optional
hasab (expr) {
    law_kan 1: ... khalas;
    law_kan 'a': ...
    ay_haga: ...
}
khalas;  kammel;  rag3;  rag3 expr;
etba3(expr);
```

## Blocks
`{ ... }` opens a new nested scope. Declarations may appear at the start of a
block, and anywhere else in it.

## Functions
```
rakam add(rakam a, rakam b) { rag3 a + b; }
wala_haga greet() { etba3("ahlan"); }
rakam r = add(2, 3);
```

## Classes (`fasl`) and objects
```
fasl Point {
    rakam x;                             // attribute
    rakam y = 0;                         // attribute with initializer

    Point(rakam px, rakam py) {          // constructor (same name as the class, no return type)
        ana.x = px;
        ana.y = py;
    }

    wala_haga move(rakam dx, rakam dy) { // method
        x = x + dx;
    }
}

Point p = gedid Point(1, 2);             // declaration + instantiation
Point q;                                 // declaration only
p.x = 5;                                 // attribute write
rakam v = p.x;                           // attribute read
p.move(1, -1);                           // method call
c.center.x = 10;                         // chained access
```

## Comments
`// line comment` and `/* block comment */`

## Tokens

| Token | Lexeme / pattern | Description |
|---|---|---|
| `INT` `FLOAT` `CHAR` `STRING` `BOOL` `VOID` | `rakam` `kasr` `harf` `kalam` `ah_la` `wala_haga` | Type keywords |
| `CONST` | `sabet` | Constant declaration |
| `IF` `ELSE` | `law` `gher_kda` | Conditional |
| `WHILE` | `toolma` | While loop |
| `FOR` | `lef` | For loop |
| `REPEAT` `UNTIL` | `kamel` `lehad` | Repeat-until loop |
| `SWITCH` `CASE` `DEFAULT` | `hasab` `law_kan` `ay_haga` | Switch statement |
| `BREAK` `CONTINUE` `RETURN` | `khalas` `kammel` `rag3` | Jump statements |
| `CLASS` | `fasl` | Class declaration |
| `NEW` | `gedid` | Object instantiation |
| `THIS` | `ana` | Reference to the current object inside methods |
| `PRINT` | `etba3` | Output statement |
| `IDENTIFIER` | `[a-zA-Z_][a-zA-Z0-9_]*` | Variable, function, class, attribute or method name |
| `INT_LITERAL` | `[0-9]+` | Integer constant |
| `FLOAT_LITERAL` | `[0-9]+\.[0-9]+` | Real constant |
| `CHAR_LITERAL` | `'c'` (escapes allowed) | Character constant |
| `STRING_LITERAL` | `"..."` (escapes allowed) | String constant |
| `BOOL_LITERAL` | `aywa` `la2` | Boolean constant |
| `EQ` `NE` `LE` `GE` | `==` `!=` `<=` `>=` | Relational operators |
| `AND` `OR` | `&&` `\|\|` | Logical operators |
| `'+' '-' '*' '/' '%'` | | Arithmetic operators |
| `'<' '>' '!' '='` | | Relational, logical NOT, assignment |
| `'.'` | | Member access (class-related) |
| `'(' ')' '{' '}' ';' ',' ':'` | | Punctuation |

Class-related tokens: `CLASS` (`fasl`), `NEW` (`gedid`), `THIS` (`ana`), `'.'`, and
`IDENTIFIER` when used as a class name or type.
