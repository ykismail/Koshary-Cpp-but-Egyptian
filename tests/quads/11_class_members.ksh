// class, constructor and method markers, attribute initializers, gedid, method calls
fasl Point {
    rakam x = 0;
    kasr w1 = 1;
    Point(rakam px, kasr pw) { ana.x = px; w1 = pw; }
    wala_haga move(rakam dx) { ana.x = ana.x + dx; }
    rakam getX() { move(1); rag3 ana.x; }
}
fasl Empty { }
Point p = gedid Point(1, 2);
Empty e = gedid Empty();
p.move(5);
adeek(p.getX());
adeek(e == fady);
