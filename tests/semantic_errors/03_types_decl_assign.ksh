// declarations and assignments must store a value of a compatible type
rakam i = 1;
kasr f = i;
rakam bad = 2.5;
ah_la flag = 1;
kalam name = 'c';
harf ch = "text";
rakam n = fady;
wala_haga nothing;
rakam nums[3] = {1, 2.5, 3};
rakam more[2] = {1, 2, 3};
rakam none[0];
f = 3;
i = f;
flag = i > 0;
name = flag;
adeek(f);
adeek(i);
adeek(flag);
adeek(name);
adeek(ch);
adeek(nums[0] + more[0]);

// expect: [ERROR] line 4: type mismatch: cannot initialize 'bad' of type 'rakam' with a 'kasr' value (kasr is never converted to rakam implicitly)
// expect: [ERROR] line 5: type mismatch: cannot initialize 'flag' of type 'ah_la' with a 'rakam' value
// expect: [ERROR] line 6: type mismatch: cannot initialize 'name' of type 'kalam' with a 'harf' value
// expect: [ERROR] line 7: type mismatch: cannot initialize 'ch' of type 'harf' with a 'kalam' value
// expect: [ERROR] line 8: type mismatch: cannot initialize 'n' of type 'rakam' with a 'fady' value (fady can only be stored in an object)
// expect: [ERROR] line 9: variable 'nothing' cannot have type wala_haga
// expect: [ERROR] line 10: type mismatch: element 1 of array 'nums' must be 'rakam', got 'kasr' (kasr is never converted to rakam implicitly)
// expect: [ERROR] line 11: too many initial values for array 'more': its size is 2, got 3
// expect: [ERROR] line 12: array 'none' must have a positive size, got 0
// expect: [ERROR] line 14: type mismatch: cannot assign a 'kasr' value to 'i' of type 'rakam' (kasr is never converted to rakam implicitly)
// expect: [ERROR] line 16: type mismatch: cannot assign a 'ah_la' value to 'name' of type 'kalam'
