// method calls need the right number and types of arguments; their value has a type
fasl Point { rakam x; }
fasl Shape {
    rakam add(rakam a, rakam b) { rag3 a + b; }
    kasr scale(kasr by) { rag3 by; }
    wala_haga place(Point at, rakam ids[]) { add(1); ana.add(1, 'c'); }
    Point corner() { rag3 fady; }
}
Shape s = gedid Shape();
rakam ids[2] = {1, 2};
rakam r = s.add(1, 2);
kasr k = s.scale(3);
s.place(gedid Point(), ids);
s.place(fady, ids);
r = s.add(1);
r = s.add();
r = s.add(1, 2, 3);
r = s.add(1, "two");
r = s.add(1.5, aywa);
s.place(s, ids);
s.place(gedid Point(), 5);
r = s.scale(1);
r = s.place(fady, ids);
s.corner().x = "text";
s.add(1, 2) = 3;
adeek(r + k);

// expect: [ERROR] line 6: 'add' expects 2 argument(s), got 1
// expect: [ERROR] line 6: type mismatch: argument 2 ('b') of 'Shape.add' must be 'rakam', got 'harf'
// expect: [ERROR] line 15: 'Shape.add' expects 2 argument(s), got 1
// expect: [ERROR] line 16: 'Shape.add' expects 2 argument(s), got 0
// expect: [ERROR] line 17: 'Shape.add' expects 2 argument(s), got 3
// expect: [ERROR] line 18: type mismatch: argument 2 ('b') of 'Shape.add' must be 'rakam', got 'kalam'
// expect: [ERROR] line 19: type mismatch: argument 1 ('a') of 'Shape.add' must be 'rakam', got 'kasr' (kasr is never converted to rakam implicitly)
// expect: [ERROR] line 19: type mismatch: argument 2 ('b') of 'Shape.add' must be 'rakam', got 'ah_la'
// expect: [ERROR] line 20: type mismatch: argument 1 ('at') of 'Shape.place' must be 'Point', got 'Shape'
// expect: [ERROR] line 21: type mismatch: argument 2 ('ids') of 'Shape.place' must be 'rakam[]', got 'rakam'
// expect: [ERROR] line 22: type mismatch: cannot assign a 'kasr' value to 'r' of type 'rakam' (kasr is never converted to rakam implicitly)
// expect: [ERROR] line 23: type mismatch: cannot assign a 'wala_haga' value to 'r' of type 'rakam' (a wala_haga call has no value)
// expect: [ERROR] line 24: type mismatch: cannot assign a 'kalam' value to attribute 'Point.x' of type 'rakam'
// expect: [ERROR] line 25: cannot assign to the result of calling 'add'
