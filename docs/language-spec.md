# Koshary 🍝 — Language Specification (Phase 1)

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
| `fady` | empty | `null` |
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
| `makshoof` | exposed | `public` |
| `serri` | secret | `private` |
| `gedid` | new | `new` |
| `ana` | me | `this` |
| `adeek` | here you go | `print` (output) |
| `edini` | give me | `input` |
| `w` | and | `&&` |
| `aw` | or | `\|\|` |
| `msh` | not | `!` |

Keywords are reserved: they cannot be used as variable, function or class names
(so `w` cannot be a variable name). Names that only contain a keyword, such as
`lawyer` or `ana2`, are ordinary identifiers.

## Types
`rakam`, `kasr`, `harf`, `kalam`, `ah_la`, `wala_haga`, and any declared `fasl` name.

## Declarations
```
rakam a;
rakam b = 5;
rakam x, y = 2, z;                       // several in one declaration
sabet kasr PI = 3.14;                    // constants must have a value
Point p = gedid Point(1, 2);
Node head = fady;                        // empty object reference
```

## Arrays
One-dimensional, with a constant integer size.
```
rakam nums[5];
rakam primes[4] = {2, 3, 5, 7};          // with initial values
nums[0] = 10;
nums[i + 1] = nums[i] * 2;
rakam sum(rakam arr[], rakam n) { ... }  // array parameter (no size)
fasl Team { rakam scores[3]; }           // array attribute
t.scores[2] = 7;
Point pts[3];                            // array of objects
```

## Expressions
| Precedence (low → high) | Operators | Assoc. |
|---|---|---|
| 1 | `\|\|` or `aw` | left |
| 2 | `&&` or `w` | left |
| 3 | `==` `!=` | left |
| 4 | `<` `>` `<=` `>=` | left |
| 5 | `+` `-` | left |
| 6 | `*` `/` `%` | left |
| 7 | unary `-`, `!` or `msh` | right |
| 8 | `.` member access, `[]` indexing, calls | left |

```
ah_la ok = x > 3 w msh (y == 0 aw z < 1);
```

## Assignment
Assignment is a statement, not an expression (`a = b = 3;` is not allowed).
```
x = 5;
x += 2;   x -= 2;   x *= 2;   x /= 2;   x %= 2;
x++;   x--;   ++x;   --x;
p.count++;
nums[i] += 1;
```

## Control flow
```
law (cond) stmt
law (cond) stmt gher_kda stmt           // gher_kda binds to the nearest law
toolma (cond) stmt
kamel stmt lehad (cond);
lef (init; cond; update) stmt           // init: assignment or "type id = expr"
                                        // update: any assignment, e.g. i++ or i += 2
                                        // all three parts are optional
hasab (expr) {
    law_kan 1: ... khalas;
    law_kan 'a': ...
    ay_haga: ...                        // optional, must come last
}
khalas;  kammel;  rag3;  rag3 expr;
```

## Input and output
```
edini(x);            // read a value into a variable, attribute or array element
adeek(expr);         // print a value
```

## Blocks
`{ ... }` opens a new nested scope. Declarations may appear at the start of a
block, and anywhere else in it.

## Functions
```
rakam add(rakam a, rakam b) { rag3 a + b; }
wala_haga greet() { adeek("ahlan"); }
rakam r = add(2, 3);
```

## Classes (`fasl`) and objects
```
fasl Account {
    serri kasr balance;                       // private attribute
    makshoof kalam owner;                     // public attribute
    rakam id;                                 // no modifier

    makshoof Account(kalam o) {               // constructor (same name as the class)
        ana.owner = o;
        balance = 0.0;
    }

    makshoof wala_haga deposit(kasr amount) { // method
        balance += amount;
    }
}

Account acc = gedid Account("jooo");     // declaration + instantiation
Account other;                           // declaration only
acc.owner = "mona";                      // attribute write
kalam o = acc.owner;                     // attribute read
acc.deposit(100.0);                      // method call
c.center.x = 10;                         // chained access
```
`makshoof` / `serri` may be placed before any attribute, method or constructor.
A `serri` member can only be used inside its own class; a member with no modifier
can be used anywhere.

## Comments
`// line comment` and `/* block comment */`

## Messages

| Situation | Message |
|---|---|
| Success | `Tamam ya basha! Eshta w fol 3alek ✔` |
| Failure summary | `Mesh tamam ya basha ✘ (N lexical, M syntax, K semantic error(s), W warning(s))` |
| Lexical error | `Harf gharib: eh dah ya negm? (line L): <reason>` |
| Syntax error | `Ya3ni eh ya coach? Fahemny (line L, near 'tok'): <reason>` |
| Semantic error (Phase 2) | `Ghalat ya m3allem (line L): <reason>` |

All messages are defined in one `%code provides` block at the top of `src/parser.y`.

## Semantic rules (Phase 2)

Names must be declared before they are used, and a scope may not declare the
same name twice (an inner block may shadow an outer name). The outermost block
of a function body may not redeclare one of its parameters.

