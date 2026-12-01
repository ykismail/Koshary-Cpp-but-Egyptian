fasl Account {
    serri kasr balance;
    makshoof kalam owner;
    rakam id;                       // no modifier

    makshoof Account(kalam o) {
        owner = o;
        balance = 0.0;
    }

    makshoof wala_haga deposit(kasr amount) {
        law (amount > 0.0) balance += amount;
    }

    serri ah_la valid() { rag3 balance >= 0.0; }
}
Account acc = gedid Account("jooo");
acc.deposit(100.0);
