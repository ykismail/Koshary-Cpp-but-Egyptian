// names that were never declared, or are used as the wrong kind of thing
rakam a = 1;
a = b + 1;
c = 2;
edini(d);
adeek(nothere(a));
a = a(3);
rakam f() { rag3 1; }
a = f;
a = f + 1;
fasl P { rakam v; }
a = P;
adeek(a);

// expect: [ERROR] line 3: undeclared identifier 'b'
// expect: [ERROR] line 4: undeclared identifier 'c'
// expect: [ERROR] line 5: undeclared identifier 'd'
// expect: [ERROR] line 6: call to undeclared function 'nothere'
// expect: [ERROR] line 7: 'a' is a variable, not a function, so it cannot be called
// expect: [ERROR] line 9: 'f' is a function; call it as f(...)
// expect: [ERROR] line 10: 'f' is a function; call it as f(...)
// expect: [ERROR] line 12: 'P' is a class name, not a value
