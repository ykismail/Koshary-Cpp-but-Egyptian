// only variables, elements and attributes can be assigned or read into
sabet kasr PI = 3.14;
PI = 3.0;
PI++;
edini(PI);
rakam get() { rag3 1; }
get() = 2;
edini(get());
get = 3;
rakam nums[3];
nums = 5;
edini(nums);
fasl Box {
    rakam wd;
    wala_haga reset() { ana = fady; wd = 0; }
}
Box bx = gedid Box();
edini(bx);
nums[0] = 1;
adeek(nums[0]);

// expect: [ERROR] line 3: cannot assign to constant 'PI' (declared sabet on line 2)
// expect: [ERROR] line 4: cannot increment constant 'PI' (declared sabet on line 2)
// expect: [ERROR] line 5: cannot read input (edini) into constant 'PI' (declared sabet on line 2)
// expect: [ERROR] line 7: cannot assign to the result of calling 'get'
// expect: [ERROR] line 8: cannot read input (edini) into the result of calling 'get'
// expect: [ERROR] line 9: cannot assign to 'get': it is a function, not a variable
// expect: [ERROR] line 11: cannot assign to the whole array 'nums'; use an element such as nums[0]
// expect: [ERROR] line 12: cannot read input (edini) into the whole array 'nums'; use an element such as nums[0]
// expect: [ERROR] line 15: cannot assign to 'ana' (it is not a variable)
// expect: [ERROR] line 18: edini can only read a rakam, kasr, harf, kalam or ah_la value; 'bx' is 'Box'
