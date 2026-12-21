%{
/*
 * Koshary - Lexical analyzer (CMP(N)403)
 * Phase 1: recognize tokens and pass semantic values to the parser.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "parser.tab.h"   /* token codes + message macros + YYLTYPE */

void lex_error(const char *msg);
static int comment_start_line = 0;   /* for "unterminated block comment" */

/* Stamp each token with the line it was scanned on, before lookahead
 * advances yylineno. Declaration lines in the parser use @n.first_line. */
#define YY_USER_ACTION \
    yylloc.first_line = yylloc.last_line = yylineno;
%}

%option yylineno
%option noyywrap
%option nounput
%option noinput

%x COMMENT

DIGIT       [0-9]
LETTER      [a-zA-Z_]
ID          {LETTER}({LETTER}|{DIGIT})*

%%

  /* ---------- whitespace & comments ---------- */
[ \t\r\n]+                  { /* skip */ }
"//".*                      { /* line comment */ }
"/*"                        { comment_start_line = yylineno; BEGIN(COMMENT); }
<COMMENT>"*/"               { BEGIN(INITIAL); }
<COMMENT>[^*\n]+            { /* skip */ }
<COMMENT>"*"                { /* skip */ }
<COMMENT>\n                 { /* skip, yylineno still counts */ }
<COMMENT><<EOF>>            {
                                char m[80];
                                snprintf(m, sizeof m, "unterminated block comment (opened on line %d)", comment_start_line);
                                lex_error(m); BEGIN(INITIAL); return 0;
                            }

  /* ---------- type keywords ---------- */
"rakam"                     { return INT; }
"kasr"                      { return FLOAT; }
"harf"                      { return CHAR; }
"kalam"                     { return STRING; }
"ah_la"                     { return BOOL; }
"wala_haga"                 { return VOID; }
"sabet"                     { return CONST; }

  /* ---------- control-flow keywords ---------- */
"law"                       { return IF; }
"gher_kda"                  { return ELSE; }
"toolma"                    { return WHILE; }
"lef"                       { return FOR; }
"kamel"                     { return REPEAT; }
"lehad"                     { return UNTIL; }
"hasab"                     { return SWITCH; }
"law_kan"                   { return CASE; }
"ay_haga"                   { return DEFAULT; }
"khalas"                    { return BREAK; }
"kammel"                    { return CONTINUE; }
"rag3"                      { return RETURN; }

  /* ---------- class / object keywords ---------- */
"fasl"                      { return CLASS; }
"gedid"                     { return NEW; }
"ana"                       { return THIS; }
"makshoof"                  { return PUBLIC; }
"serri"                     { return PRIVATE; }
"fady"                      { return NULL_LITERAL; }

  /* ---------- other keywords ---------- */
"adeek"                     { return PRINT; }
"edini"                     { return INPUT; }
"aywa"                      { yylval.bval = 1; return BOOL_LITERAL; }
"la2"                       { yylval.bval = 0; return BOOL_LITERAL; }

  /* ---------- word operators (same tokens as && || !) ---------- */
"w"                         { return AND; }
"aw"                        { return OR; }
"msh"                       { return '!'; }

  /* ---------- literals ---------- */
{DIGIT}+"."{DIGIT}+         { yylval.fval = atof(yytext); return FLOAT_LITERAL; }
{DIGIT}+                    { yylval.ival = atoi(yytext); return INT_LITERAL; }
\'([^'\\\n]|\\.)\'          { yylval.sval = strdup(yytext); return CHAR_LITERAL; }
\"([^"\\\n]|\\.)*\"         { yylval.sval = strdup(yytext); return STRING_LITERAL; }
\"([^"\\\n]|\\.)*           {
                                /* report it, then still hand the parser a string so the
                                 * rest of the statement is not misread as new errors */
                                lex_error("unterminated string literal (missing closing \")");
                                yylval.sval = (char *)malloc(yyleng + 2);
                                snprintf(yylval.sval, yyleng + 2, "%s\"", yytext);
                                return STRING_LITERAL;
                            }

  /* ---------- identifiers ---------- */
{ID}                        { yylval.sval = strdup(yytext); return IDENTIFIER; }

  /* ---------- multi-char operators ---------- */
"=="                        { return EQ; }
"!="                        { return NE; }
"<="                        { return LE; }
">="                        { return GE; }
"&&"                        { return AND; }
"||"                        { return OR; }
"++"                        { return INC; }
"--"                        { return DEC; }
"+="                        { return ADD_ASSIGN; }
"-="                        { return SUB_ASSIGN; }
"*="                        { return MUL_ASSIGN; }
"/="                        { return DIV_ASSIGN; }
"%="                        { return MOD_ASSIGN; }

  /* ---------- single-char operators & punctuation ---------- */
"+"|"-"|"*"|"/"|"%"         { return yytext[0]; }
"<"|">"|"!"|"="             { return yytext[0]; }
"("|")"|"{"|"}"|"["|"]"     { return yytext[0]; }
";"|","|"."|":"             { return yytext[0]; }

  /* ---------- anything else ---------- */
.                           { char m[64]; snprintf(m, sizeof m, "unexpected character '%s'", yytext); lex_error(m); }

%%

int lex_errors = 0;

void lex_error(const char *msg) {
    record_lex_error(yylineno, msg);
    lex_errors++;
}
