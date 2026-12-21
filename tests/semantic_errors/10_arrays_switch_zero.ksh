// bonus: array indexing, case labels and constant division by zero
rakam nums[4] = {1, 2, 3, 4};
rakam i = 2;
kasr f = 1.0;
adeek(nums[4]);
adeek(nums[f]);
adeek(i[0]);
nums[3] = nums[i] / 0;
i = i % 0;
f /= 0.0;
hasab (i) {
    law_kan 1: adeek(1); khalas;
    law_kan 2: adeek(2); khalas;
    law_kan 1: adeek(3); khalas;
    law_kan "two": adeek(4); khalas;
}
harf c = 'a';
hasab (c) {
    law_kan 'a': khalas;
    law_kan 'a': khalas;
}

// expect: [ERROR] line 5: index 4 is out of range for array 'nums' of size 4 (valid: 0..3)
// expect: [ERROR] line 6: type mismatch: array index must be rakam, got 'kasr'
// expect: [ERROR] line 7: 'i' is not an array, so it cannot be indexed
// expect: [ERROR] line 8: division by zero
// expect: [ERROR] line 9: modulo by zero
// expect: [ERROR] line 10: division by zero in '/='
// expect: [ERROR] line 14: duplicate law_kan label 1 in this hasab (first used on line 12)
// expect: [ERROR] line 15: type mismatch: law_kan label "two" is 'kalam', but the hasab value is 'rakam'
// expect: [ERROR] line 20: duplicate law_kan label 'a' in this hasab (first used on line 19)
