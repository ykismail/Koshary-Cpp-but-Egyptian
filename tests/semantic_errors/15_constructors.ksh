// bonus: constructor names, and the arguments of gedid
fasl Point {
    rakam x;
    Point(rakam px, kasr f) { x = px; adeek(f); }
    Wrong(rakam v) { x = v; }
    Point() { x = 0; }
}
fasl Plain { rakam v; }
fasl Odd { rakam Odd() { rag3 1; } }
Point a = gedid Point(1, 2);
Plain b = gedid Plain();
a = gedid Point();
a = gedid Point(1, 2.0, 3);
a = gedid Point("one", 2.0);
b = gedid Plain(1);
b = gedid Point(1, 1.0);
a.Point(1, 2.0);
adeek(a == fady aw b == fady);

// expect: [ERROR] line 5: constructor 'Wrong' must have the same name as its class 'Point' (a method needs a return type)
// expect: [ERROR] line 6: redeclaration of constructor 'Point': already declared as a constructor on line 4 in this scope
// expect: [ERROR] line 9: method 'Odd' has the name of its class; a constructor is written without a return type
// expect: [ERROR] line 12: 'Point' expects 2 argument(s), got 0
// expect: [ERROR] line 13: 'Point' expects 2 argument(s), got 3
// expect: [ERROR] line 14: type mismatch: argument 1 ('px') of 'Point' must be 'rakam', got 'kalam'
// expect: [ERROR] line 15: class 'Plain' has no constructor, so gedid Plain() takes no arguments, got 1
// expect: [ERROR] line 16: type mismatch: cannot assign a 'Point' value to 'b' of type 'Plain'
// expect: [ERROR] line 17: constructor 'Point' can only be called with gedid
