%{
/*
 * Koshary - Parser (CMP(N)403)
 * Phase 1: grammar only (accept / reject the program).
 * Phase 2 will add: symbol table, quadruple generation, semantic checks,
 *                   and error recovery rules.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

extern int yylex(void);
extern int yylineno;
extern char *yytext;
extern FILE *yyin;
extern int lex_errors;

void yyerror(const char *s);
int syntax_errors = 0;
%}

%define parse.error verbose

/*
 * User-facing messages. Change the wording here only; every message must still
 * include the line number and the real reason for the error.
 * "%code provides" copies this block into parser.tab.h, so the lexer gets it too
 * and the project needs no extra header file.
 */
%code provides {
#define SUCCESS_MESSAGE         "Tamam ya basha! Eshta w fol 3alek ✔"
#define FAILURE_MESSAGE         "Mesh tamam ya basha ✘"
#define LEXICAL_ERROR_PREFIX    "Harf gharib: eh dah ya negm?"
#define SYNTAX_ERROR_PREFIX     "Ya3ni eh ya coach? Fahemny"
#define SEMANTIC_ERROR_PREFIX   "Ghalat ya m3allem"       /* used from Phase 2 */
}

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
%token CLASS "fasl" NEW "gedid" THIS "ana" PUBLIC "makshoof" PRIVATE "serri"
%token PRINT "adeek" INPUT "edini" NULL_LITERAL "fady"
%token EQ "==" NE "!=" LE "<=" GE ">=" AND "&&" OR "||"
%token INC "++" DEC "--"
%token ADD_ASSIGN "+=" SUB_ASSIGN "-=" MUL_ASSIGN "*=" DIV_ASSIGN "/=" MOD_ASSIGN "%="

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
    : type decl_list ';'                /* rakam a, b = 2, c[5]; */
    ;

decl_list
    : decl_item
    | decl_list ',' decl_item
    ;

decl_item
    : IDENTIFIER
    | IDENTIFIER '=' expr
    | IDENTIFIER '[' INT_LITERAL ']'                            /* array        */
    | IDENTIFIER '[' INT_LITERAL ']' '=' '{' arg_list '}'       /* array + init */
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
    | type IDENTIFIER '[' ']'           /* array parameter */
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
    : access_opt var_decl                                           /* attribute   */
    | access_opt type IDENTIFIER '(' param_list_opt ')' block       /* method      */
    | access_opt IDENTIFIER '(' param_list_opt ')' block            /* constructor */
    ;

access_opt
    : /* empty */                       /* default access (decided in Phase 2) */
    | PUBLIC
    | PRIVATE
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
    | PRINT '(' expr ')' ';'                    /* adeek(x);  output */
    | INPUT '(' postfix_expr ')' ';'            /* edini(x);  input  */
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
    | postfix_expr ADD_ASSIGN expr
    | postfix_expr SUB_ASSIGN expr
    | postfix_expr MUL_ASSIGN expr
    | postfix_expr DIV_ASSIGN expr
    | postfix_expr MOD_ASSIGN expr
    | postfix_expr INC                  /* x++ */
    | postfix_expr DEC                  /* x-- */
    | INC postfix_expr                  /* ++x */
    | DEC postfix_expr                  /* --x */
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
    | postfix_expr '[' expr ']'                         /* array element     */
    ;

literal
    : INT_LITERAL
    | FLOAT_LITERAL
    | CHAR_LITERAL
    | STRING_LITERAL
    | BOOL_LITERAL
    | NULL_LITERAL                      /* fady */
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
    /* drop bison's generic "syntax error, " prefix and keep the reason */
    if (strncmp(s, "syntax error, ", 14) == 0) s += 14;

    if (yytext == NULL || yytext[0] == '\0')
        fprintf(stderr, SYNTAX_ERROR_PREFIX " (line %d, end of file): %s\n", yylineno, s);
    else
        fprintf(stderr, SYNTAX_ERROR_PREFIX " (line %d, near '%s'): %s\n", yylineno, yytext, s);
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
        printf(SUCCESS_MESSAGE "\n");
        return 0;
    }
    printf(FAILURE_MESSAGE " (%d lexical, %d syntax error(s))\n", lex_errors, syntax_errors);
    return 1;
}
