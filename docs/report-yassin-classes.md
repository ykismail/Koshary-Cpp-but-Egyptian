# Koshary — Report sections (Yassin): classes and objects

Draft sections for the final project document. Core-language quadruples are in
`docs/report-seif-quadruples.md`; core semantic checks and the full token list are
in `docs/report-youssef-semantics-recovery.md`.

## Supported Class and Object Syntax

### Class declaration

```
fasl Account {
    serri kasr balance = 0.0;                  // private attribute with an initial value
    makshoof kalam owner;                      // public attribute
    rakam history[10];                         // array attribute, no modifier

    makshoof Account(kalam o) {                // constructor
        ana.owner = o;
    }

    makshoof wala_haga deposit(kasr amount) {  // method
        balance += amount;
    }
}
```

| Part | Syntax | Notes |
|---|---|---|
| Class | `fasl Name { members }` | Declared at the top level. Names are unique in their scope. |
| Attribute | `[makshoof\|serri] type name [= value], ...;` | Any type, including arrays, other classes and the class itself (`Node next;`). |
| Method | `[makshoof\|serri] type name(params) { ... }` | Returns `type`, or nothing with `wala_haga`. No overloading. |
| Constructor | `[makshoof\|serri] ClassName(params) { ... }` | No return type. At most one per class. |
| Access modifier | `makshoof` (public), `serri` (private) | A `serri` member can only be used inside its own class. A member with no modifier can be used anywhere. |

### Objects

| Operation | Syntax | Notes |
|---|---|---|
| Declaration | `Account acc;` | The variable holds no object until one is assigned. |
| Instantiation | `Account acc = gedid Account("mona");` | Arguments must match the constructor. A class without one takes no arguments. |
| Empty reference | `acc = fady;` | Allowed for any class; test with `acc == fady`. |
| Attribute read / write | `acc.owner`, `acc.owner = "ali";` | Also `+=`, `++`, `--` and `edini(acc.owner);` |
| Array attribute | `acc.history[0] = 5;` | |
| Method call | `acc.deposit(100.0);` | |
| Chained access | `c.center.x = 10;`, `c.getCenter().x` | Any depth; also on array elements: `pts[0].x`. |
| Current object | `ana.owner`, `ana.deposit(5.0)` | Only inside a class. There, `owner` and `deposit(5.0)` mean the same members. |

The compiler works in one pass, so a class must be declared before it is used,
and a member before the methods that use it.

## Class-Related Tokens

| Token | Lexeme | Role |
|---|---|---|
| `CLASS` | `fasl` | Starts a class declaration |
| `NEW` | `gedid` | Creates an object |
| `THIS` | `ana` | The current object, inside a class |
| `PUBLIC` | `makshoof` | Member usable from anywhere |
| `PRIVATE` | `serri` | Member usable only inside its class |
| `NULL_LITERAL` | `fady` | Empty object reference |
| `'.'` | `.` | Access to an attribute or method |
| `IDENTIFIER` | `[a-zA-Z_][a-zA-Z0-9_]*` | Name of a class (also used as a type), object, attribute, method or constructor |

## Quadruples for Class and Object Operations

`C` is a class, `m` a method, `a` an attribute, `obj` an object (variable,
temporary, or `this` for `ana`), `v` a value and `t` a temporary.

| Quadruple | Description |
|---|---|
| `CLASS_BEGIN C, -, -` | Start of class C |
| `CLASS_END C, -, -` | End of class C |
| `METHOD_BEGIN C.m, -, -` | Start of the body of method m |
| `METHOD_END C.m, -, -` | End of the body of method m |
| `CTOR_BEGIN C.C, -, -` | Start of the body of the constructor |
| `CTOR_END C.C, -, -` | End of the body of the constructor |
| `NEW C, -, t` | t = a new object of class C |
| `GET_ATTR obj, a, t` | t = obj.a |
| `SET_ATTR obj, a, v` | obj.a = v |
| `PARAM obj, -, -` | Pass the receiver (`ana` in the called method), always first |
| `PARAM v, -, -` | Pass the next argument |
| `CALL_METHOD C.m, n, t` | Call method m with n arguments; the result goes to t (`-` for `wala_haga` and constructors). n does not count the receiver. |

### Translation patterns

