// objects as attributes, parameters, return values, array elements and method receivers
fasl Point {
    makshoof rakam x = 0, y = 0;
    makshoof Point(rakam px, rakam py) { ana.x = px; ana.y = py; }
    makshoof wala_haga move(rakam dx, rakam dy) { x += dx; ana.y += dy; }
    makshoof ah_la same(Point other) { rag3 x == other.x w y == other.y; }
}
fasl Circle {
    serri Point center = fady;
    makshoof kasr radius = 1;               // rakam -> kasr
    makshoof Circle(Point c, kasr r) { center = c; radius = r; }
    makshoof Point getCenter() { rag3 center; }
    makshoof wala_haga grow(kasr by) { radius += by; }
    makshoof wala_haga growTwice(kasr by) { grow(by); ana.grow(by); }
    makshoof ah_la bigger(Circle other) { rag3 radius > other.radius w other.center != fady; }
}
fasl Node {
    rakam value;
    Node next;                              // a class may use itself
    rakam sum() { law (next == fady) rag3 value; rag3 value + next.sum(); }
}
Point origin() { rag3 gedid Point(0, 0); }

Circle a = gedid Circle(gedid Point(1, 2), 3), b = gedid Circle(origin(), 2.5);
a.growTwice(1);
a.getCenter().move(1, -1);
a.getCenter().x++;
adeek(a.getCenter().same(b.getCenter()) aw a.bigger(b));

Node list = gedid Node();
list.value = 1;
list.next = gedid Node();
list.next.value = 2;
list.next.next = fady;
adeek(list.sum());

Point pts[2] = {gedid Point(1, 1), gedid Point(2, 2)};
lef (rakam i = 0; i < 2; i++) pts[i].move(i, i);
pts[0].x = pts[1].y;
sabet Point home = origin();
adeek(home.x);
{
    rakam Point = 3;                        // an inner scope may reuse a class name
    adeek(Point);
}
