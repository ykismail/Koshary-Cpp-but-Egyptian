// hasab with fallthrough, khalas, ay_haga, and a khalas inside a nested loop
rakam day = 2;
hasab (day) {
    law_kan 1:
        adeek("one");
        khalas;
    law_kan 2:
    law_kan 3:
        toolma (day < 5) {
            day++;
            khalas;
        }
        adeek("two or three");
    ay_haga:
        adeek("other");
}
harf g = 'a';
hasab (g) {
    law_kan 'a': adeek(1); khalas;
}
