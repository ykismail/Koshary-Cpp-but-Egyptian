// arithmetic precedence, unary minus, relational and logical (incl. w / aw / msh)
rakam a = 2, b = 3, c;
c = a + b * 4 - (a - b) / 2 % 3;
c = -a;
ah_la ok = a > 1 w msh (b == 0 aw c <= 1);
ah_la r = a != b;
r = a >= b && a < b || !r;
adeek(c);
adeek(ok);
adeek(r);
