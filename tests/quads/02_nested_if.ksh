// nested law / gher_kda, dangling gher_kda binds to the nearest law
rakam x = 5, y = 0;
law (x > 3) {
    law (x > 4) y = 1;
    gher_kda y = 2;
} gher_kda {
    y = 3;
}
law (y == 1) adeek(y);
