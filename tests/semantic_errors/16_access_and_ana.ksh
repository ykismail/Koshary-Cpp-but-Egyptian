// bonus: serri members are only for their own class, and ana needs a class
fasl Account {
    serri kasr balance = 0.0;
    makshoof kalam owner;
    rakam id;
    serri wala_haga audit() { adeek(balance); }
    makshoof wala_haga moveTo(Account other) { other.balance += balance; ana.audit(); other.audit(); }
}
fasl Secret { serri Secret() { } Secret make() { rag3 gedid Secret(); } }
fasl Thief {
    Account victim;
    kasr peek() { rag3 victim.balance; }
}
Account a = gedid Account();
a.owner = "mona";
a.id = 1;
a.moveTo(a);
a.balance = 5.0;
adeek(a.balance);
a.balance++;
edini(a.balance);
a.audit();
Secret s = gedid Secret();
ana.owner = "x";
adeek(ana == fady);
rakam f() { rag3 ana.id; }

// expect: [ERROR] line 12: attribute 'balance' is serri in class 'Account', so it cannot be used outside that class
// expect: [ERROR] line 18: attribute 'balance' is serri in class 'Account', so it cannot be used outside that class
// expect: [ERROR] line 19: attribute 'balance' is serri in class 'Account', so it cannot be used outside that class
// expect: [ERROR] line 20: attribute 'balance' is serri in class 'Account', so it cannot be used outside that class
// expect: [ERROR] line 21: attribute 'balance' is serri in class 'Account', so it cannot be used outside that class
// expect: [ERROR] line 22: method 'audit' is serri in class 'Account', so it cannot be used outside that class
// expect: [ERROR] line 23: constructor 'Secret' is serri in class 'Secret', so it cannot be used outside that class
// expect: [ERROR] line 24: ana used outside a class
// expect: [ERROR] line 25: ana used outside a class
// expect: [ERROR] line 26: ana used outside a class
