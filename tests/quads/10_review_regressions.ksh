// attribute initializers store through this; obj.arr[i] loads the array with GET_ATTR first;
// a bare attribute array inside a method is stored like a variable;
// a kasr hasab value converts rakam case labels
fasl Team {
    rakam scores[3] = {1, 2, 3};
    rakam n = 4;
    wala_haga reset() {
        scores[1] = 0;
        ana.scores[0] = 0;
    }
}
Team t = gedid Team();
t.scores[2] = 7;
t.scores[1] += 2;
kasr q = 1.5;
hasab (q) {
    law_kan 1: adeek(q);
}
