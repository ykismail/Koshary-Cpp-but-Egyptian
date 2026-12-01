rakam x = 0;
x++;
x--;
++x;
--x;
x += 5;
x -= 2;
x *= 3;
x /= 2;
x %= 4;
lef (rakam i = 0; i < 10; i++) x += i;
lef (rakam j = 10; j > 0; j -= 2) x--;
fasl C { rakam n; wala_haga tick() { ana.n++; n += 1; } }
C c = gedid C();
c.n++;
c.n *= 2;
