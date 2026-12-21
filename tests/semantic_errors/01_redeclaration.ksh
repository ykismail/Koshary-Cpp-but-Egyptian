// declaration conflicts in one scope; shadowing in an inner scope is fine
rakam x = 1;
kasr x = 2.0;
sabet rakam LIMIT = 10;
rakam LIMIT;
rakam add(rakam a, rakam b) { rag3 a + b; }
rakam add;
rakam twice(rakam n, rakam n) { rag3 n; }
rakam inc(rakam v) {
    rakam v = 1;
    rag3 v;
}
fasl Box { rakam wd; rakam wd; }
rakam Box;
{
    rakam x = 3;
    adeek(x);
}
adeek(add(x, LIMIT) + twice(1, 2) + inc(3));

// expect: [ERROR] line 3: redeclaration of variable 'x': already declared as a variable on line 2 in this scope
// expect: [ERROR] line 5: redeclaration of variable 'LIMIT': already declared as a constant on line 4 in this scope
// expect: [ERROR] line 7: redeclaration of variable 'add': already declared as a function on line 6 in this scope
// expect: [ERROR] line 8: duplicate parameter 'n' (already declared on line 8)
// expect: [ERROR] line 10: redeclaration of variable 'v': it is already a parameter (line 9)
// expect: [ERROR] line 13: redeclaration of variable 'wd': already declared as a attribute on line 13 in this scope
// expect: [ERROR] line 14: redeclaration of variable 'Box': already declared as a class on line 13 in this scope
