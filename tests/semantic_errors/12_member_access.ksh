// undeclared objects, attributes and methods, and members of things that are not objects
fasl Point {
    rakam x;
    rakam getX() { rag3 ana.z; }
    wala_haga early() { ana.late(); }
    wala_haga late() { x = 1; }
}
fasl Circle { Point center; }
Circle c = gedid Circle();
rakam n = 1;
Point pts[2];
ghost.x = 1;
ghost.run();
adeek(ghost.x);
c.radius = 2;
adeek(c.radius);
c.center.w1 = 3;
c.center.fly(1);
c.missing.x = 4;
adeek(c.missing.x + 1);
c.missing++;
edini(c.missing);
adeek(n.x);
n.run();
adeek(pts.x);
adeek(c.center.getX);
c.center.x();
c.center.getX = 1;
Point.x = 1;
c.center.x.y = 1;

// expect: [ERROR] line 4: class 'Point' has no attribute 'z' declared before this line
// expect: [ERROR] line 5: class 'Point' has no method 'late' declared before this line
// expect: [ERROR] line 12: undeclared object 'ghost'
// expect: [ERROR] line 13: undeclared object 'ghost'
// expect: [ERROR] line 14: undeclared object 'ghost'
// expect: [ERROR] line 15: class 'Circle' has no attribute 'radius'
// expect: [ERROR] line 16: class 'Circle' has no attribute 'radius'
// expect: [ERROR] line 17: class 'Point' has no attribute 'w1'
// expect: [ERROR] line 18: class 'Point' has no method 'fly'
// expect: [ERROR] line 19: class 'Circle' has no attribute 'missing'
// expect: [ERROR] line 20: class 'Circle' has no attribute 'missing'
// expect: [ERROR] line 21: class 'Circle' has no attribute 'missing'
// expect: [ERROR] line 22: class 'Circle' has no attribute 'missing'
// expect: [ERROR] line 23: 'n' is 'rakam', not an object, so it has no member 'x'
// expect: [ERROR] line 24: 'n' is 'rakam', not an object, so it has no member 'run'
// expect: [ERROR] line 25: 'pts' is an array, so it has no member 'x'; use an element such as pts[0].x
// expect: [ERROR] line 26: 'getX' is a method of class 'Point'; call it as getX(...)
// expect: [ERROR] line 27: 'x' is an attribute of class 'Point', not a method, so it cannot be called
// expect: [ERROR] line 28: 'getX' is a method of class 'Point'; call it as getX(...)
// expect: [ERROR] line 29: 'Point' is a class name, not a value
// expect: [ERROR] line 30: 'x' is 'rakam', not an object, so it has no member 'y'
