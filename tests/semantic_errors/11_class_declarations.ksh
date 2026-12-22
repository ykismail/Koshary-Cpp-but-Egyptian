// duplicate and undeclared classes, duplicate members
fasl Point { rakam x; }
fasl Point { rakam y; rakam getY() { rag3 ana.y; } }
rakam size = 1;
fasl size { rakam v; }
Ghost g1;
Ghost g2 = gedid Ghost();
g2.anything = 5;
g2.run(1, 2);
g1 = gedid Phantom(1);
Point p = gedid Phantom();
Ghost many[3];
sabet Ghost FIXED = fady;
rakam take(Ghost g) { rag3 g.v; }
Ghost give() { rag3 fady; }
fasl Holder {
    Ghost inner;
    Ghost make(Ghost seed) { rag3 seed; }
    rakam run() { rag3 1; }
    kasr run(rakam n) { rag3 n; }
    rakam value;
    rakam value() { rag3 1; }
}
size count;
p = gedid size();
adeek(p.x);
lef (Ghost it = fady; it != fady; it = fady) adeek(1);

// expect: [ERROR] line 3: duplicate class 'Point': already declared on line 2 in this scope
// expect: [ERROR] line 5: redeclaration of class 'size': already declared as a variable on line 4 in this scope
// expect: [ERROR] line 6: undeclared class 'Ghost'
// expect: [ERROR] line 7: undeclared class 'Ghost'
// expect: [ERROR] line 10: undeclared class 'Phantom'
// expect: [ERROR] line 11: undeclared class 'Phantom'
// expect: [ERROR] line 12: undeclared class 'Ghost'
// expect: [ERROR] line 13: undeclared class 'Ghost'
// expect: [ERROR] line 14: undeclared class 'Ghost'
// expect: [ERROR] line 15: undeclared class 'Ghost'
// expect: [ERROR] line 17: undeclared class 'Ghost'
// expect: [ERROR] line 18: undeclared class 'Ghost'
// expect: [ERROR] line 20: redeclaration of method 'run': already declared as a method on line 19 in this scope
// expect: [ERROR] line 22: redeclaration of method 'value': already declared as a attribute on line 21 in this scope
// expect: [ERROR] line 25: type mismatch: cannot assign a 'size' value to 'p' of type 'Point'
// expect: [ERROR] line 27: undeclared class 'Ghost'
