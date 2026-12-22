// values stored in attributes must match the attribute's type
fasl Point { rakam x = "one"; Point() { ana.x = 'c'; } }
fasl Team {
    kasr avg;
    kalam name;
    ah_la active;
    Point corner;
    rakam scores[3];
}
Team t = gedid Team();
t.avg = 5;
t.corner = fady;
t.corner = gedid Point();
t.scores[0] = 1;
t.name = 5;
t.active = 1;
t.corner.x = 2.5;
t.corner = gedid Team();
t.corner = 3;
t.name = fady;
t.avg = fady;
t.scores = 1;
t.scores[1] = "two";
t.scores[3] = 1;
t.name += 1;
t.corner.x += 1.5;
t.active++;
t.corner.x %= 0;
edini(t.corner);
edini(t.scores);

// expect: [ERROR] line 2: type mismatch: cannot initialize 'x' of type 'rakam' with a 'kalam' value
// expect: [ERROR] line 2: type mismatch: cannot assign a 'harf' value to attribute 'Point.x' of type 'rakam'
// expect: [ERROR] line 15: type mismatch: cannot assign a 'rakam' value to attribute 'Team.name' of type 'kalam'
// expect: [ERROR] line 16: type mismatch: cannot assign a 'rakam' value to attribute 'Team.active' of type 'ah_la'
// expect: [ERROR] line 17: type mismatch: cannot assign a 'kasr' value to attribute 'Point.x' of type 'rakam' (kasr is never converted to rakam implicitly)
// expect: [ERROR] line 18: type mismatch: cannot assign a 'Team' value to attribute 'Team.corner' of type 'Point'
// expect: [ERROR] line 19: type mismatch: cannot assign a 'rakam' value to attribute 'Team.corner' of type 'Point'
// expect: [ERROR] line 20: type mismatch: cannot assign a 'fady' value to attribute 'Team.name' of type 'kalam' (fady can only be stored in an object)
// expect: [ERROR] line 21: type mismatch: cannot assign a 'fady' value to attribute 'Team.avg' of type 'kasr' (fady can only be stored in an object)
// expect: [ERROR] line 22: cannot assign to the whole array 'scores'; use an element such as scores[0]
// expect: [ERROR] line 23: type mismatch: cannot assign a 'kalam' value to 'scores' of type 'rakam'
// expect: [ERROR] line 24: index 3 is out of range for array 'scores' of size 3 (valid: 0..2)
// expect: [ERROR] line 25: type mismatch: operator '+=' cannot be applied to 'kalam' and 'rakam' (both must be rakam or kasr)
// expect: [ERROR] line 26: type mismatch: 'x' is rakam and cannot hold the kasr result of '+='
// expect: [ERROR] line 27: type mismatch: operator '++' needs a rakam or kasr operand, got 'ah_la'
// expect: [ERROR] line 28: modulo by zero in '%='
// expect: [ERROR] line 29: edini can only read a rakam, kasr, harf, kalam or ah_la value; 'corner' is 'Point'
// expect: [ERROR] line 30: cannot read input (edini) into the whole array 'scores'; use an element such as scores[0]
