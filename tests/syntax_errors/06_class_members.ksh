// members lost to a syntax error are not also reported as undeclared
fasl Point {
    rakam 5x;
    rakam rakam;
    rakam ok;
}
Point p = gedid Point();
p.x = 1;
p.lost();
p.ok = 2 + ;
p.ok = 3;
adeek(p.ok);

// syntax-errors: 3