**Types.** No value changes type implicitly except `rakam` → `kasr` (widening;
the compiler emits `INT_TO_FLOAT`). `kasr` → `rakam` is an error. `fady` can be
stored in any object; objects need the same class. A `wala_haga` call has no
value, and `wala_haga` variables, constants and parameters are not allowed.

| Construct | Operands |
|---|---|
| `+ - * /`, `+= -= *= /=`, unary `-`, `++ --` | `rakam` or `kasr` (a `rakam` target cannot hold a `kasr` result) |
| `%`, `%=` | `rakam` |
| `< > <= >=` | two numbers, or two `harf` |
| `== !=` | two numbers, two values of the same type, or objects of one class / `fady` |
| `&&`/`w`, `\|\|`/`aw`, `!`/`msh` | `ah_la` |
| `law`, `toolma`, `lehad`, `lef` conditions | `ah_la` |
| `hasab` value | `rakam`, `kasr`, `harf`, `kalam` or `ah_la`; every `law_kan` label must match it, with no duplicates |
| array index | `rakam`; a constant index must be within the array size |
| `edini(x)` | `x` is a variable, element or attribute of a basic type |

**Calls and returns.** A call passes exactly as many arguments as the function
has parameters, each compatible with its parameter type (an array parameter
needs an array). `rag3 expr` must match the function's return type; a
`wala_haga` function or a constructor returns no value, any other function
must return one, and `rag3` outside a function is an error.

**Targets.** Only variables, array elements and attributes can be assigned,
incremented or read into. A `sabet` constant, a function, a class name, a whole
array, `ana` and a call result cannot.

**Jumps.** `khalas` must be inside a loop or `hasab`; `kammel` inside a loop.

**Warnings.** Reading a variable before any statement gave it a value, and a
variable that is never read, are warnings (they do not make the program fail).

**Classes and objects.** A class is declared before it is used, once per scope,
and a member before the methods that use it. `obj.name` needs a declared object
whose class has that attribute or method. Values stored in attributes and method
arguments follow the type rules above. A constructor has the name of its class;
`gedid C(...)` takes the constructor's arguments, or none if there is no
constructor. Methods and constructors cannot be overloaded. `serri` members are
only accessible inside their class, and `ana` only exists inside a class.

## Error handling

The compiler does not stop at the first error. Every lexical, syntax and
semantic error is reported with its line number, and parsing continues:

- a bad character or unterminated string is reported and scanning continues;
- a missing `;` is reported and the statement still counts;
- a broken statement is skipped up to its `;` (or the `}` that closes its block);
- a broken condition, parameter, argument or `law_kan` label is skipped, and a
  missing `)` in a header or call is reported while the body is still parsed;
- a broken class member is skipped up to its `;`.

A line that already has a syntax error gets no semantic errors, since they
would only be consequences of the broken code.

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
| `PUBLIC` `PRIVATE` | `makshoof` `serri` | Member access modifiers |
| `NEW` | `gedid` | Object instantiation |
| `THIS` | `ana` | Reference to the current object inside methods |
| `PRINT` | `adeek` | Output statement |
| `INPUT` | `edini` | Input statement |
| `IDENTIFIER` | `[a-zA-Z_][a-zA-Z0-9_]*` | Variable, function, class, attribute, method or array name |
| `INT_LITERAL` | `[0-9]+` | Integer constant |
| `FLOAT_LITERAL` | `[0-9]+\.[0-9]+` | Real constant |
| `CHAR_LITERAL` | `'c'` (escapes allowed) | Character constant |
| `STRING_LITERAL` | `"..."` (escapes allowed) | String constant |
| `BOOL_LITERAL` | `aywa` `la2` | Boolean constant |
| `NULL_LITERAL` | `fady` | Empty object reference |
| `EQ` `NE` `LE` `GE` | `==` `!=` `<=` `>=` | Relational operators |
| `AND` `OR` | `&&` or `w`, `\|\|` or `aw` | Logical operators |
| `'!'` | `!` or `msh` | Logical NOT |
| `INC` `DEC` | `++` `--` | Increment / decrement |
| `ADD_ASSIGN` `SUB_ASSIGN` `MUL_ASSIGN` `DIV_ASSIGN` `MOD_ASSIGN` | `+=` `-=` `*=` `/=` `%=` | Compound assignment |
| `'+' '-' '*' '/' '%'` | | Arithmetic operators |
| `'<' '>' '='` | | Relational, assignment |
| `'.'` | | Member access (class-related) |
| `'[' ']'` | | Array size / indexing |
| `'(' ')' '{' '}' ';' ',' ':'` | | Punctuation |

Class-related tokens: `CLASS` (`fasl`), `NEW` (`gedid`), `THIS` (`ana`),
`PUBLIC` (`makshoof`), `PRIVATE` (`serri`), `NULL_LITERAL` (`fady`), `'.'`, and
`IDENTIFIER` when used as a class name or type.
