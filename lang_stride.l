%{
#include <cstdio>
#include <cstdlib>
#include <charconv>
#include "stride/parser/token_arena.h"
#include "lang_stride.parser.hpp"
#define YY_DECL extern "C" int yylex()

using namespace std;

void recordComment(int line, int column, const char *text);
int yycolumn = 1;
#define YY_USER_ACTION \
    yylloc.first_line = yylloc.last_line = yylineno; \
    yylloc.first_column = yycolumn; \
    yylloc.last_column = yycolumn + yyleng - 1; \
    yycolumn += yyleng;

inline double parse_double(const char *s, size_t len) {
    double val = 0.0;
    std::from_chars(s, s + len, val);
    return val;
}

inline int64_t parse_int64(const char *s, size_t len) {
    int64_t val = 0;
    std::from_chars(s, s + len, val);
    return val;
}

inline char* arena_strdup(const char *s, size_t len) {
    return strd::getTokenArena().dup(s, len);
}

%}

%option noyywrap
%option nodefault
%option yylineno
%option 8bit
%option never-interactive

DIGIT       [0-9]
LETTER      [a-z]
CLETTER     [A-Z]
HEXLETTER   [A-Fa-f]

%%
"("     |
")"     |
"{"     |
"}"     |
"["     |
"]"     |
"+"     |
"-"     |
"*"     |
"/"     { return yytext[0]; }

","     { return COMMA; }
"."     { return DOT; }
":"     { return COLON; }
"::"    { return COLONCOLON; }
";"     { return SEMICOLON; }
">>"    { return STREAM; }

"&&"    { return AND; }
"||"    { return OR; }
"!"     { return NOT; }

"&"     { return BITAND; }
"|"     { return BITOR; }
"~"     { return BITNOT; }
"@"     { return AT; }

"use"           { return USE; }
"package"       { return PACKAGE; }
"version"       { return VERSION; }
"with"          { return WITH; }
"import"        { return IMPORT; }
"as"            { return AS; }
"for"           { return FOR; }
"in"            { return IN; }
"none"          { return NONE; }
"on"            { return ON; }
"off"           { return OFF; }

"and"           { return AND; }
"or"            { return OR; }
"not"           { return NOT; }

"streamRate"    { return STREAMRATE; }

".."            { return DOTDOT; }
{DIGIT}+/".."   { yylval.ival = parse_int64(yytext, yyleng); return INT; }

{DIGIT}+\.{DIGIT}*  { yylval.fval = parse_double(yytext, yyleng); return REAL; }
{DIGIT}*\.{DIGIT}+  { yylval.fval = parse_double(yytext, yyleng); return REAL; }
0[xX]({DIGIT}|{HEXLETTER})+  { yylval.sval = arena_strdup(yytext, yyleng); return HEX; }
0[bB][01]+                  { yylval.sval = arena_strdup(yytext, yyleng); return BIN; }
{DIGIT}+            { yylval.ival = parse_int64(yytext, yyleng); return INT; }

(_)*{CLETTER}({LETTER}|{CLETTER}|{DIGIT}|_)*    { yylval.sval = arena_strdup(yytext, yyleng); return UVAR; }
(_)*{LETTER}({LETTER}|{CLETTER}|{DIGIT})*       { yylval.sval = arena_strdup(yytext, yyleng); return WORD; }

'[^']*'             { yylval.sval = arena_strdup(yytext + 1, yyleng - 2); return STRING; }

\"[^\"]*\"          { yylval.sval = arena_strdup(yytext + 1, yyleng - 2); return STRING; }

[ \t]+              {   /* Skip spaces and tabs */ }
\r?\n               {   yycolumn = 1; /* Reset column on newline */ }
"#".*               {   recordComment(yylloc.first_line, yylloc.first_column, yytext); }
.                   {   yylval.sval = arena_strdup(yytext, yyleng);
                        return ERROR; }
%%
