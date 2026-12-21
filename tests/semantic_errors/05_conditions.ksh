// law / toolma / lehad / lef conditions must be ah_la, hasab needs a simple value
rakam n = 3;
law (n) adeek(n);
toolma (n - 1) n--;
kamel { n++; } lehad (n);
lef (rakam i = 0; i + 1; i++) adeek(i);
law (n > 1 w n < 9) adeek("in range");
fasl Box { rakam wd; }
Box bx = gedid Box();
hasab (bx) {
    law_kan 1: adeek(1);
}

// expect: [ERROR] line 3: type mismatch: the condition of 'law' must be ah_la, got 'rakam'
// expect: [ERROR] line 4: type mismatch: the condition of 'toolma' must be ah_la, got 'rakam'
// expect: [ERROR] line 5: type mismatch: the condition of 'lehad' must be ah_la, got 'rakam'
// expect: [ERROR] line 6: type mismatch: the condition of 'lef' must be ah_la, got 'rakam'
// expect: [ERROR] line 10: type mismatch: the hasab value must be rakam, kasr, harf, kalam or ah_la, got 'Box'
