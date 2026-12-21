// bonus: khalas / kammel / rag3 must be inside a loop, hasab or function
khalas;
kammel;
rag3;
rakam n = 2;
hasab (n) {
    law_kan 2: kammel;
    ay_haga: khalas;
}
toolma (n > 0) {
    n--;
    law (n == 1) kammel;
    hasab (n) { law_kan 0: kammel; }
    khalas;
}
fasl Box {
    rakam wd;
    Box(rakam v) { wd = v; rag3 wd; }
}
Box bx = gedid Box(1);

// expect: [ERROR] line 2: khalas used outside a loop or hasab
// expect: [ERROR] line 3: kammel used outside a loop
// expect: [ERROR] line 4: rag3 used outside a function
// expect: [ERROR] line 7: kammel used outside a loop
// expect: [ERROR] line 18: constructor 'Box' cannot return a value
