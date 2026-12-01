%{
/*
 * Koshary - Parser (CMP(N)403)
 * Phase 1: grammar only (accept / reject the program).
 * Phase 2 will add: symbol table, quadruple generation, semantic checks,
 *                   and error recovery rules.
 */
#include <stdio.h>
#include <stdlib.h>

extern int yylex(void);
extern int yylineno;
extern char *yytext;
extern FILE *yyin;
extern int lex_errors;

void yyerror(const char *s);
int syntax_errors = 0;
%}

%define parse.error verbose

%union {
    int    ival;
    double fval;
    int    bval;
    char  *sval;
}

/* ---------- tokens ---------- */
/* the quoted aliases are what appears in syntax error messages */
%token INT "rakam" FLOAT "kasr" CHAR "harf" STRING "kalam"
%token BOOL "ah_la" VOID "wala_haga" CONST "sabet"
%token IF "law" ELSE "gher_kda" WHILE "toolma" FOR "lef"
%token REPEAT "kamel" UNTIL "lehad" SWITCH "hasab" CASE "law_kan"
%token DEFAULT "ay_haga" BREAK "khalas" CONTINUE "kammel" RETURN "rag3"
%token CLASS "fasl" NEW "gedid" THIS "ana" PRINT "etba3"
%token EQ "==" NE "!=" LE "<=" GE ">=" AND "&&" OR "||"

%token <ival> INT_LITERAL    "integer literal"
%token <fval> FLOAT_LITERAL  "float literal"
%token <bval> BOOL_LITERAL   "boolean literal"
%token <sval> CHAR_LITERAL   "char literal"
%token <sval> STRING_LITERAL "string literal"
%token <sval> IDENTIFIER     "identifier"

/* ---------- precedence (lowest first) ---------- */
%nonassoc LOWER_THAN_ELSE
%nonassoc ELSE

%left OR
%left AND
%left EQ NE
%left '<' '>' LE GE
%left '+' '-'
%left '*' '/' '%'
%right '!' UMINUS

%start program

%%

/* ================= program structure ================= */

program
    : top_list
    ;

top_list
    : /* empty */
    | top_list top_item
    ;

top_item
    : class_decl
    | func_decl
    | statement
    ;

/* ================= types ================= */

type
    : INT
    | FLOAT
    | CHAR
    | STRING
    | BOOL
    | VOID
    | IDENTIFIER            /* class name used as a type */
    ;

/* ================= declarations ================= */

var_decl
    : type IDENTIFIER ';'
    | type IDENTIFIER '=' expr ';'
    ;

const_decl
    : CONST type IDENTIFIER '=' expr ';'
    ;

/* ================= functions ================= */

func_decl
    : type IDENTIFIER '(' param_list_opt ')' block
    ;

param_list_opt
    : /* empty */
    | param_list
    ;

param_list
    : param
    | param_list ',' param
    ;

param
    : type IDENTIFIER
    ;

/* ================= classes ================= */

class_decl
    : CLASS IDENTIFIER '{' member_list '}'
    ;

member_list
    : /* empty */
    | member_list member
    ;

member
    : var_decl                                          /* attribute   */
    | type IDENTIFIER '(' param_list_opt ')' block      /* method      */
    | IDENTIFIER '(' param_list_opt ')' block           /* constructor */
    ;

/* ================= statements ================= */

statement
    : var_decl
    | const_decl
    | assignment ';'
    | expr ';'                                  /* e.g. function / method call */
    | block
    | if_stmt
    | while_stmt
    | repeat_stmt
    | for_stmt
    | switch_stmt
    | BREAK ';'
    | CONTINUE ';'
    | RETURN ';'
    | RETURN expr ';'
    | PRINT '(' expr ')' ';'
    | ';'                                       /* empty statement */
    ;

block
    : '{' stmt_list '}'
    ;

stmt_list
    : /* empty */
    | stmt_list statement
    ;

/* lvalue validity (x, obj.attr, this.attr) is checked in Phase 2 */
assignment
    : postfix_expr '=' expr
    ;

if_stmt
    : IF '(' expr ')' statement %prec LOWER_THAN_ELSE
    | IF '(' expr ')' statement ELSE statement
    ;

while_stmt
    : WHILE '(' expr ')' statement
    ;

repeat_stmt
    : REPEAT statement UNTIL '(' expr ')' ';'
    ;

for_stmt
    : FOR '(' for_init ';' expr_opt ';' for_update ')' statement
    ;

for_init
    : /* empty */
    | assignment
    | type IDENTIFIER '=' expr
    ;

for_update
    : /* empty */
    | assignment
    ;

expr_opt
    : /* empty */
    | expr
    ;

switch_stmt
    : SWITCH '(' expr ')' '{' case_list default_opt '}'
    ;

case_list
    : /* empty */
    | case_list case_clause
    ;

case_clause
    : CASE case_label ':' stmt_list
    ;

case_label
    : INT_LITERAL
    | '-' INT_LITERAL
    | CHAR_LITERAL
    | BOOL_LITERAL
    | STRING_LITERAL
    ;

default_opt
    : /* empty */
    | DEFAULT ':' stmt_list
    ;

/* ================= expressions ================= */

expr
    : expr OR  expr
    | expr AND expr
    | expr EQ  expr
    | expr NE  expr
    | expr '<' expr
    | expr '>' expr
    | expr LE  expr
    | expr GE  expr
    | expr '+' expr
    | expr '-' expr
    | expr '*' expr
    | expr '/' expr
    | expr '%' expr
    | '-' expr %prec UMINUS
    | '!' expr
    | postfix_expr
    | literal
    | '(' expr ')'
    | NEW IDENTIFIER '(' arg_list_opt ')'       /* object instantiation */
    ;

postfix_expr
    : IDENTIFIER                                        /* variable          */
    | THIS
    | IDENTIFIER '(' arg_list_opt ')'                   /* function call     */
    | postfix_expr '.' IDENTIFIER                       /* attribute access  */
    | postfix_expr '.' IDENTIFIER '(' arg_list_opt ')'  /* method call       */
    ;

literal
    : INT_LITERAL
    | FLOAT_LITERAL
    | CHAR_LITERAL
    | STRING_LITERAL
    | BOOL_LITERAL
    ;

arg_list_opt
    : /* empty */
    | arg_list
    ;

arg_list
    : expr
    | arg_list ',' expr
    ;

%%

void yyerror(const char *s) {
    if (yytext == NULL || yytext[0] == '\0')
        fprintf(stderr, "Syntax error at line %d (end of file): %s\n", yylineno, s);
    else
        fprintf(stderr, "Syntax error at line %d near '%s': %s\n", yylineno, yytext, s);
    syntax_errors++;
}

int main(int argc, char **argv) {
    if (argc > 1) {
        yyin = fopen(argv[1], "r");
        if (!yyin) {
            perror(argv[1]);
            return 2;
        }
    }

    int result = yyparse();

    if (result == 0 && lex_errors == 0 && syntax_errors == 0) {
        printf("Parsing completed successfully.\n");
        return 0;
    }
    printf("Parsing failed (%d lexical, %d syntax error(s)).\n", lex_errors, syntax_errors);
    return 1;
}
