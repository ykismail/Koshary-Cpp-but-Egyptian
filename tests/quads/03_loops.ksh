// toolma with kammel / khalas, kamel ... lehad, lef with and without its parts
rakam i = 0, s = 0;
toolma (i < 10) {
    i++;
    law (i == 5) kammel;
    law (i == 8) khalas;
    s += i;
}
kamel {
    i--;
    law (i == 2) kammel;
} lehad (i <= 0);
lef (rakam k = 0; k < 3; k++) s = s + k;
lef (;;) khalas;
adeek(s);
