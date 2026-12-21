// reading a variable before it has a value is a warning (reported once per variable)
rakam a;
rakam b = a + 1;
adeek(a);
rakam c;
c += 2;
rakam d;
edini(d);
adeek(d);
rakam e;
e = 5;
adeek(e + b + c);
rakam arr[3];
adeek(arr[0]);
arr[1] = 4;
adeek(arr[1]);

// expect: [WARNING] line 3: 'a' is used before being initialized
// expect: [WARNING] line 6: 'c' is used before being initialized
// expect: [WARNING] line 14: 'arr' is used before being initialized
