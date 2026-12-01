rakam x = 5;
law (x > 3) etba3(x);
law (x > 10) {
    x = 10;
} gher_kda {
    x = 0;
}
// dangling gher_kda binds to the nearest law
law (x > 0)
    law (x > 2) x = 1;
    gher_kda x = 2;
law (x == 1) x = 1; gher_kda law (x == 2) x = 2; gher_kda x = 3;
