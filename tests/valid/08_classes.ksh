fasl Point {
    rakam x;
    rakam y = 0;

    Point(rakam px, rakam py) {
        ana.x = px;
        ana.y = py;
    }

    wala_haga move(rakam dx, rakam dy) {
        x = x + dx;
        y = y + dy;
    }

    rakam getX() {
        rag3 x;
    }
}

fasl Circle {
    Point center;
    kasr radius;

    kasr area() {
        rag3 3.14 * radius * radius;
    }
}

Point p = gedid Point(1, 2);
Point q;
q = gedid Point(0, 0);
p.x = 5;
p.move(1, -1);
rakam px = p.getX();
Circle c = gedid Circle();
c.center = p;
c.center.x = 10;
c.radius = 2.5;
etba3(c.area());
etba3(c.center.getX() + 1);
