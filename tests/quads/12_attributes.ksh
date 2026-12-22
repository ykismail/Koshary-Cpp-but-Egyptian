// attribute read / write: chained, compound, ++/--, edini, arrays and arrays of objects
fasl Point { rakam x; kasr f; }
fasl Circle { Point center; rakam tags[2]; Point getCenter() { rag3 ana.center; } }
Circle c = gedid Circle();
c.center = gedid Point();
c.center.x = 10;
rakam r = c.center.x;
c.center.x += 2;
c.center.f *= 3;
c.center.x++;
--c.center.x;
c.center.f = 1;
edini(c.center.x);
edini(c.tags[0]);
c.tags[1] = c.tags[0];
c.tags[r]--;
c.getCenter().x = 1;
Point pts[2];
pts[0] = c.center;
pts[0].x = pts[1].x;
c.center = fady;
