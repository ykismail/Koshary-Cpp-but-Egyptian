// operators need operands of the right type
rakam i = 7;
kasr f = 1.5;
kalam s = "ah";
ah_la b = aywa;
harf c = 'q';
kalam t = s + s;
rakam m = i % f;
kasr g = f % 2;
ah_la x = i && b;
ah_la y = b aw f;
rakam z = -b;
ah_la w2 = msh i;
ah_la lt = s < "b";
ah_la ok = c < 'z' w f > i w s == "ah";
ah_la eq = s == 1;
s += "x";
i += f;
i %= 2;
c++;
b--;
adeek(t);
adeek(m);
adeek(g);
adeek(x);
adeek(y);
adeek(z);
adeek(w2);
adeek(lt);
adeek(ok);
adeek(eq);

// expect: [ERROR] line 7: type mismatch: operator '+' cannot be applied to 'kalam' and 'kalam' (needs rakam or kasr)
// expect: [ERROR] line 8: type mismatch: operator '%' cannot be applied to 'rakam' and 'kasr' (needs rakam)
// expect: [ERROR] line 9: type mismatch: operator '%' cannot be applied to 'kasr' and 'rakam' (needs rakam)
// expect: [ERROR] line 10: type mismatch: operator '&&' cannot be applied to 'rakam' and 'ah_la' (needs ah_la)
// expect: [ERROR] line 11: type mismatch: operator '||' cannot be applied to 'ah_la' and 'kasr' (needs ah_la)
// expect: [ERROR] line 12: type mismatch: operator '-' cannot be applied to 'ah_la' (needs rakam or kasr)
// expect: [ERROR] line 13: type mismatch: operator '!' cannot be applied to 'rakam' (needs ah_la)
// expect: [ERROR] line 14: type mismatch: operator '<' cannot be applied to 'kalam' and 'kalam' (needs numbers or two harf)
// expect: [ERROR] line 16: type mismatch: operator '==' cannot be applied to 'kalam' and 'rakam' (needs comparable types)
// expect: [ERROR] line 17: type mismatch: operator '+=' cannot be applied to 'kalam' and 'kalam' (both must be rakam or kasr)
// expect: [ERROR] line 18: type mismatch: 'i' is rakam and cannot hold the kasr result of '+='
// expect: [ERROR] line 20: type mismatch: operator '++' needs a rakam or kasr operand, got 'harf'
// expect: [ERROR] line 21: type mismatch: operator '--' needs a rakam or kasr operand, got 'ah_la'