| Source | Quadruples |
|---|---|
| `gedid C()` with no constructor | `NEW C, -, t` |
| `gedid C(v)` | `NEW C, -, t`; `PARAM t`; `PARAM v`; `CALL_METHOD C.C, 1, -` |
| `obj.m(v)` | `PARAM obj`; `PARAM v`; `CALL_METHOD C.m, 1, t` |
| `m(v)` or `ana.m(v)` inside C | `PARAM this`; `PARAM v`; `CALL_METHOD C.m, 1, t` |
| `c.center.x = 10;` | `GET_ATTR c, center, t1`; `SET_ATTR t1, x, 10` |
| `obj.a += v;` (also `++`, `--`) | `GET_ATTR obj, a, t1`; `ADD t1, v, t2`; `SET_ATTR obj, a, t2` |
| `edini(obj.a);` | `INPUT -, -, t`; `SET_ATTR obj, a, t` |
| `obj.arr[i]` read | `GET_ATTR obj, arr, t1`; `ARR_LOAD t1, i, t2` |
| `obj.arr[i] = v;` | `GET_ATTR obj, arr, t1`; `ARR_STORE v, i, t1` (t1 refers to the object's own array) |
| `rakam a = 4;` in the class body | `SET_ATTR this, a, 4` between `CLASS_BEGIN` and `CLASS_END`, outside any method: it runs for every `NEW` |

A `rakam` value stored in a `kasr` attribute or passed to a `kasr` parameter is
first converted with `INT_TO_FLOAT`. An attribute named without `ana.` inside a
method (`balance += amount;`) uses its name directly as an operand, like a
variable in scope.

### Example

```
fasl Account {
    serri kasr balance = 0.0;
    makshoof kalam owner;
    makshoof Account(kalam o) { ana.owner = o; }
    makshoof wala_haga deposit(kasr amount) {
        ana.balance = ana.balance + amount;
    }
}
Account acc = gedid Account("mona");
acc.deposit(100);
acc.owner = "jooo";
adeek(acc.owner);
```

```
#     OP               ARG1             ARG2             RESULT
-------------------------------------------------------------------------
0     CLASS_BEGIN      Account          -                -
1     SET_ATTR         this             balance          0
2     CTOR_BEGIN       Account.Account  -                -
3     SET_ATTR         this             owner            o
4     CTOR_END         Account.Account  -                -
5     METHOD_BEGIN     Account.deposit  -                -
6     GET_ATTR         this             balance          t0
7     ADD              t0               amount           t1
8     SET_ATTR         this             balance          t1
9     METHOD_END       Account.deposit  -                -
10    CLASS_END        Account          -                -
11    NEW              Account          -                t2
12    PARAM            t2               -                -
13    PARAM            "mona"           -                -
14    CALL_METHOD      Account.Account  1                -
15    ASSIGN           t2               -                acc
16    INT_TO_FLOAT     100              -                t3
17    PARAM            acc              -                -
18    PARAM            t3               -                -
19    CALL_METHOD      Account.deposit  1                -
20    SET_ATTR         acc              owner            "jooo"
21    GET_ATTR         acc              owner            t4
22    PRINT            t4               -                -
```

## Class and Object Semantic Checks

| Check | Example | Message |
|---|---|---|
| Duplicate class in one scope | `fasl Point {...}` twice | `duplicate class 'Point': already declared on line 1 in this scope` |
| Undeclared class (variable, attribute, parameter, return type, `gedid`) | `Ghost g;` | `undeclared class 'Ghost'` |
| Undeclared object | `q.y = 1;`, `q.run();` | `undeclared object 'q'` |
| Undeclared attribute or method, at any depth and through `ana` | `c.center.z`, `p.fly()` | `class 'Point' has no attribute 'z'`, `class 'Point' has no method 'fly'` |
| Attribute type compatibility (`rakam` to `kasr` and `fady` to an object are allowed) | `p.y = "text";` | `type mismatch: cannot assign a 'kalam' value to attribute 'Point.y' of type 'rakam'` |
| Number of method arguments | `p.add(1)` | `'Point.add' expects 2 argument(s), got 1` |
| Types of method arguments | `p.add(1, "two")` | `type mismatch: argument 2 ('b') of 'Point.add' must be 'rakam', got 'kalam'` |

**Additional checks (bonus):**

| Check | Message |
|---|---|
| `serri` attribute, method or constructor used outside its class | `attribute 'x' is serri in class 'Point', so it cannot be used outside that class` |
| `ana` outside a class | `ana used outside a class` |
| Constructor name differs from the class | `constructor 'Wrong' must have the same name as its class 'Point' (a method needs a return type)` |
| Constructor arguments in `gedid` | `'Point' expects 2 argument(s), got 0` |
| Arguments for a class without a constructor | `class 'Plain' has no constructor, so gedid Plain() takes no arguments, got 1` |
| Duplicate method or constructor, or a method named like an attribute | `redeclaration of method 'run': already declared as a method on line 19 in this scope` |
| Member of something that is not an object | `'n' is 'rakam', not an object, so it has no member 'x'` |
| Method used without a call, or attribute called | `'getX' is a method of class 'Point'; call it as getX(...)` |

An object of an undeclared class is reported once, where the class is named, and
not again at each use. If a syntax error made the parser skip part of a class,
members that seem to be missing from it are not reported.

### Example

```
1   fasl Point {
2       serri rakam x;
3       makshoof rakam y;
4       makshoof rakam add(rakam a, rakam b) { rag3 a + b; }
5   }
6   fasl Point { rakam z; }
7   Ghost g = gedid Ghost();
8   Point p = gedid Point();
9   p.y = "text";
10  p.w1 = 1;
11  p.fly();
12  p.y = p.add(1);
13  p.y = p.add(1, "two");
14  q.y = 1;
15  p.x = 5;
16  ana.y = 1;
```

```
  [ERROR] line 6: duplicate class 'Point': already declared on line 1 in this scope
  [ERROR] line 7: undeclared class 'Ghost'
  [ERROR] line 9: type mismatch: cannot assign a 'kalam' value to attribute 'Point.y' of type 'rakam'
  [ERROR] line 10: class 'Point' has no attribute 'w1'
  [ERROR] line 11: class 'Point' has no method 'fly'
  [ERROR] line 12: 'Point.add' expects 2 argument(s), got 1
  [ERROR] line 13: type mismatch: argument 2 ('b') of 'Point.add' must be 'rakam', got 'kalam'
  [ERROR] line 14: undeclared object 'q'
  [ERROR] line 15: attribute 'x' is serri in class 'Point', so it cannot be used outside that class
  [ERROR] line 16: ana used outside a class
```
