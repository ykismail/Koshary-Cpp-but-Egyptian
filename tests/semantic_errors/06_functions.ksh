// calls need the right number and types of arguments; rag3 must match the function
rakam add(rakam a, rakam b) { rag3 a + b; }
kasr half(kasr v) { rag3 v / 2; }
rakam total(rakam arr[], rakam n) { rag3 n; }
wala_haga hello() { adeek("ahlan"); }
rakam r = add(1);
r = add(1, 2, 3);
r = add(1, "two");
kasr h = half(3);
rakam nums[2] = {1, 2};
r = total(nums, 2);
r = total(5, 2);
r = hello();
r = hello() + 1;
adeek(hello());
rakam broken() { rag3 "text"; }
rakam empty() { rag3; }
wala_haga noisy() { rag3 5; }
kasr widened() { rag3 1; }
adeek(r);
adeek(h);
adeek(broken() + empty() + widened());
noisy();

// expect: [ERROR] line 6: 'add' expects 2 argument(s), got 1
// expect: [ERROR] line 7: 'add' expects 2 argument(s), got 3
// expect: [ERROR] line 8: type mismatch: argument 2 ('b') of 'add' must be 'rakam', got 'kalam'
// expect: [ERROR] line 12: type mismatch: argument 1 ('arr') of 'total' must be 'rakam[]', got 'rakam'
// expect: [ERROR] line 13: type mismatch: cannot assign a 'wala_haga' value to 'r' of type 'rakam' (a wala_haga call has no value)
// expect: [ERROR] line 14: type mismatch: operator '+' cannot be applied to 'wala_haga' and 'rakam' (needs rakam or kasr)
// expect: [ERROR] line 15: adeek cannot print 'hello': a wala_haga call has no value
// expect: [ERROR] line 16: type mismatch: 'broken' returns 'rakam', but rag3 gives a 'kalam' value
// expect: [ERROR] line 17: 'empty' must return a 'rakam' value (rag3 without a value)
// expect: [ERROR] line 18: 'noisy' is wala_haga, so rag3 cannot return a value
