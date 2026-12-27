%{
#include <iostream>
#include <vector>
#include <cstdio>   // For fopen
#include <cerrno>   // For error codes
#include <cstring>  // For strerror
#include <cctype>   // For isxdigit
#include <cstdint>  // For INT64_MAX

#include "stride/parser/ast.h"

using namespace std;
using namespace strd;

extern "C" int yylex();
extern FILE *yyin;
extern int yylineno;
extern char *yytext;
extern int yycolumn;
extern void yyrestart(FILE *input_file);

std::vector<LangError> parseErrors;
std::vector<SourceComment> parseComments;
// Records where a node's source text ends, from the location of the rule
#define SET_NODE_END(node) \
    do { if (node) { (node)->setEnd(yyloc.last_line, yyloc.last_column); } } while (0)

// Called by the lexer for each comment
void recordComment(int line, int column, const char *text);

void yyerror(const char *s);

AST *tree_head;
uint64_t anonymous_counter = 0;

std::string currentAt;

AST *parse(const char *filename);

const char * currentFile;

std::vector<LangError> getErrors();

namespace strd { class ValueNode; class ListNode; }
// Node for a numeric literal with a type suffix, e.g. 255u8 or 0.5f32
strd::ValueNode *makeSuffixedLiteral(char *text, int line, int column);
// Node for a string literal (handles C-style escapes and r"..." / r'...' raw strings)
strd::ValueNode *makeStringLiteral(char *text, int line, int column);
// -value, keeping the literal's suffix
strd::ValueNode *negateLiteral(strd::ValueNode *value, int line, int column);
// Apply (or AND-combine) a @with condition across all children of a ListNode
static void applyFeatureConditionToList(strd::ListNode *list, const std::shared_ptr<strd::AST> &outerCond);

// Uncomment for verbose parsing
//#define STRIDE_DEBUG_PARSER

#ifdef STRIDE_DEBUG_PARSER
#define COUT cout
#define ENDL endl
#else
class NullStream {
public:
    void setFile() { /* no-op */ }
    template<typename TPrintable>
    NullStream& operator<<(TPrintable const&)
    { /* no-op */
        return *this;
    }
};
NullStream nstream;
#define COUT nstream
#define ENDL ""
#endif

%}

%code requires { #include "stride/parser/ast.h" }
%code requires { #include "stride/parser/entitynode.h" }
%code requires { #include "stride/parser/arraynode.h" }
%code requires { #include "stride/parser/declarationnode.h" }
%code requires { #include "stride/parser/expressionnode.h" }
%code requires { #include "stride/parser/functionnode.h" }
%code requires { #include "stride/parser/importnode.h" }
%code requires { #include "stride/parser/keywordnode.h" }
%code requires { #include "stride/parser/listnode.h" }
%code requires { #include "stride/parser/packagenode.h" }
%code requires { #include "stride/parser/platformnode.h" }
%code requires { #include "stride/parser/memberaccessnode.h" }
%code requires { #include "stride/parser/propertynode.h" }
%code requires { #include "stride/parser/rangenode.h" }
%code requires { #include "stride/parser/generatorrangenode.h" }
%code requires { #include "stride/parser/scopenode.h" }
%code requires { #include "stride/parser/streamnode.h" }
%code requires { #include "stride/parser/valuenode.h" }
%code requires { #include "stride/parser/desugar.h" }

%union {
    int64_t     ival;
    double  fval;
    char    *sval;
    strd::AST     *ast;
    strd::SystemNode *systemNode;
    strd::DeclarationNode *declarationNode;
    strd::StreamNode *streamNode;
    strd::PropertyNode *propertyNode;
    strd::ArrayNode *arrayNode;
    strd::EntityNode *entityNode;
    strd::FunctionNode *functionNode;
    strd::ExpressionNode *expressionNode;
    strd::ListNode *listNode;
    strd::ImportNode *importNode;
    strd::PackageNode *packageNode;
    strd::RangeNode *rangeNode;
    strd::GeneratorRangeNode *generatorRangeNode;
    strd::KeywordNode *keywordNode;
    strd::ScopeNode *scopeNode;
    strd::MemberAccessNode *memberAccessNode;
}

/* declare types for nodes */
%type <systemNode> systemDef
%type <systemNode> languagePlatform
%type <importNode> importDef
%type <packageNode> packageDef
%type <declarationNode> entityDef
%type <ast> entityType
%type <ast> properties
%type <propertyNode> property
%type <ast> propertyType
%type <streamNode> streamDef
%type <ast> streamExp
%type <ast> streamComp
%type <ast> valueComp
%type <ast> indexExp
%type <ast> indexComp
%type <arrayNode> bundleDef
%type <listNode> indexList
%type <rangeNode> indexRange
%type <functionNode> functionDef
%type <ast> atDef
%type <declarationNode> anonymousDeclDef
%type <listNode> listDef
%type <listNode> streamListDef
%type <listNode> valueList
%type <listNode> valueListDef
%type <listNode> entityListBlock
%type <listNode> entityListValue
%type <listNode> streamList
%type <listNode> listList
%type <ast> valueExp
%type <ast> valueListExp
%type <ast> scopeDef
%type <scopeNode> scope
%type <memberAccessNode> portPropertyDef
%type <ast> generatorRange
%type <declarationNode> callableDef
%type <declarationNode> portItem
%type <declarationNode> inputPortItem
%type <ast> propertyPortValue
%type <listNode> inputPortGroup
%type <listNode> portGroup
%type <listNode> portItemList
%type <propertyNode> propertyPort
%type <listNode> propertyPortList
%type <listNode> propertyPortListOpt
%type <ast> featureCondition
%type <ast> featureOrExp
%type <ast> featureAndExp
%type <ast> featureUnaryExp
%type <ast> featureAtom
%type <ast> withDef
%type <declarationNode> forceDef
%type <listNode> conditionalPropertyList
%type <ast> propertyValueItem
%type <listNode> startGroup
%type <ast> startItem
/* declare tokens */
%token  <ival>  INT
%token  <fval>  REAL
%token  <sval>  HEX
%token  <sval>  BIN
%token  <sval>  NUMLIT
%token  <sval>  UVAR
%token  <sval>  WORD
%token  <sval>  STRING
%token  <sval>  ERROR

%token '[' ']' '{' '}'
%token DOT COMMA COLON COLONCOLON SEMICOLON DOTDOT
%token USE VERSION WITH FORCE IMPORT PACKAGE AS FOR IN NONE ON OFF
%token BITAND BITOR BITNOT AT
%token STREAMRATE

/* Rules marked %prec PREFER_SHIFT reduce only when the lookahead is not
   one of the tokens on the line below it, which resolves these
   shift/reduce conflicts:
     use Name on Target       ON is the target, not an 'on' value
     name: Func();            the ';' ends a streamDef, not a valueExp
     Name[](...), Name[] @x   the '(' or AT starts a functionDef, not a bundle
     import A::B, package A::B
                              the '::' continues the name; it does not start
                              a root-qualified item (end the import with ';'
                              to put one right after it)
*/
%nonassoc PREFER_SHIFT
%nonassoc ON SEMICOLON AT '[' '{' WITH COLONCOLON

%left STREAM
%nonassoc DOTDOT
%left AND OR
%left BITAND BITOR
%left '+' '-'
%left '*' '/'
%right NOT
%right BITNOT
%right UMINUS
%left '(' ')'

%locations

%%

entry:
        /*epsilon*/     {}
    |   entry start     { COUT << ENDL << "Grabbing Next ..." << ENDL ; }
    |   entry SEMICOLON { COUT << "Ignoring Semicolon!" << ENDL ; }
    ;

start:
        systemDef {
            tree_head->addChild(std::shared_ptr<SystemNode>($1));
            COUT << "System Definition Resolved!" << ENDL;
        }
    |   packageDef  {
            tree_head->addChild(std::shared_ptr<PackageNode>($1));
            COUT << "Package Definition Resolved!" << ENDL;
        }
    |   importDef   {
            tree_head->addChild(std::shared_ptr<ImportNode>($1));
            COUT << "Import Definition Resolved!" << ENDL;
        }
    |   entityDef    {
            tree_head->addChild(std::shared_ptr<DeclarationNode>($1));
            COUT << "Entity Resolved!" << ENDL;
        }
    |   streamDef   {
            tree_head->addChild(std::shared_ptr<StreamNode>($1));
            COUT << "Stream Definition Resolved!" << ENDL;
        }
    |   withDef entityDef {
            $2->setCompilerProperty("_feature_condition", std::shared_ptr<AST>($1));
            tree_head->addChild(std::shared_ptr<DeclarationNode>($2));
        }
    |   withDef streamDef {
            $2->setCompilerProperty("_feature_condition", std::shared_ptr<AST>($1));
            tree_head->addChild(std::shared_ptr<StreamNode>($2));
        }
    |   withDef importDef {
            $2->setCompilerProperty("_feature_condition", std::shared_ptr<AST>($1));
            tree_head->addChild(std::shared_ptr<ImportNode>($2));
        }
    |   withDef systemDef {
            $2->setCompilerProperty("_feature_condition", std::shared_ptr<AST>($1));
            tree_head->addChild(std::shared_ptr<SystemNode>($2));
        }
    |   withDef '{' startGroup '}' {
            auto outerCond = std::shared_ptr<AST>($1);
            if ($3) {
                for (const auto &child : $3->getChildren()) {
                    auto existingCond = child->getCompilerProperty("_feature_condition");
                    if (existingCond) {
                        auto combined = std::make_shared<ExpressionNode>(
                            ExpressionNode::And, outerCond, existingCond,
                            currentFile, child->getLine(), child->getColumn());
                        child->setCompilerProperty("_feature_condition", combined);
                    } else {
                        child->setCompilerProperty("_feature_condition", outerCond);
                    }
                    tree_head->addChild(child);
                }
                delete $3;
            }
        }
    |   forceDef {
            tree_head->addChild(std::shared_ptr<DeclarationNode>($1));
        }
    |   ERROR       {
            COUT << "Unrecognized Character: " << $1 << ENDL;
            yyerror($1);
        }
    ;


// =================================
//  FEATURE TOGGLE RULES
// =================================

startGroup:
        startItem {
            auto list = new ListNode(currentFile, yyloc.first_line, yyloc.first_column);
            if ($1) {
                if ($1->getNodeType() == AST::List) {
                    for (const auto &c : $1->getChildren()) {
                        list->addChild(c);
                    }
                } else {
                    list->addChild(std::shared_ptr<AST>($1));
                }
            }
            $$ = list;
        }
    |   startGroup startItem {
            auto list = $1;
            if ($2) {
                if ($2->getNodeType() == AST::List) {
                    for (const auto &c : $2->getChildren()) {
                        list->addChild(c);
                    }
                } else {
                    list->addChild(std::shared_ptr<AST>($2));
                }
            }
            $$ = list;
        }
    ;

startItem:
        entityDef {
            $$ = $1;
        }
    |   streamDef {
            $$ = $1;
        }
    |   importDef {
            $$ = $1;
        }
    |   withDef entityDef {
            $2->setCompilerProperty("_feature_condition", std::shared_ptr<AST>($1));
            $$ = $2;
        }
    |   withDef streamDef {
            $2->setCompilerProperty("_feature_condition", std::shared_ptr<AST>($1));
            $$ = $2;
        }
    |   withDef importDef {
            $2->setCompilerProperty("_feature_condition", std::shared_ptr<AST>($1));
            $$ = $2;
        }
    |   withDef '{' startGroup '}' {
            auto outerCond = std::shared_ptr<AST>($1);
            auto list = new ListNode(currentFile, yyloc.first_line, yyloc.first_column);
            if ($3) {
                for (const auto &child : $3->getChildren()) {
                    auto existingCond = child->getCompilerProperty("_feature_condition");
                    if (existingCond) {
                        auto combined = std::make_shared<ExpressionNode>(
                            ExpressionNode::And, outerCond, existingCond,
                            currentFile, child->getLine(), child->getColumn());
                        child->setCompilerProperty("_feature_condition", combined);
                    } else {
                        child->setCompilerProperty("_feature_condition", outerCond);
                    }
                    list->addChild(child);
                }
                delete $3;
            }
            $$ = list;
        }
    |   SEMICOLON {
            $$ = nullptr;
        }
    ;

withDef:
        WITH '(' featureCondition ')' {
            $$ = $3;
        }
    ;

forceDef:
        FORCE '(' featureCondition ')' {
            auto decl = new DeclarationNode("", "_force", nullptr, currentFile, yyloc.first_line, yyloc.first_column);
            decl->setCompilerProperty("_feature_condition", std::shared_ptr<AST>($3));
            $$ = decl;
            SET_NODE_END($$);
        }
    ;

featureCondition:
        featureOrExp {
            $$ = $1;
        }
    ;

featureOrExp:
        featureAndExp {
            $$ = $1;
        }
    |   featureOrExp OR featureAndExp {
            $$ = new ExpressionNode(ExpressionNode::Or, std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
        }
    ;

featureAndExp:
        featureUnaryExp {
            $$ = $1;
        }
    |   featureAndExp AND featureUnaryExp {
            $$ = new ExpressionNode(ExpressionNode::And, std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
        }
    ;

featureUnaryExp:
        featureAtom {
            $$ = $1;
        }
    |   NOT featureUnaryExp {
            $$ = new ExpressionNode(ExpressionNode::LogicalNot, std::shared_ptr<AST>($2), currentFile, yyloc.first_line, yyloc.first_column);
        }
    ;

featureAtom:
        UVAR {
            string s($1);
            free($1);
            $$ = new EntityNode(s, nullptr, currentFile, yyloc.first_line, yyloc.first_column);
        }
    |   scopeDef UVAR {
            string s($2);
            free($2);
            $$ = new EntityNode(s, std::shared_ptr<AST>($1), currentFile, yyloc.first_line, yyloc.first_column);
        }
    |   '(' featureCondition ')' {
            $$ = $2;
        }
    ;

// =================================
//  PLATFORM DEFINITION
// =================================

systemDef:
        languagePlatform {
            SystemNode *systemNode = $1;
            $$ = systemNode;
        }
    ;

languagePlatform:
        USE UVAR %prec PREFER_SHIFT {
            string s;
            s.append($2); /* string constructor leaks otherwise! */
            $$ = new SystemNode(s, -1, -1, currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Platform: " << $2 << ENDL << " Using latest version!" << ENDL;
            free($2);
        }
    |   USE UVAR ON UVAR        {
            string s;
            s.append($2);
            string dev;
            dev.append($4);
            $$ = new SystemNode(s, -1, -1, currentFile, yyloc.first_line, yyloc.first_column, {dev});
            COUT << "Platform: " << $2 << " on " << $4 << ENDL;
            free($2);
            free($4);
        }
    |   USE UVAR VERSION REAL %prec PREFER_SHIFT {
            string s;
            s.append($2); /* string constructor leaks otherwise! */
            int major = int($4);
            int minor = int(($4 - int($4))*10);
            $$ = new SystemNode(s, major, minor, currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Platform: " << $2 << ENDL << "Version: " << $4 << " line " << yylineno << ENDL;
            free($2);
        }
    |   USE UVAR VERSION REAL ON UVAR {
            string s;
            s.append($2);
            int major = int($4);
            int minor = int(($4 - int($4))*10);
            string dev;
            dev.append($6);
            $$ = new SystemNode(s, major, minor, currentFile, yyloc.first_line, yyloc.first_column, {dev});
            COUT << "Platform: " << $2 << " on " << $6 << " Version: " << $4 << ENDL;
            free($2);
            free($6);
        }
    ;


// =================================
//  PACKAGE DEFINITION
// =================================

packageDef:
        PACKAGE UVAR %prec PREFER_SHIFT {
            string word;
            word.append($2); /* string constructor leaks otherwise! */
            $$ = new PackageNode(word, NULL, currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Package: " << $2 << ENDL;
            free($2);
        }
    |   PACKAGE scopeDef UVAR %prec PREFER_SHIFT {
            string word;
            word.append($3); /* string constructor leaks otherwise! */
            $$ = new PackageNode(word, std::shared_ptr<AST>($2), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Package: " << $3 << " in scope!" << ENDL;
            free($3);
        }
    ;


// =================================
//  IMPORT DEFINITION
// =================================

importDef:
        IMPORT UVAR %prec PREFER_SHIFT {
            string word;
            word.append($2); /* string constructor leaks otherwise! */
            $$ = new ImportNode(word, NULL, currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Importing: " << $2 << ENDL;
            free($2);
        }
    |   IMPORT scopeDef UVAR %prec PREFER_SHIFT {
            string word;
            word.append($3); /* string constructor leaks otherwise! */
            $$ = new ImportNode(word, std::shared_ptr<AST>($2), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Importing: " << $3 << " in scope!" << ENDL;
            free($3);
        }
    |   IMPORT UVAR AS UVAR {
            string word;
            word.append($2); /* string constructor leaks otherwise! */
            string alias;
            alias.append($4); /* string constructor leaks otherwise! */
            $$ = new ImportNode(word, NULL, currentFile, yyloc.first_line, yyloc.first_column, alias);
            COUT << "Importing: " << $2 << " as " << $4 << ENDL;
            free($2);
            free($4);
        }
    |   IMPORT scopeDef UVAR AS UVAR {
            string word;
            word.append($3); /* string constructor leaks otherwise! */
            string alias;
            alias.append($5); /* string constructor leaks otherwise! */
            $$ = new ImportNode(word, std::shared_ptr<AST>($2), currentFile, yyloc.first_line, yyloc.first_column, alias);
            COUT << "Importing: " << $3 << " as " << $5 << " in scope!" << ENDL;
            free($3);
            free($5);
        }
    ;

// =================================
//  Entity DEFINITION
// =================================

entityDef:

        WORD UVAR AT INT entityType               {
            string word;
            word.append($1); /* string constructor leaks otherwise! */
            string uvar;
            uvar.append($2); /* string constructor leaks otherwise! */

            DeclarationNode *decl = new DeclarationNode(uvar, word, std::shared_ptr<AST>($5), currentFile, yyloc.first_line, yyloc.first_column);
            decl->setCompilerProperty("_at", std::make_shared<ValueNode>($4, currentFile, yyloc.first_line, yyloc.first_column));
            $$ = decl;
            COUT << "Entity: " << $1 << ", Labelled: " << $2 << ENDL;
            free($1);
            free($2);
            SET_NODE_END($$);
        }
    |
        WORD UVAR AT HEX entityType               {
            /* An address, e.g. a peripheral's base: usart USART2 @ 0x40004400 { } */
            string word;
            word.append($1); /* string constructor leaks otherwise! */
            string uvar;
            uvar.append($2); /* string constructor leaks otherwise! */
            char *end;
            int64_t address = strtoll($4, &end, 16);

            DeclarationNode *decl = new DeclarationNode(uvar, word, std::shared_ptr<AST>($5), currentFile, yyloc.first_line, yyloc.first_column);
            decl->setCompilerProperty("_at", std::make_shared<ValueNode>(address, currentFile, yyloc.first_line, yyloc.first_column));
            $$ = decl;
            free($1);
            free($2);
            free($4);
            SET_NODE_END($$);
        }
    |
        WORD UVAR AT UVAR entityType               {
            string word;
            word.append($1); /* string constructor leaks otherwise! */
            string uvar;
            uvar.append($2); /* string constructor leaks otherwise! */
            string uvar2;
            uvar2.append($4); /* string constructor leaks otherwise! */

            DeclarationNode *decl = new DeclarationNode(uvar, word, std::shared_ptr<AST>($5), currentFile, yyloc.first_line, yyloc.first_column);
            decl->setCompilerProperty("_at", std::make_shared<ValueNode>(uvar2, currentFile, yyloc.first_line, yyloc.first_column));
            $$ = decl;
            COUT << "Entity: " << $1 << ", Labelled: " << $2 << ENDL;
            free($1);
            free($2);
            free($4);
            SET_NODE_END($$);
        }
    |
        WORD UVAR AT WORD entityType               {
            string word;
            word.append($1); /* string constructor leaks otherwise! */
            string uvar;
            uvar.append($2); /* string constructor leaks otherwise! */
            string word2;
            word2.append($4); /* string constructor leaks otherwise! */

            DeclarationNode *decl = new DeclarationNode(uvar, word, std::shared_ptr<AST>($5), currentFile, yyloc.first_line, yyloc.first_column);
            decl->setCompilerProperty("_at", std::make_shared<ValueNode>(word2, currentFile, yyloc.first_line, yyloc.first_column));
            $$ = decl;
            COUT << "Entity: " << $1 << ", Labelled: " << $2 << ENDL;
            free($1);
            free($2);
            free($4);
            SET_NODE_END($$);
        }
    |   WORD UVAR entityType                    {
            string word($1);
            string uvar($2);
            free($1);
            free($2);
            $$ = desugarCallable(word, uvar, nullptr, nullptr, nullptr, std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
        }
    |   WORD UVAR %prec PREFER_SHIFT            {
            string word($1);
            string uvar($2);
            free($1);
            free($2);
            $$ = desugarCallable(word, uvar, nullptr, nullptr, nullptr, nullptr, currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
        }
        // Test
    |   WORD UVAR '[' ']' entityType    {
            string name;
            name.append($2); /* string constructor leaks otherwise! */
            std::shared_ptr<ListNode> list = std::make_shared<ListNode>(currentFile, yyloc.first_line, yyloc.first_column);
            std::shared_ptr<ArrayNode> array = std::make_shared<ArrayNode>(name, list, currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Unsized Array name: " << name << ENDL;
            string type;
            type.append($1); /* string constructor leaks otherwise! */
            $$ = new DeclarationNode(array, type, std::shared_ptr<AST>($5), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Unsized Array Declaration: " << $1 << ", Labelled: " << $2 << ENDL;
            free($2);
            free($1);
            SET_NODE_END($$);
         }
    |   WORD UVAR '[' indexExp ']' entityType    {
            string name;
            name.append($2); /* string constructor leaks otherwise! */
            std::shared_ptr<ListNode> list = std::make_shared<ListNode>(std::shared_ptr<AST>($4), currentFile, yyloc.first_line, yyloc.first_column);
            std::shared_ptr<ArrayNode> array = std::make_shared<ArrayNode>(name, list, currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Array name: " << name << ENDL;
            string type;
            type.append($1); /* string constructor leaks otherwise! */
            $$ = new DeclarationNode(array, type, std::shared_ptr<AST>($6), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Array Declaration: " << $1 << ", Labelled: " << $2 << ENDL;
            free($2);
            free($1);
            SET_NODE_END($$);
         }
    |   WORD UVAR '[' indexExp COMMA ']' entityType    {
            string name;
            name.append($2); /* string constructor leaks otherwise! */
            std::shared_ptr<ListNode> list = std::make_shared<ListNode>(std::shared_ptr<AST>($4), currentFile, yyloc.first_line, yyloc.first_column);
            std::shared_ptr<ArrayNode> array = std::make_shared<ArrayNode>(name, list, currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Array name: " << name << ENDL;
            string type;
            type.append($1); /* string constructor leaks otherwise! */
            $$ = new DeclarationNode(array, type, std::shared_ptr<AST>($7), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Array Declaration: " << $1 << ", Labelled: " << $2 << ENDL;
            free($2);
            free($1);
             SET_NODE_END($$);
         }
    |   WORD UVAR '[' UVAR IN generatorRange ']' entityType {
            string word($1);
            free($1);
            string name($2);
            free($2);
            string varName($4);
            free($4);
            auto decl = desugarCallable(word, name, nullptr, nullptr, nullptr,
                                        std::shared_ptr<AST>($8),
                                        currentFile, yyloc.first_line, yyloc.first_column);
            decl->setCompilerProperty("_isGenerator", std::make_shared<ValueNode>(true, currentFile, yyloc.first_line, yyloc.first_column));
            decl->setCompilerProperty("_generatorVar", std::make_shared<ValueNode>(varName, currentFile, yyloc.first_line, yyloc.first_column));
            decl->setCompilerProperty("_generatorRange", std::shared_ptr<AST>($6));
            $$ = decl;
            COUT << "Generator Entity: " << word << " " << name << "[" << varName << " in ...]" << ENDL;
            SET_NODE_END($$);
        }
    |   anonymousDeclDef     {
        COUT << "Resolving anonymous declaration ... " << ENDL;
        COUT << "Streaming ... " << ENDL;
    }
    |   callableDef {
        $$ = $1;
    }
    ;

entityType:
        '{' '}'             {
            $$ = NULL;
            COUT << "Default values assigned!" << ENDL;
        }
    |   '{' properties '}'  {
            $$ = $2;
        }
    ;

// =================================
//  CALLABLE DEFINITION & DESUGARING
// =================================

callableDef:
    // With input stream (inputPortGroup >> UVAR):
        WORD inputPortGroup STREAM UVAR '(' propertyPortListOpt ')' STREAM portGroup entityType {
            string type($1); free($1);
            string name($4); free($4);
            $$ = desugarCallable(type, name, std::shared_ptr<AST>($2), std::shared_ptr<AST>($6), std::shared_ptr<AST>($9), std::shared_ptr<AST>($10), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
        }
    |   WORD inputPortGroup STREAM UVAR '(' propertyPortListOpt ')' entityType {
            string type($1); free($1);
            string name($4); free($4);
            $$ = desugarCallable(type, name, std::shared_ptr<AST>($2), std::shared_ptr<AST>($6), nullptr, std::shared_ptr<AST>($8), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
        }
    |   WORD inputPortGroup STREAM UVAR STREAM portGroup entityType {
            string type($1); free($1);
            string name($4); free($4);
            $$ = desugarCallable(type, name, std::shared_ptr<AST>($2), nullptr, std::shared_ptr<AST>($6), std::shared_ptr<AST>($7), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
        }
    |   WORD inputPortGroup STREAM UVAR entityType {
            string type($1); free($1);
            string name($4); free($4);
            $$ = desugarCallable(type, name, std::shared_ptr<AST>($2), nullptr, nullptr, std::shared_ptr<AST>($5), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
        }

    // Without input stream (UVAR followed by '('):
    |   WORD UVAR '(' propertyPortListOpt ')' STREAM portGroup entityType {
            string type($1); free($1);
            string name($2); free($2);
            $$ = desugarCallable(type, name, nullptr, std::shared_ptr<AST>($4), std::shared_ptr<AST>($7), std::shared_ptr<AST>($8), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
        }
    |   WORD UVAR '(' propertyPortListOpt ')' entityType {
            string type($1); free($1);
            string name($2); free($2);
            $$ = desugarCallable(type, name, nullptr, std::shared_ptr<AST>($4), nullptr, std::shared_ptr<AST>($6), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
        }
    ;

inputPortGroup:
        inputPortItem {
            ListNode *list = new ListNode(currentFile, yyloc.first_line, yyloc.first_column);
            list->addChild(std::shared_ptr<AST>($1));
            $$ = list;
        }
    |   '[' portItemList ']' {
            $$ = $2;
        }
    |   '[' portItemList COMMA ']' {
            $$ = $2;
        }
    ;

inputPortItem:
        withDef inputPortItem {
            $2->setCompilerProperty("_feature_condition", std::shared_ptr<AST>($1));
            $$ = $2;
        }
    |   UVAR {
            string name($1);
            free($1);
            auto defaultVal = std::make_shared<ValueNode>(0.0, currentFile, yyloc.first_line, yyloc.first_column);
            auto defaultProp = std::make_shared<PropertyNode>("default", defaultVal, currentFile, yyloc.first_line, yyloc.first_column);
            auto propsList = std::make_shared<AST>();
            propsList->addChild(defaultProp);
            $$ = new DeclarationNode(name, "signal", propsList, currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
        }
    |   UVAR '[' ']' {
            string name($1);
            free($1);
            auto defaultVal = std::make_shared<ValueNode>(0.0, currentFile, yyloc.first_line, yyloc.first_column);
            auto defaultProp = std::make_shared<PropertyNode>("default", defaultVal, currentFile, yyloc.first_line, yyloc.first_column);
            auto propsList = std::make_shared<AST>();
            propsList->addChild(defaultProp);
            auto emptyList = std::make_shared<ListNode>(currentFile, yyloc.first_line, yyloc.first_column);
            auto arr = std::make_shared<ArrayNode>(name, emptyList, currentFile, yyloc.first_line, yyloc.first_column);
            auto decl = new DeclarationNode(arr, "signal", propsList, currentFile, yyloc.first_line, yyloc.first_column);
            decl->setCompilerProperty("_autoPortSize", std::make_shared<ValueNode>(true, currentFile, yyloc.first_line, yyloc.first_column));
            $$ = decl;
            SET_NODE_END($$);
        }
    |   UVAR '[' indexExp ']' {
            string name($1);
            free($1);
            auto defaultVal = std::make_shared<ValueNode>(0.0, currentFile, yyloc.first_line, yyloc.first_column);
            auto defaultProp = std::make_shared<PropertyNode>("default", defaultVal, currentFile, yyloc.first_line, yyloc.first_column);
            auto propsList = std::make_shared<AST>();
            propsList->addChild(defaultProp);
            auto idxList = std::make_shared<ListNode>(std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            auto arr = std::make_shared<ArrayNode>(name, idxList, currentFile, yyloc.first_line, yyloc.first_column);
            $$ = new DeclarationNode(arr, "signal", propsList, currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
        }
    ;

portGroup:
        portItem {
            ListNode *list = new ListNode(currentFile, yyloc.first_line, yyloc.first_column);
            list->addChild(std::shared_ptr<AST>($1));
            $$ = list;
        }
    |   '[' portItemList ']' {
            $$ = $2;
        }
    |   '[' portItemList COMMA ']' {
            $$ = $2;
        }
    ;

portItemList:
        portItemList COMMA portItem {
            ListNode *list = $1;
            list->addChild(std::shared_ptr<AST>($3));
            $$ = list;
        }
    |   portItem {
            ListNode *list = new ListNode(currentFile, yyloc.first_line, yyloc.first_column);
            list->addChild(std::shared_ptr<AST>($1));
            $$ = list;
        }
    ;

portItem:
        withDef portItem {
            $2->setCompilerProperty("_feature_condition", std::shared_ptr<AST>($1));
            $$ = $2;
        }
    |   UVAR {
            string name($1);
            free($1);
            auto defaultVal = std::make_shared<ValueNode>(0.0, currentFile, yyloc.first_line, yyloc.first_column);
            auto defaultProp = std::make_shared<PropertyNode>("default", defaultVal, currentFile, yyloc.first_line, yyloc.first_column);
            auto propsList = std::make_shared<AST>();
            propsList->addChild(defaultProp);
            $$ = new DeclarationNode(name, "signal", propsList, currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
        }
    |   UVAR '[' ']' {
            string name($1);
            free($1);
            auto defaultVal = std::make_shared<ValueNode>(0.0, currentFile, yyloc.first_line, yyloc.first_column);
            auto defaultProp = std::make_shared<PropertyNode>("default", defaultVal, currentFile, yyloc.first_line, yyloc.first_column);
            auto propsList = std::make_shared<AST>();
            propsList->addChild(defaultProp);
            auto emptyList = std::make_shared<ListNode>(currentFile, yyloc.first_line, yyloc.first_column);
            auto arr = std::make_shared<ArrayNode>(name, emptyList, currentFile, yyloc.first_line, yyloc.first_column);
            auto decl = new DeclarationNode(arr, "signal", propsList, currentFile, yyloc.first_line, yyloc.first_column);
            decl->setCompilerProperty("_autoPortSize", std::make_shared<ValueNode>(true, currentFile, yyloc.first_line, yyloc.first_column));
            $$ = decl;
            SET_NODE_END($$);
        }
    |   UVAR '[' indexExp ']' {
            string name($1);
            free($1);
            auto defaultVal = std::make_shared<ValueNode>(0.0, currentFile, yyloc.first_line, yyloc.first_column);
            auto defaultProp = std::make_shared<PropertyNode>("default", defaultVal, currentFile, yyloc.first_line, yyloc.first_column);
            auto propsList = std::make_shared<AST>();
            propsList->addChild(defaultProp);
            auto idxList = std::make_shared<ListNode>(std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            auto arr = std::make_shared<ArrayNode>(name, idxList, currentFile, yyloc.first_line, yyloc.first_column);
            $$ = new DeclarationNode(arr, "signal", propsList, currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
        }
    |   WORD UVAR entityType {
            string kind($1);
            string name($2);
            free($1);
            free($2);
            $$ = new DeclarationNode(name, kind, std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
        }
    |   WORD UVAR '[' ']' entityType {
            string kind($1);
            string name($2);
            free($1);
            free($2);
            auto emptyList = std::make_shared<ListNode>(currentFile, yyloc.first_line, yyloc.first_column);
            auto arr = std::make_shared<ArrayNode>(name, emptyList, currentFile, yyloc.first_line, yyloc.first_column);
            auto decl = new DeclarationNode(arr, kind, std::shared_ptr<AST>($5), currentFile, yyloc.first_line, yyloc.first_column);
            decl->setCompilerProperty("_autoPortSize", std::make_shared<ValueNode>(true, currentFile, yyloc.first_line, yyloc.first_column));
            $$ = decl;
            SET_NODE_END($$);
        }
    |   WORD UVAR '[' indexExp ']' entityType {
            string kind($1);
            string name($2);
            free($1);
            free($2);
            auto idxList = std::make_shared<ListNode>(std::shared_ptr<AST>($4), currentFile, yyloc.first_line, yyloc.first_column);
            auto arr = std::make_shared<ArrayNode>(name, idxList, currentFile, yyloc.first_line, yyloc.first_column);
            $$ = new DeclarationNode(arr, kind, std::shared_ptr<AST>($6), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
        }
    ;

propertyPort:
        WORD COLON propertyPortValue {
            string s($1);
            free($1);
            $$ = new PropertyNode(s, std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
        }
    ;

propertyPortValue:
        portItem {
            $$ = $1;
        }
    |   INT {
            $$ = new ValueNode($1, currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
        }
    |   REAL {
            $$ = new ValueNode($1, currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
        }
    |   STRING {
            $$ = makeStringLiteral($1, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
        }
    |   NUMLIT {
            $$ = makeSuffixedLiteral($1, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
        }
    |   '-' INT %prec UMINUS {
            $$ = new ValueNode(-$2, currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
        }
    |   '-' REAL %prec UMINUS {
            $$ = new ValueNode(-$2, currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
        }
    |   '-' NUMLIT %prec UMINUS {
            ValueNode *value = makeSuffixedLiteral($2, yyloc.first_line, yyloc.first_column);
            $$ = negateLiteral(value, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
        }
    ;

propertyPortList:
        propertyPortList COMMA propertyPort {
            ListNode *list = $1;
            list->addChild(std::shared_ptr<AST>($3));
            $$ = list;
        }
    |   propertyPort {
            ListNode *list = new ListNode(currentFile, yyloc.first_line, yyloc.first_column);
            list->addChild(std::shared_ptr<AST>($1));
            $$ = list;
        }
    ;

propertyPortListOpt:
        /* epsilon */ {
            $$ = new ListNode(currentFile, yyloc.first_line, yyloc.first_column);
        }
    |   propertyPortList {
            $$ = $1;
        }
    |   propertyPortList COMMA {
            $$ = $1;
        }
    ;

// =================================
//  STREAM DEFINITION
// =================================

streamDef:
        AT NONE valueExp STREAM streamExp SEMICOLON         {
            currentAt.clear();
            $$ = new StreamNode(std::shared_ptr<AST>($3), std::shared_ptr<AST>($5), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Stream Resolved!" << ENDL;
            SET_NODE_END($$);
        }
    |   AT NONE valueListExp STREAM streamExp SEMICOLON     {
            currentAt.clear();
            $$ = new StreamNode(std::shared_ptr<AST>($3), std::shared_ptr<AST>($5), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Stream Resolved!" << ENDL;
            SET_NODE_END($$);
        }
    |   AT NONE streamListDef STREAM streamExp SEMICOLON    {
            currentAt.clear();
            $$ = new StreamNode(std::shared_ptr<AST>($3), std::shared_ptr<AST>($5), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Stream Resolved!" << ENDL;
            SET_NODE_END($$);
        } 
    |   AT UVAR valueExp STREAM streamExp SEMICOLON         {
            currentAt = $2;
            
            string uvar;
            uvar.append($2); /* string constructor leaks otherwise! */
            $$ = new StreamNode(std::shared_ptr<AST>($3), std::shared_ptr<AST>($5), currentFile, yyloc.first_line, yyloc.first_column);
            if (currentAt.size() > 0) {
              $$->setCompilerProperty("_at", std::make_shared<ValueNode>(currentAt, currentFile, yyloc.first_line, yyloc.first_column));
            }
            COUT << "Stream Resolved!" << ENDL;
            SET_NODE_END($$);
        }
    |   AT UVAR valueListExp STREAM streamExp SEMICOLON     {
            currentAt = $2;
            $$ = new StreamNode(std::shared_ptr<AST>($3), std::shared_ptr<AST>($5), currentFile, yyloc.first_line, yyloc.first_column);
            if (currentAt.size() > 0) {
              $$->setCompilerProperty("_at", std::make_shared<ValueNode>(currentAt, currentFile, yyloc.first_line, yyloc.first_column));
            }
            COUT << "Stream Resolved!" << ENDL;
            SET_NODE_END($$);
        }
    |   AT UVAR streamListDef STREAM streamExp SEMICOLON    {
            currentAt = $2;
            $$ = new StreamNode(std::shared_ptr<AST>($3), std::shared_ptr<AST>($5), currentFile, yyloc.first_line, yyloc.first_column);
            if (currentAt.size() > 0) {
              $$->setCompilerProperty("_at", std::make_shared<ValueNode>(currentAt, currentFile, yyloc.first_line, yyloc.first_column));
            }
            COUT << "Stream Resolved!" << ENDL;
            SET_NODE_END($$);
        }
    |   valueExp STREAM streamExp SEMICOLON         {
            $$ = new StreamNode(std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            if (currentAt.size() > 0) {
              $$->setCompilerProperty("_at", std::make_shared<ValueNode>(currentAt, currentFile, yyloc.first_line, yyloc.first_column));
            }
            COUT << "Stream Resolved!" << ENDL;
            SET_NODE_END($$);
        }
    |   valueListExp STREAM streamExp SEMICOLON     {
            $$ = new StreamNode(std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            if (currentAt.size() > 0) {
              $$->setCompilerProperty("_at", std::make_shared<ValueNode>(currentAt, currentFile, yyloc.first_line, yyloc.first_column));
            }
            COUT << "Stream Resolved!" << ENDL;
            SET_NODE_END($$);
        }
    |   streamListDef STREAM streamExp SEMICOLON    {
            $$ = new StreamNode(std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            if (currentAt.size() > 0) {
              $$->setCompilerProperty("_at", std::make_shared<ValueNode>(currentAt, currentFile, yyloc.first_line, yyloc.first_column));
            }
            COUT << "Stream Resolved!" << ENDL;
            SET_NODE_END($$);
        }
    |   functionDef SEMICOLON {
            $$ = new StreamNode(std::shared_ptr<AST>($1), nullptr, currentFile, yyloc.first_line, yyloc.first_column);
            if (currentAt.size() > 0) {
              $$->setCompilerProperty("_at", std::make_shared<ValueNode>(currentAt, currentFile, yyloc.first_line, yyloc.first_column));
            }
            SET_NODE_END($$);
        }
    |   AT NONE functionDef SEMICOLON {
            currentAt.clear();
            $$ = new StreamNode(std::shared_ptr<AST>($3), nullptr, currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
        }
    |   AT UVAR functionDef SEMICOLON {
            currentAt = $2;
            $$ = new StreamNode(std::shared_ptr<AST>($3), nullptr, currentFile, yyloc.first_line, yyloc.first_column);
            if (currentAt.size() > 0) {
              $$->setCompilerProperty("_at", std::make_shared<ValueNode>(currentAt, currentFile, yyloc.first_line, yyloc.first_column));
            }
            free($2);
            SET_NODE_END($$);
        }
    ;

// =================================
//  SCOPE DEFINITION
// =================================

scopeDef:
        scopeDef scope  {
            AST *scope = $1;
            scope->addChild(std::shared_ptr<AST>($2));
            $$ = scope;
        }
    |   COLONCOLON      {
            AST *temp = new AST();
            temp->setRootQualified(true);
            $$ = temp;
        }
    |   scope           {
            AST *temp = new AST();
            temp->addChild(std::shared_ptr<AST>($1));
            $$ = temp;
        }
    ;

scope:
        UVAR COLONCOLON {
            string s;
            s.append($1); /* string constructor leaks otherwise! */
            $$ = new ScopeNode(s, currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Scope: " << $1 << ENDL;
            free($1);
        }
    ;

// =================================
//  ARRAY DEFINITION
// =================================

bundleDef:
        UVAR '[' indexList ']'          {
            string s;
            s.append($1); /* string constructor leaks otherwise! */
            $$ = new ArrayNode(s, std::shared_ptr<ListNode>($3), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Array name: " << $1 << ENDL;
            free($1);
        }
    |   UVAR '[' indexList COMMA ']'    {
            string s;
            s.append($1); /* string constructor leaks otherwise! */
            $$ = new ArrayNode(s, std::shared_ptr<ListNode>($3), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Array name: " << $1 << ENDL;
            free($1);
        }
    |   UVAR '[' ']' %prec PREFER_SHIFT {
            string s;
            s.append($1); /* string constructor leaks otherwise! */
            auto emptyList = std::make_shared<ListNode>(currentFile, yyloc.first_line, yyloc.first_column);
            $$ = new ArrayNode(s, emptyList, currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Unsized Array name: " << $1 << ENDL;
            free($1);
        }
    |   scopeDef UVAR '[' indexList ']' {
            string s;
            s.append($2); /* string constructor leaks otherwise! */
            $$ = new ArrayNode(s, std::shared_ptr<AST>($1), std::shared_ptr<ListNode>($4), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Array name: " << $2 << " in scope!" << ENDL;
            COUT << "Streaming ... " << ENDL;
            free($2);
        }
    |   scopeDef UVAR '[' indexList COMMA ']' {
            string s;
            s.append($2); /* string constructor leaks otherwise! */
            $$ = new ArrayNode(s, std::shared_ptr<AST>($1), std::shared_ptr<ListNode>($4), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Array name: " << $2 << " in scope!" << ENDL;
            COUT << "Streaming ... " << ENDL;
            free($2);
        }
    |   scopeDef UVAR '[' ']' %prec PREFER_SHIFT {
            string s;
            s.append($2); /* string constructor leaks otherwise! */
            auto emptyList = std::make_shared<ListNode>(currentFile, yyloc.first_line, yyloc.first_column);
            $$ = new ArrayNode(s, std::shared_ptr<AST>($1), emptyList, currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Unsized Array name: " << $2 << " in scope!" << ENDL;
            free($2);
        }
    ;

// =================================
//  FUNCTION DEFINITION
// =================================

atDef:
       AT WORD                              {
            string s;
            s.append($2); /* string constructor leaks otherwise! */
            $$ = new ValueNode(s, currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "At Def: " << $2<< ENDL;
            free($2);
       }
   |   AT UVAR                              {
            string s;
            s.append($2); /* string constructor leaks otherwise! */
            $$ = new ValueNode(s, currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "At Def: " << $2<< ENDL;
            free($2);
       }
   |   AT INT                               {
            $$ = new ValueNode($2, currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "At Def: " << $2<< ENDL;
       }
       ;

functionDef:
        UVAR '(' ')'                        {
            string s;
            s.append($1); /* string constructor leaks otherwise! */
            $$ = new FunctionNode(s, NULL, currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "User function: " << $1 << ENDL;
            free($1);
        }
    |   bundleDef '(' ')'                   {
            ArrayNode *bundle = $1;
            string s = bundle->getName();
            $$ = new FunctionNode(s, NULL, currentFile, yyloc.first_line, yyloc.first_column);
            std::shared_ptr<ArrayNode> array(bundle);
            $$->setCompilerProperty("_bundleIndices", array);
            SET_NODE_END($$);
            COUT << "Indexed User function: " << s << ENDL;
        }
    |   bundleDef '(' properties ')'        {
            ArrayNode *bundle = $1;
            string s = bundle->getName();
            $$ = new FunctionNode(s, std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            std::shared_ptr<ArrayNode> array(bundle);
            $$->setCompilerProperty("_bundleIndices", array);
            SET_NODE_END($$);
            COUT << "Indexed User function: " << s << ENDL;
        }
    |   UVAR '[' ']' '(' ')'                {
            string s;
            s.append($1);
            $$ = new FunctionNode(s, NULL, currentFile, yyloc.first_line, yyloc.first_column);
            $$->setCompilerProperty("_multiInstance", std::make_shared<ValueNode>(true, currentFile, yyloc.first_line, yyloc.first_column));
            SET_NODE_END($$);
            COUT << "Multi-instance User function: " << $1 << ENDL;
            free($1);
        }
    |   UVAR atDef '(' ')'                  {
            string s;
            s.append($1); /* string constructor leaks otherwise! */
            $$ = new FunctionNode(s, NULL, currentFile, yyloc.first_line, yyloc.first_column);
            $$->setCompilerProperty("_at", std::shared_ptr<AST>($2));
            SET_NODE_END($$);
            COUT << "User function: " << $1 << ENDL;
            free($1);
        }
    |   UVAR '[' ']' atDef '(' ')'          {
            string s;
            s.append($1);
            $$ = new FunctionNode(s, NULL, currentFile, yyloc.first_line, yyloc.first_column);
            $$->setCompilerProperty("_multiInstance", std::make_shared<ValueNode>(true, currentFile, yyloc.first_line, yyloc.first_column));
            $$->setCompilerProperty("_at", std::shared_ptr<AST>($4));
            SET_NODE_END($$);
            COUT << "Multi-instance User function: " << $1 << ENDL;
            free($1);
        }
    |   scopeDef UVAR '(' ')'               {
            string s;
            s.append($2);
            $$ = new FunctionNode(s, std::shared_ptr<AST>($1), NULL, currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "User function: " << $2 << " in scope!" << ENDL;
            free($2);
        }
    |   scopeDef UVAR '[' ']' '(' ')'       {
            string s;
            s.append($2);
            $$ = new FunctionNode(s, std::shared_ptr<AST>($1), NULL, currentFile, yyloc.first_line, yyloc.first_column);
            $$->setCompilerProperty("_multiInstance", std::make_shared<ValueNode>(true, currentFile, yyloc.first_line, yyloc.first_column));
            SET_NODE_END($$);
            COUT << "Multi-instance User function: " << $2 << " in scope!" << ENDL;
            free($2);
        }
    |   scopeDef UVAR atDef '(' ')'         {
            string s;
            s.append($2);
            $$ = new FunctionNode(s, std::shared_ptr<AST>($1), NULL, currentFile, yyloc.first_line, yyloc.first_column);
            $$->setCompilerProperty("_at", std::shared_ptr<AST>($3));
            SET_NODE_END($$);
            COUT << "User function: " << $2 << " in scope!" << ENDL;
            free($2);
        }
    |   scopeDef UVAR '[' ']' atDef '(' ')' {
            string s;
            s.append($2);
            $$ = new FunctionNode(s, std::shared_ptr<AST>($1), NULL, currentFile, yyloc.first_line, yyloc.first_column);
            $$->setCompilerProperty("_multiInstance", std::make_shared<ValueNode>(true, currentFile, yyloc.first_line, yyloc.first_column));
            $$->setCompilerProperty("_at", std::shared_ptr<AST>($5));
            SET_NODE_END($$);
            COUT << "Multi-instance User function: " << $2 << " in scope!" << ENDL;
            free($2);
        }
    |   UVAR '(' properties ')'             {
            string s;
            s.append($1); /* string constructor leaks otherwise! */
            $$ = new FunctionNode(s, std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Properties () ..." << ENDL;
            COUT << "User function: " << $1 << ENDL;
            free($1);
        }
    |   UVAR '[' ']' '(' properties ')'     {
            string s;
            s.append($1);
            $$ = new FunctionNode(s, std::shared_ptr<AST>($5), currentFile, yyloc.first_line, yyloc.first_column);
            $$->setCompilerProperty("_multiInstance", std::make_shared<ValueNode>(true, currentFile, yyloc.first_line, yyloc.first_column));
            SET_NODE_END($$);
            COUT << "Properties () ..." << ENDL;
            COUT << "Multi-instance User function: " << $1 << ENDL;
            free($1);
        }
    |   UVAR atDef  '(' properties ')'      {
            string s;
            s.append($1); /* string constructor leaks otherwise! */
            $$ = new FunctionNode(s, std::shared_ptr<AST>($4), currentFile, yyloc.first_line, yyloc.first_column);
            $$->setCompilerProperty("_at", std::shared_ptr<AST>($2));
            SET_NODE_END($$);
            COUT << "Properties () ..." << ENDL;
            COUT << "User function: " << $1 << ENDL;
            free($1);
        }
    |   UVAR '[' ']' atDef  '(' properties ')' {
            string s;
            s.append($1);
            $$ = new FunctionNode(s, std::shared_ptr<AST>($6), currentFile, yyloc.first_line, yyloc.first_column);
            $$->setCompilerProperty("_multiInstance", std::make_shared<ValueNode>(true, currentFile, yyloc.first_line, yyloc.first_column));
            $$->setCompilerProperty("_at", std::shared_ptr<AST>($4));
            SET_NODE_END($$);
            COUT << "Properties () ..." << ENDL;
            COUT << "Multi-instance User function: " << $1 << ENDL;
            free($1);
        }
    |   scopeDef UVAR '(' properties ')'               {
            string s;
            s.append($2);
            $$ = new FunctionNode(s, std::shared_ptr<AST>($1), std::shared_ptr<AST>($4), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Properties () ..." << ENDL;
            COUT << "User function: " << $2 << " in scope!" << ENDL;
            free($2);
        }
    |   scopeDef UVAR '[' ']' '(' properties ')'       {
            string s;
            s.append($2);
            $$ = new FunctionNode(s, std::shared_ptr<AST>($1), std::shared_ptr<AST>($6), currentFile, yyloc.first_line, yyloc.first_column);
            $$->setCompilerProperty("_multiInstance", std::make_shared<ValueNode>(true, currentFile, yyloc.first_line, yyloc.first_column));
            SET_NODE_END($$);
            COUT << "Properties () ..." << ENDL;
            COUT << "Multi-instance User function: " << $2 << " in scope!" << ENDL;
            free($2);
        }
    |   scopeDef UVAR atDef  '(' properties ')'        {
            string s;
            s.append($2);
            $$ = new FunctionNode(s, std::shared_ptr<AST>($1), std::shared_ptr<AST>($5), currentFile, yyloc.first_line, yyloc.first_column);
            $$->setCompilerProperty("_at", std::shared_ptr<AST>($3));
            SET_NODE_END($$);
            COUT << "Properties () ..." << ENDL;
            COUT << "User function: " << $2 << " in scope!" << ENDL;
            free($2);
        }
    |   scopeDef UVAR '[' ']' atDef  '(' properties ')' {
            string s;
            s.append($2);
            $$ = new FunctionNode(s, std::shared_ptr<AST>($1), std::shared_ptr<AST>($7), currentFile, yyloc.first_line, yyloc.first_column);
            $$->setCompilerProperty("_multiInstance", std::make_shared<ValueNode>(true, currentFile, yyloc.first_line, yyloc.first_column));
            $$->setCompilerProperty("_at", std::shared_ptr<AST>($5));
            SET_NODE_END($$);
            COUT << "Properties () ..." << ENDL;
            COUT << "Multi-instance User function: " << $2 << " in scope!" << ENDL;
            free($2);
        }
    ;

// =================================
//  ANONYMOUS DECLARATION DEFINITION
// =================================
anonymousDeclDef:
        WORD '[' ']' entityType            {
            string word;
            word.append($1); /* string constructor leaks otherwise! */
            string uvar = "___Anonymous___" + std::to_string(anonymous_counter++);
            std::shared_ptr<ListNode> list = std::make_shared<ListNode>(currentFile, yyloc.first_line, yyloc.first_column);
            std::shared_ptr<ArrayNode> array = std::make_shared<ArrayNode>(uvar, list, currentFile, yyloc.first_line, yyloc.first_column);
            auto decl = new DeclarationNode(array, word, std::shared_ptr<AST>($4), currentFile, yyloc.first_line, yyloc.first_column);
            decl->setCompilerProperty("anonymous", std::make_shared<ValueNode>(true, __FILE__, __LINE__));
            $$ = decl;
            COUT << "Unsized Anonymous Array Entity: " << $1 << ", Labelled: " << uvar << ENDL;
            free($1);
            SET_NODE_END($$);
        }
    |   WORD entityType                    {
            string word($1);
            free($1);
            string uvar = "___Anonymous___" + std::to_string(anonymous_counter++);

            auto decl = desugarCallable(word, uvar, nullptr, nullptr, nullptr,
                                        std::shared_ptr<AST>($2),
                                        currentFile, yyloc.first_line, yyloc.first_column);
            decl->setCompilerProperty("anonymous", std::make_shared<ValueNode>(true, currentFile, yyloc.first_line, yyloc.first_column));
            $$ = decl;
            COUT << "Entity: " << word << ", Labelled: " << uvar << ENDL;
            SET_NODE_END($$);
        }
    |   WORD '[' UVAR IN generatorRange ']' entityType {
            string word($1);
            free($1);
            string varName($3);
            free($3);
            string uvar = "___Anonymous___" + std::to_string(anonymous_counter++);
            auto decl = desugarCallable(word, uvar, nullptr, nullptr, nullptr,
                                        std::shared_ptr<AST>($7),
                                        currentFile, yyloc.first_line, yyloc.first_column);
            decl->setCompilerProperty("anonymous", std::make_shared<ValueNode>(true, currentFile, yyloc.first_line, yyloc.first_column));
            decl->setCompilerProperty("_isGenerator", std::make_shared<ValueNode>(true, currentFile, yyloc.first_line, yyloc.first_column));
            decl->setCompilerProperty("_generatorVar", std::make_shared<ValueNode>(varName, currentFile, yyloc.first_line, yyloc.first_column));
            decl->setCompilerProperty("_generatorRange", std::shared_ptr<AST>($5));
            $$ = decl;
            COUT << "Anonymous Generator Entity: " << word << "[" << varName << " in ...], Labelled: " << uvar << ENDL;
            SET_NODE_END($$);
        }
    ;

// =================================
//  PROPERTIES DEFINITION
// =================================

properties:
        properties property SEMICOLON   {
            AST *props = $1;
            props->addChild(std::shared_ptr<AST>($2));
            $$ = props;
            COUT << "Ignoring semicolon!" << ENDL;
        }
    |   properties property             {
            AST *props = $1;
            props->addChild(std::shared_ptr<AST>($2));
            $$ = props;
        }
    |   property SEMICOLON              {
            AST *temp = new AST();
            temp->addChild(std::shared_ptr<AST>($1));
            $$ = temp;
            COUT << "Ignoring semicolon!" << ENDL;
        }
    |   property                        {
            AST *temp = new AST();
            temp->addChild(std::shared_ptr<AST>($1));
            $$ = temp;
        }
    |   streamDef                        {
            AST *temp = new AST();
            temp->addChild(std::shared_ptr<AST>($1));
            $$ = temp;
            currentAt.clear();
        }
    |   properties withDef streamDef {
            $3->setCompilerProperty("_feature_condition", std::shared_ptr<AST>($2));
            AST *props = $1;
            props->addChild(std::shared_ptr<AST>($3));
            $$ = props;
        }
    |   withDef streamDef {
            $2->setCompilerProperty("_feature_condition", std::shared_ptr<AST>($1));
            AST *temp = new AST();
            temp->addChild(std::shared_ptr<AST>($2));
            $$ = temp;
        }
    ;

property:
        WORD COLON propertyType {
            string s;
            s.append($1); /* string constructor leaks otherwise! */
            $$ = new PropertyNode(s, std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Property: " << $1 << ENDL << "New property ... " << ENDL;
            free($1);
            currentAt.clear();
            SET_NODE_END($$);
        }
    |   WORD COLON STREAMRATE   {
            string s;
            s.append($1); /* string constructor leaks otherwise! */
            PropertyNode * node = new PropertyNode(s, std::make_shared<ValueNode>((string) "streamRate", __FILE__, __LINE__), currentFile, yyloc.first_line, yyloc.first_column);
            $$ = node;
            COUT << "Property: " << $1 << ENDL << "New property ... " << ENDL;
            free($1);
            SET_NODE_END($$);
        }
    ;

propertyType:
        NONE                {
            $$ = new ValueNode(currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Keyword: none" << ENDL;
        }
    |   valueExp            {
            $$ = $1;
            COUT << "Value expression as property value!" << ENDL;
        }
    |   entityType           {
            $$ = new DeclarationNode("", "" , std::shared_ptr<AST>($1), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Entity as property value!" << ENDL;
            SET_NODE_END($$);
        }
    |   listDef             {
            $$ = $1;
        }
    |   valueListExp        {
            $$ = $1;
            COUT << "List expression as property value!" << ENDL;
        }
    |   streamDef           {
            $$ = $1;
            COUT << "Stream as property value!" << ENDL;
        }
    |   entityDef           {
          $$ = $1;
          COUT << "Declaration as property value!" << ENDL;
        }
    |   conditionalPropertyList %prec PREFER_SHIFT {
            $$ = $1;
        }
    ;

conditionalPropertyList:
        withDef propertyValueItem {
            auto list = new ListNode(currentFile, yyloc.first_line, yyloc.first_column);
            auto item1 = std::shared_ptr<AST>($2);
            item1->setCompilerProperty("_feature_condition", std::shared_ptr<AST>($1));
            list->addChild(item1);



            list->setCompilerProperty("_is_conditional_property", std::make_shared<ValueNode>(true, currentFile, yyloc.first_line, yyloc.first_column));
            $$ = list;
        }
    |   conditionalPropertyList withDef propertyValueItem {
            auto list = $1;
            auto item = std::shared_ptr<AST>($3);
            item->setCompilerProperty("_feature_condition", std::shared_ptr<AST>($2));
            list->addChild(item);
            $$ = list;
        }
    ;

propertyValueItem:
        NONE {
            $$ = new ValueNode(currentFile, yyloc.first_line, yyloc.first_column);
        }
    |   valueExp {
            $$ = $1;
        }
    |   entityType {
            $$ = new DeclarationNode("", "", std::shared_ptr<AST>($1), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
        }
    |   listDef {
            $$ = $1;
        }
    |   valueListExp {
            $$ = $1;
        }
    |   entityDef {
            $$ = $1;
        }

// =================================
//  PORT PROPERTY DEFINITION
// =================================

portPropertyDef:
        UVAR DOT WORD '[' indexList ']' {
            string s;
            s.append($1);
            string p;
            p.append($3);
            $$ = new MemberAccessNode(s, p, std::shared_ptr<ListNode>($5), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Entity: " << $1 << ENDL << "Indexed Property Name: " << $3 << ENDL;
            free($1);
            free($3);
        }
    |   UVAR DOT WORD   {
            string s;
            s.append($1); /* string constructor leaks otherwise! */
            string p;
            p.append($3); /* string constructor leaks otherwise! */
            $$ = new MemberAccessNode(s, p, currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Entity: " << $1 << ENDL << "Property Name: " << $3 << ENDL;
            free($1);
            free($3);
        }
    ;

portPropertyDef:
        DOT WORD '[' indexList ']' {
            string s;
            string p;
            p.append($2);
            $$ = new MemberAccessNode(s, p, std::shared_ptr<ListNode>($4), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Indexed Property Name for THIS: " << $2 << ENDL;
            free($2);
        }
    |   DOT WORD   {
            string s; // empty entity name for "this"
            string p;
            p.append($2); /* string constructor leaks otherwise! */
            $$ = new MemberAccessNode(s, p, currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Property Name for THIS: " << $2 << ENDL;
            free($2);
        }
    ;

// =================================
//  VALUE LIST DEFINITION
// =================================

valueListDef:
        '[' valueList COMMA ']'       {
            $$ = $2;
            SET_NODE_END($$);
            COUT << "New list ... " << ENDL;
        }
    |
        '[' valueList ']'       {
            $$ = $2;
            SET_NODE_END($$);
            COUT << "New list ... " << ENDL;
        }
    |   '[' ']'                 {
            $$ = new ListNode(NULL, currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "New empty list ...  " << ENDL;
        }
    ;

valueList:
        valueList COMMA valueExp    {
            ListNode *list = new ListNode(NULL, currentFile, yyloc.first_line, yyloc.first_column);
            list->stealMembers($1);
            ListNode *oldList = $1;
            delete oldList;
            list->addChild(std::shared_ptr<AST>($3));
            $$ = list;
            COUT << "Value expression ..." << ENDL;
            COUT << "New list item ... " << ENDL;
        }
    |   valueList COMMA NONE    {
            ListNode *list = new ListNode(NULL, currentFile, yyloc.first_line, yyloc.first_column);
            list->stealMembers($1);
            ListNode *oldList = $1;
            delete oldList;
            list->addChild(std::make_shared<ValueNode>(currentFile, yyloc.first_line, yyloc.first_column));
            $$ = list;
            COUT << "None in value list ..." << ENDL;
            COUT << "New list item ... " << ENDL;
        }
    |   valueList COMMA valueListDef {
            ListNode *list = new ListNode(NULL, currentFile, yyloc.first_line, yyloc.first_column);
            list->stealMembers($1);
            ListNode *oldList = $1;
            delete oldList;
            list->addChild(std::shared_ptr<AST>($3));
            $$ = list;
            COUT << "Value list definition ..." << ENDL;
            COUT << "New list item ... " << ENDL;
        }
    |   valueList COMMA entityDef {
            ListNode *list = new ListNode(NULL, currentFile, yyloc.first_line, yyloc.first_column);
            list->stealMembers($1);
            ListNode *oldList = $1;
            delete oldList;
            list->addChild(std::shared_ptr<AST>($3));
            $$ = list;
            COUT << "Entity definition in value list ..." << ENDL;
            COUT << "New list item ... " << ENDL;
        }
    |   valueList COMMA valueExp DOTDOT valueExp {
            ListNode *list = new ListNode(NULL, currentFile, yyloc.first_line);
            list->stealMembers($1);
            ListNode *oldList = $1;
            delete oldList;
            list->addChild(std::make_shared<GeneratorRangeNode>(std::shared_ptr<AST>($3), std::shared_ptr<AST>($5), currentFile, yyloc.first_line));
            $$ = list;
            COUT << "Generator range in value list ..." << ENDL;
            COUT << "New list item ... " << ENDL;
        }
    |   valueList COMMA valueExp DOTDOT valueExp DOTDOT valueExp {
            ListNode *list = new ListNode(NULL, currentFile, yyloc.first_line);
            list->stealMembers($1);
            ListNode *oldList = $1;
            delete oldList;
            list->addChild(std::make_shared<GeneratorRangeNode>(std::shared_ptr<AST>($3), std::shared_ptr<AST>($5), std::shared_ptr<AST>($7), currentFile, yyloc.first_line));
            $$ = list;
            COUT << "Stepped generator range in value list ..." << ENDL;
            COUT << "New list item ... " << ENDL;
        }
    |   valueExp                    {
            $$ = new ListNode(std::shared_ptr<AST>($1), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Value expression ..." << ENDL;
            COUT << "New list item ... " << ENDL;
        }
    |   NONE                    {
            $$ = new ListNode(std::make_shared<ValueNode>(currentFile, yyloc.first_line, yyloc.first_column), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "None in value list ..." << ENDL;
            COUT << "New list item ... " << ENDL;
        }
    |   valueListDef                {
            $$ = new ListNode(std::shared_ptr<AST>($1), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Value list definition ..." << ENDL;
            COUT << "New list item ... " << ENDL;
        }
    |   valueExp DOTDOT valueExp    {
            auto genNode = std::make_shared<GeneratorRangeNode>(std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line);
            $$ = new ListNode(genNode, currentFile, yyloc.first_line);
            COUT << "Generator range in value list ..." << ENDL;
            COUT << "New list item ... " << ENDL;
        }
    |   valueList COMMA withDef valueExp {
            $4->setCompilerProperty("_feature_condition", std::shared_ptr<AST>($3));
            ListNode *list = new ListNode(NULL, currentFile, yyloc.first_line, yyloc.first_column);
            list->stealMembers($1);
            ListNode *oldList = $1;
            delete oldList;
            list->addChild(std::shared_ptr<AST>($4));
            $$ = list;
        }
    |   valueList COMMA withDef entityDef {
            $4->setCompilerProperty("_feature_condition", std::shared_ptr<AST>($3));
            ListNode *list = new ListNode(NULL, currentFile, yyloc.first_line, yyloc.first_column);
            list->stealMembers($1);
            ListNode *oldList = $1;
            delete oldList;
            list->addChild(std::shared_ptr<AST>($4));
            $$ = list;
        }
    |   withDef valueExp {
            $2->setCompilerProperty("_feature_condition", std::shared_ptr<AST>($1));
            $$ = new ListNode(std::shared_ptr<AST>($2), currentFile, yyloc.first_line, yyloc.first_column);
        }
    |   valueExp DOTDOT valueExp DOTDOT valueExp {
            auto genNode = std::make_shared<GeneratorRangeNode>(std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), std::shared_ptr<AST>($5), currentFile, yyloc.first_line);
            $$ = new ListNode(genNode, currentFile, yyloc.first_line);
            COUT << "Stepped generator range in value list ..." << ENDL;
            COUT << "New list item ... " << ENDL;
        }
    ;

// =================================
//  LIST DEFINITION
// =================================

listDef:
        '[' entityListBlock COMMA ']' { $$ = $2; }
    |   '[' entityListBlock ']'       { $$ = $2; }
    |   '[' entityListValue COMMA ']' { $$ = $2; }
    |   '[' entityListValue ']'       { $$ = $2; }
    |   '[' entityListBlock streamList COMMA ']' {
            ListNode *list = $2;
            list->stealMembers($3);
            delete $3;
            $$ = list;
        }
    |   '[' entityListBlock streamList ']' {
            ListNode *list = $2;
            list->stealMembers($3);
            delete $3;
            $$ = list;
        }
    |   streamListDef           { $$ = $1; }
    |   '[' listList COMMA ']'  { $$ = $2; }
    |   '[' listList   ']'      { $$ = $2; }
    ;


streamListDef:
        '[' streamList COMMA ']'  { $$ = $2; currentAt = "";}
    |   '[' streamList ']'        { $$ = $2; currentAt = "";}
    ;

entityListBlock:
        entityListBlock COMMA entityDef {
            ListNode *list = new ListNode(NULL, currentFile, yyloc.first_line, yyloc.first_column);
            list->stealMembers($1);
            delete $1;
            list->addChild(std::shared_ptr<AST>($3));
            $$ = list;
            COUT << "Entity definition ... " << ENDL;
            COUT << "New list item ... " << ENDL;
        }
    |   entityListBlock entityDef {
            ListNode *list = new ListNode(NULL, currentFile, yyloc.first_line, yyloc.first_column);
            list->stealMembers($1);
            delete $1;
            list->addChild(std::shared_ptr<AST>($2));
            $$ = list;
            COUT << " definition ... " << ENDL;
            COUT << "New list item ... " << ENDL;
        }
    |   entityListValue COMMA entityDef {
            ListNode *list = new ListNode(NULL, currentFile, yyloc.first_line, yyloc.first_column);
            list->stealMembers($1);
            delete $1;
            list->addChild(std::shared_ptr<AST>($3));
            $$ = list;
            COUT << " definition ... " << ENDL;
            COUT << "New list item ... " << ENDL;
        }
    |   entityListBlock COMMA withDef entityDef {
            $4->setCompilerProperty("_feature_condition", std::shared_ptr<AST>($3));
            ListNode *list = new ListNode(NULL, currentFile, yyloc.first_line, yyloc.first_column);
            list->stealMembers($1);
            delete $1;
            list->addChild(std::shared_ptr<AST>($4));
            $$ = list;
        }
    |   entityListBlock withDef entityDef {
            $3->setCompilerProperty("_feature_condition", std::shared_ptr<AST>($2));
            ListNode *list = new ListNode(NULL, currentFile, yyloc.first_line, yyloc.first_column);
            list->stealMembers($1);
            delete $1;
            list->addChild(std::shared_ptr<AST>($3));
            $$ = list;
        }
    |   entityListValue COMMA withDef entityDef {
            $4->setCompilerProperty("_feature_condition", std::shared_ptr<AST>($3));
            ListNode *list = new ListNode(NULL, currentFile, yyloc.first_line, yyloc.first_column);
            list->stealMembers($1);
            delete $1;
            list->addChild(std::shared_ptr<AST>($4));
            $$ = list;
        }
    |   withDef entityDef {
            $2->setCompilerProperty("_feature_condition", std::shared_ptr<AST>($1));
            $$ = new ListNode(std::shared_ptr<AST>($2), currentFile, yyloc.first_line, yyloc.first_column);
        }
    |   entityListBlock COMMA withDef '{' entityListBlock '}' {
            applyFeatureConditionToList($5, std::shared_ptr<AST>($3));
            ListNode *list = new ListNode(NULL, currentFile, yyloc.first_line, yyloc.first_column);
            list->stealMembers($1);
            delete $1;
            list->stealMembers($5);
            delete $5;
            $$ = list;
        }
    |   entityListBlock withDef '{' entityListBlock '}' {
            applyFeatureConditionToList($4, std::shared_ptr<AST>($2));
            ListNode *list = new ListNode(NULL, currentFile, yyloc.first_line, yyloc.first_column);
            list->stealMembers($1);
            delete $1;
            list->stealMembers($4);
            delete $4;
            $$ = list;
        }
    |   entityListValue COMMA withDef '{' entityListBlock '}' {
            applyFeatureConditionToList($5, std::shared_ptr<AST>($3));
            ListNode *list = new ListNode(NULL, currentFile, yyloc.first_line, yyloc.first_column);
            list->stealMembers($1);
            delete $1;
            list->stealMembers($5);
            delete $5;
            $$ = list;
        }
    |   withDef '{' entityListBlock '}' {
            applyFeatureConditionToList($3, std::shared_ptr<AST>($1));
            $$ = $3;
        }
    |   entityListBlock SEMICOLON {
            $$ = $1;
        }
    |   entityDef {
            $$ = new ListNode(std::shared_ptr<AST>($1), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << " definition ... " << ENDL;
            COUT << "New list item ... " << ENDL;
        }
    ;

entityListValue:
        entityListBlock COMMA valueExp {
            ListNode *list = new ListNode(NULL, currentFile, yyloc.first_line, yyloc.first_column);
            list->stealMembers($1);
            delete $1;
            list->addChild(std::shared_ptr<AST>($3));
            $$ = list;
            COUT << "Value expression in  list ... " << ENDL;
            COUT << "New list item ... " << ENDL;
        }
    |   entityListBlock COMMA withDef valueExp {
            $4->setCompilerProperty("_feature_condition", std::shared_ptr<AST>($3));
            ListNode *list = new ListNode(NULL, currentFile, yyloc.first_line, yyloc.first_column);
            list->stealMembers($1);
            delete $1;
            list->addChild(std::shared_ptr<AST>($4));
            $$ = list;
        }
    |   entityListValue COMMA withDef valueExp {
            $4->setCompilerProperty("_feature_condition", std::shared_ptr<AST>($3));
            ListNode *list = new ListNode(NULL, currentFile, yyloc.first_line, yyloc.first_column);
            list->stealMembers($1);
            delete $1;
            list->addChild(std::shared_ptr<AST>($4));
            $$ = list;
        }
    |   entityListValue COMMA valueExp {
            ListNode *list = new ListNode(NULL, currentFile, yyloc.first_line, yyloc.first_column);
            list->stealMembers($1);
            delete $1;
            list->addChild(std::shared_ptr<AST>($3));
            $$ = list;
            COUT << "Value expression in  list ... " << ENDL;
            COUT << "New list item ... " << ENDL;
        }
    ;

streamList:
        streamList COMMA streamDef  {
            ListNode *list = new ListNode(NULL, currentFile, yyloc.first_line, yyloc.first_column);
            list->stealMembers($1);
            delete $1;
            list->addChild(std::shared_ptr<AST>($3));
            $$ = list;
            COUT << "Stream definition ... " << ENDL;
            COUT << "New list item ... " << ENDL;
        }
    |   streamList streamDef        {
            ListNode *list = new ListNode(NULL, currentFile, yyloc.first_line, yyloc.first_column);
            list->stealMembers($1);
            delete $1;
            list->addChild(std::shared_ptr<AST>($2));
            $$ = list;
            COUT << "Stream definition ... " << ENDL;
            COUT << "New list item ... " << ENDL;
        }
    |   streamList COMMA withDef streamDef {
            $4->setCompilerProperty("_feature_condition", std::shared_ptr<AST>($3));
            ListNode *list = new ListNode(NULL, currentFile, yyloc.first_line, yyloc.first_column);
            list->stealMembers($1);
            delete $1;
            list->addChild(std::shared_ptr<AST>($4));
            $$ = list;
        }
    |   streamList withDef streamDef {
            $3->setCompilerProperty("_feature_condition", std::shared_ptr<AST>($2));
            ListNode *list = new ListNode(NULL, currentFile, yyloc.first_line, yyloc.first_column);
            list->stealMembers($1);
            delete $1;
            list->addChild(std::shared_ptr<AST>($3));
            $$ = list;
        }
    |   withDef streamDef {
            $2->setCompilerProperty("_feature_condition", std::shared_ptr<AST>($1));
            $$ = new ListNode(std::shared_ptr<AST>($2), currentFile, yyloc.first_line, yyloc.first_column);
        }
    |   streamList COMMA withDef '{' streamList '}' {
            applyFeatureConditionToList($5, std::shared_ptr<AST>($3));
            ListNode *list = new ListNode(NULL, currentFile, yyloc.first_line, yyloc.first_column);
            list->stealMembers($1);
            delete $1;
            list->stealMembers($5);
            delete $5;
            $$ = list;
        }
    |   streamList withDef '{' streamList '}' {
            applyFeatureConditionToList($4, std::shared_ptr<AST>($2));
            ListNode *list = new ListNode(NULL, currentFile, yyloc.first_line, yyloc.first_column);
            list->stealMembers($1);
            delete $1;
            list->stealMembers($4);
            delete $4;
            $$ = list;
        }
    |   withDef '{' streamList '}' {
            applyFeatureConditionToList($3, std::shared_ptr<AST>($1));
            $$ = $3;
        }
    |   streamList SEMICOLON        {
            $$ = $1;
        }
    |   streamDef                   {
            $$ = new ListNode(std::shared_ptr<AST>($1), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Stream definition ... " << ENDL;
            COUT << "New list item ... " << ENDL;
        }
    ;

listList:
        listList COMMA listDef  {
            ListNode *list = new ListNode(NULL, currentFile, yyloc.first_line, yyloc.first_column);
            list->stealMembers($1);
            ListNode *oldList = $1;
            delete oldList;
            list->addChild(std::shared_ptr<AST>($3));
            $$ = list;
            COUT << "List of lists ..." << ENDL;
            COUT << "New list item ... " << ENDL;
        }
    |   listDef                 {
            $$ = new ListNode(std::shared_ptr<AST>($1), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "List of lists ..." << ENDL;
            COUT << "New list item ... " << ENDL;
        }
    ;

// =================================
//  BUNDLE INDEX DEFINITION
// =================================

indexList:
        indexList COMMA indexExp        {
            ListNode *list = new ListNode(NULL, currentFile, yyloc.first_line, yyloc.first_column);
            list->stealMembers($1);
            list->addChild(std::shared_ptr<AST>($3));
            $$ = list;
            delete $1;
            COUT << "Resolving Index List Element ..." << ENDL;
        }
    |   indexList COMMA indexRange      {
            COUT << "Resolving Index List Element ..." << ENDL;
            ListNode *list = new ListNode(NULL, currentFile, yyloc.first_line, yyloc.first_column);
            list->stealMembers($1);
            list->addChild(std::shared_ptr<AST>($3));
            $$ = list;
            delete $1;
        }
    |   indexExp                        {
            ListNode *list = new ListNode(NULL, currentFile, yyloc.first_line, yyloc.first_column);
            list->addChild(std::shared_ptr<AST>($1));
            $$ = list;
            COUT << "Resolving Index List Element ..." << ENDL;
        }
    |   indexRange                      {
            ListNode *list = new ListNode(NULL, currentFile, yyloc.first_line, yyloc.first_column);
            list->addChild(std::shared_ptr<AST>($1));
            $$ = list;
            COUT << "Resolving Index List Range ..." << ENDL;
        }
    ;

// =================================
//  INDEX RANGE DEFINITION
// =================================

indexRange:
        indexExp COLON indexExp         {
            $$ = new RangeNode(std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Resolving Index Range ..." << ENDL;
        }
    ;

generatorRange:
        indexExp DOTDOT indexExp        {
            $$ = new GeneratorRangeNode(std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line);
            COUT << "Resolving Generator Range ..." << ENDL;
        }
    |   indexExp DOTDOT indexExp DOTDOT indexExp {
            $$ = new GeneratorRangeNode(std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), std::shared_ptr<AST>($5), currentFile, yyloc.first_line);
            COUT << "Resolving Stepped Generator Range ..." << ENDL;
        }
    |   valueListDef                    {
            $$ = $1;
        }
    |   UVAR                            {
            string s;
            s.append($1);
            $$ = new EntityNode(s, currentFile, yyloc.first_line, yyloc.first_column);
            free($1);
        }
    ;

// =================================
//  INDEX EXPRESSION
// =================================

indexExp:
        indexExp '+' indexExp           {
            $$ = new ExpressionNode(ExpressionNode::Add, std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Index/Size adding ... " << ENDL;
        }
    |   indexExp '-' indexExp           {
            $$ = new ExpressionNode(ExpressionNode::Subtract, std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Index/Size subtracting ... " << ENDL;
        }
    |   indexExp '*' indexExp           {
            $$ = new ExpressionNode(ExpressionNode::Multiply, std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Index/Size multiplying ... " << ENDL;
        }
    |   indexExp '/' indexExp           {
            $$ = new ExpressionNode(ExpressionNode::Divide, std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Index/Size dividing ... " << ENDL;
        }
    |   indexExp BITAND indexExp        {
           $$ = new ExpressionNode(ExpressionNode::BitAnd, std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
           SET_NODE_END($$);
            COUT << "Index/Size Bitwise and ... " << ENDL;
        }
    |   indexExp BITOR indexExp         {
            $$ = new ExpressionNode(ExpressionNode::BitOr, std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Index/Size Bitwise or ... " << ENDL;
        }
    |   indexExp BITNOT indexExp        {
            $$ = new ExpressionNode(ExpressionNode::BitNot, std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Index/Size Bitwise not ... " << ENDL;
        }
    |   '(' indexExp ')'                {
            $$ = $2;
            SET_NODE_END($$);
            COUT << "Index/Size enclosure ..." << ENDL;
        }
    |   '-' indexExp %prec UMINUS       {
            if ($2->getNodeType() == AST::Int) {
                $$ = negateLiteral(static_cast<ValueNode *>($2), yyloc.first_line, yyloc.first_column);
            } else {
                $$ = new ExpressionNode(ExpressionNode::UnaryMinus, std::shared_ptr<AST>($2), currentFile, yyloc.first_line, yyloc.first_column);
            }
            SET_NODE_END($$);
            COUT << "Unary minus ... " << ENDL;
        }
    |   indexComp                       {
            $$ = $1;
        }
    ;

// =================================
//  VALUE LIST EXPRESSION
// =================================

valueListExp:
        valueListDef '+' valueExp               {
            $$ = new ExpressionNode(ExpressionNode::Add, std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Adding ... " << ENDL;
        }
    |   valueListDef '-' valueExp               {
            $$ = new ExpressionNode(ExpressionNode::Subtract, std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Subtracting ... " << ENDL;
        }
    |   valueListDef '*' valueExp               {
            $$ = new ExpressionNode(ExpressionNode::Multiply, std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Multiplying ... " << ENDL;
        }
    |   valueListDef '/' valueExp               {
            $$ = new ExpressionNode(ExpressionNode::Divide, std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Dividing ... " << ENDL;
        }
    |   valueListDef BITAND valueExp            {
            $$ = new ExpressionNode(ExpressionNode::BitAnd , std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Index/Size Bitwise and ... " << ENDL;
        }
    |   valueListDef BITOR valueExp             {
            $$ = new ExpressionNode(ExpressionNode::BitOr , std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Index/Size Bitwise or ... " << ENDL;
        }
    |   valueListDef BITNOT valueExp            {
            $$ = new ExpressionNode(ExpressionNode::BitNot , std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Index/Size Bitwise not ... " << ENDL;
        }
    |   valueListDef AND valueExp               {
            $$ = new ExpressionNode(ExpressionNode::And, std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Logical AND ..." << ENDL;
        }
    |   valueListDef OR valueExp                {
            $$ = new ExpressionNode(ExpressionNode::Or, std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Logical OR ... " << ENDL;
        }
    |   valueExp '+' valueListDef               {
            $$ = new ExpressionNode(ExpressionNode::Add , std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Adding ... " << ENDL;
        }
    |   valueExp '-' valueListDef               {
            $$ = new ExpressionNode(ExpressionNode::Subtract, std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Subtracting ... " << ENDL;
        }
    |   valueExp '*' valueListDef               {
            $$ = new ExpressionNode(ExpressionNode::Multiply, std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Multiplying ... " << ENDL;
        }
    |   valueExp '/' valueListDef               {
            $$ = new ExpressionNode(ExpressionNode::Divide, std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Dividing ... " << ENDL;
        }
    |   valueExp BITAND valueListDef            {
            $$ = new ExpressionNode(ExpressionNode::BitAnd , std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Index/Size Bitwise and ... " << ENDL;
        }
    |   valueExp BITOR valueListDef             {
            $$ = new ExpressionNode(ExpressionNode::BitOr , std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Index/Size bitwise or ... " << ENDL;
        }
    |   valueExp BITNOT valueListDef            {
            $$ = new ExpressionNode(ExpressionNode::BitNot , std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Index/Size Bitwise not ... " << ENDL;
        }
    |   valueExp AND valueListDef               {
            $$ = new ExpressionNode(ExpressionNode::And, std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Logical AND ..." << ENDL;
        }
    |   valueExp OR valueListDef                {
            $$ = new ExpressionNode(ExpressionNode::Or, std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Logical OR ... " << ENDL;
        }
    |   valueListDef '+' valueListDef           {
            $$ = new ExpressionNode(ExpressionNode::Add, std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Adding Lists ... " << ENDL;
        }
    |   valueListDef '-' valueListDef           {
            $$ = new ExpressionNode(ExpressionNode::Subtract, std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Subtracting Lists ... " << ENDL;
        }
    |   valueListDef '*' valueListDef           {
            $$ = new ExpressionNode(ExpressionNode::Multiply, std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Multiplying Lists ... " << ENDL;
        }
    |   valueListDef '/' valueListDef           {
            $$ = new ExpressionNode(ExpressionNode::Divide, std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Dividing Lists ... " << ENDL;
        }
    |   valueListDef BITAND valueListDef        {
            $$ = new ExpressionNode(ExpressionNode::BitAnd , std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Index/Size Bitwise And ... " << ENDL;
        }
    |   valueListDef BITOR valueListDef         {
            $$ = new ExpressionNode(ExpressionNode::BitOr , std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Index/Size Bitwise Or ... " << ENDL;
        }
    |   valueListDef BITNOT valueListDef        {
            $$ = new ExpressionNode(ExpressionNode::BitNot , std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Index/Size Bitwise Not ... " << ENDL;
        }
    |   valueListDef AND valueListDef           {
            $$ = new ExpressionNode(ExpressionNode::And, std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Logical AND Lists ... " << ENDL;
        }
    |   valueListDef OR valueListDef            {
            $$ = new ExpressionNode(ExpressionNode::Or, std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "Logical OR Lists ... " << ENDL;
        }
    |   valueListDef                            {
            $$ = $1;
        }
    ;

// =================================
//  VALUE EXPRESSION
// =================================

valueExp:
        valueExp '+' valueExp           {
            $$ = new ExpressionNode(ExpressionNode::Add, std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Adding ... " << ENDL;
        }
    |   valueExp '-' valueExp           {
            $$ = new ExpressionNode(ExpressionNode::Subtract, std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Subtracting ... " << ENDL;
        }
    |   valueExp '*' valueExp           {
            $$ = new ExpressionNode(ExpressionNode::Multiply, std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Multiplying ... " << ENDL;
        }
    |   valueExp '/' valueExp           {
            $$ = new ExpressionNode(ExpressionNode::Divide, std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Dividing ... " << ENDL;
        }
    |   valueExp AND valueExp           {
            $$ = new ExpressionNode(ExpressionNode::And, std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Logical AND ... " << ENDL;
        }
    |   valueExp OR valueExp            {
            $$ = new ExpressionNode(ExpressionNode::Or, std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Logical OR ... " << ENDL;
        }
    |   valueExp BITAND valueExp        {
            $$ = new ExpressionNode(ExpressionNode::BitAnd , std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Index/Size Bitwise and ... " << ENDL;
        }
    |   valueExp BITOR valueExp         {
            $$ = new ExpressionNode(ExpressionNode::BitOr , std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Index/Size Bitwise or ... " << ENDL;
        }
    |   valueExp BITNOT valueExp        {
            $$ = new ExpressionNode(ExpressionNode::BitNot , std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Index/Size Bitwise not ... " << ENDL;
        }
    |   '(' valueExp ')'                {
            $$ = $2;
            SET_NODE_END($$);
            COUT << "Enclosure ..." << ENDL;
        }
    |   '-' valueExp %prec UMINUS       {
            if ($2->getNodeType() == AST::Int || $2->getNodeType() == AST::Real) {
                $$ = negateLiteral(static_cast<ValueNode *>($2), yyloc.first_line, yyloc.first_column);
            } else {
                $$ = new ExpressionNode(ExpressionNode::UnaryMinus, std::shared_ptr<AST>($2), currentFile, yyloc.first_line, yyloc.first_column);
            }
            SET_NODE_END($$);
            COUT << "Unary minus ... " << ENDL;
        }
    |   NOT valueExp %prec NOT          {
            $$ = new ExpressionNode(ExpressionNode::LogicalNot, std::shared_ptr<AST>($2), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Logical NOT ... " << ENDL;
        }
    |   valueComp                       {
            $$ = $1;
        }
    ;

// =================================
//  STREAM EXPRESSION
// =================================

streamExp:
        streamComp STREAM streamExp {
            $$ = new StreamNode(std::shared_ptr<AST>($1), std::shared_ptr<AST>($3), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
        }
    |   streamComp                  {
            $$ = $1;
        }
    ;

// =================================
//  INDEX COMPONENTS
// =================================

indexComp:
        INT             {
            $$ = new ValueNode($1, currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Index/Size Integer: " << $1 << ENDL;
        }
    |   NUMLIT          {
            $$ = makeSuffixedLiteral($1, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Index/Size Literal" << ENDL;
        }
    |   HEX             {
            char * p;
            int64_t value = strtoll($1, &p, 16);
            $$ = new ValueNode(value, currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Index/Size Hex: " << $1 << ENDL;
            free($1);
        }
    |   BIN             {
            char * p;
            int64_t value = strtoll($1 + 2, &p, 2);
            $$ = new ValueNode(value, currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Index/Size Bin: " << $1 << ENDL;
            free($1);
        }
    |   UVAR            {
            string s;
            s.append($1); /* string constructor leaks otherwise! */
            $$ = new EntityNode(s, currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Index/Size User variable: " << $1 << ENDL;
            free($1);
        }
    |   scopeDef UVAR   {
            string s;
            s.append($2);
            $$ = new EntityNode(s, std::shared_ptr<AST>($1), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Index/Size User variable: " << $2 << " in scope!" << ENDL;
            free($2);
        }
    |   bundleDef       {
            ArrayNode *bundle = $1;
            COUT << "Resolving indexed bundle ..." << bundle->getName() << ENDL;
        }
    |   portPropertyDef       {
            $$ = $1;
            SET_NODE_END($$);
        }
    ;

// =================================
//  STREAM COMPONENTS
// =================================

streamComp:
        UVAR            {
            string s;
            s.append($1); /* string constructor leaks otherwise! */
            $$ = new EntityNode(s, currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "User variable: " << $1 << ENDL;
            COUT << "Streaming ... " << ENDL;
            free($1);
        }
    |   UVAR atDef      {
            string s;
            s.append($1); /* string constructor leaks otherwise! */
            auto entity = new EntityNode(s, currentFile, yyloc.first_line, yyloc.first_column);
            entity->setCompilerProperty("_at", std::shared_ptr<AST>($2));
            $$ = entity;
            COUT << "Annotated Entity: " << $1 << ENDL;
            COUT << "Streaming ... " << ENDL;
            free($1);
        }
    |   scopeDef UVAR   {
            string s;
            s.append($2);
            $$ = new EntityNode(s, std::shared_ptr<AST>($1), currentFile, yyloc.first_line, yyloc.first_column);
            COUT << "User variable: " << $2 << " in scope!" << ENDL;
            COUT << "Streaming ... " << ENDL;
            free($2);
        }
    |   scopeDef UVAR atDef {
            string s;
            s.append($2);
            auto entity = new EntityNode(s, std::shared_ptr<AST>($1), currentFile, yyloc.first_line, yyloc.first_column);
            entity->setCompilerProperty("_at", std::shared_ptr<AST>($3));
            $$ = entity;
            COUT << "Annotated Entity: " << $2 << " in scope!" << ENDL;
            COUT << "Streaming ... " << ENDL;
            free($2);
        }
    |   bundleDef       {
            COUT << "Resolving indexed bundle ..." << ENDL;
            COUT << "Streaming ... " << ENDL;
        }
    |   portPropertyDef {
            // A member written to or read mid-stream: 0 >> RootDomain.status
            $$ = $1;
            COUT << "Member access" << ENDL;
            COUT << "Streaming ... " << ENDL;
        }
    |   anonymousDeclDef     {
            COUT << "Resolving anonymous declaration ... " << ENDL;
            COUT << "Streaming ... " << ENDL;
        }
    |   functionDef     {
            COUT << "Resolving function definition ... " << ENDL;
            COUT << "Streaming ... " << ENDL;
        }
    |   valueListDef    {
            COUT << "Resolving list definition ... " << ENDL;
            COUT << "Streaming ... " << ENDL;
        }
    |   streamListDef   {
            COUT << "Resolving list definition ... " << ENDL;
            COUT << "Streaming ... " << ENDL;
        }
    ;

// =================================
//  VALUE COMPONENTS
// =================================

    valueComp : INT     {
            $$ = new ValueNode($1, currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Integer: " << $1 << ENDL;
        }
    |   REAL            {
            $$ = new ValueNode($1, currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Real: " << $1 << ENDL;
        }
    |   NUMLIT          {
            $$ = makeSuffixedLiteral($1, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Literal" << ENDL;
        }
    |   HEX             {
            char * p;
            int64_t value = strtoll($1, &p, 16);
            $$ = new ValueNode(value, currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Hex: " << $1 << ENDL;
            free($1);
        }
    |   BIN             {
            char * p;
            int64_t value = strtoll($1 + 2, &p, 2);
            $$ = new ValueNode(value, currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Bin: " << $1 << ENDL;
            free($1);
        }
//    |   NONE            {
//            $$ = new ValueNode(currentFile, yyloc.first_line, yyloc.first_column);
//            COUT << "none" <<  ENDL;
//        }
    |   ON              {
            $$ = new ValueNode(true, currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Keyword: on" << ENDL;
        }
    |   OFF             {
            $$ = new ValueNode(false, currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Keyword: off" << ENDL;
        }
    |   STRING          {
            $$ = makeStringLiteral($1, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "String: " << static_cast<ValueNode *>($$)->getStringValue() << ENDL;
        }
    |   UVAR            {
            string s;
            s.append($1); /* string constructor leaks otherwise! */
            $$ = new EntityNode(s, currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Entity: " << $1 << ENDL;
            free($1);
        }
    |   UVAR atDef      {
            string s;
            s.append($1); /* string constructor leaks otherwise! */
            auto entity = new EntityNode(s, currentFile, yyloc.first_line, yyloc.first_column);
            entity->setCompilerProperty("_at", std::shared_ptr<AST>($2));
            SET_NODE_END(entity);
            $$ = entity;
            COUT << "Annotated Entity: " << $1 << ENDL;
            free($1);
        }
    |   scopeDef UVAR   {
            string s;
            s.append($2);
            $$ = new EntityNode(s, std::shared_ptr<AST>($1), currentFile, yyloc.first_line, yyloc.first_column);
            SET_NODE_END($$);
            COUT << "Entity: " << $2 << " in scope!" << ENDL;
            free($2);
        }
    |   scopeDef UVAR atDef {
            string s;
            s.append($2);
            auto entity = new EntityNode(s, std::shared_ptr<AST>($1), currentFile, yyloc.first_line, yyloc.first_column);
            entity->setCompilerProperty("_at", std::shared_ptr<AST>($3));
            SET_NODE_END(entity);
            $$ = entity;
            COUT << "Annotated Entity: " << $2 << " in scope!" << ENDL;
            free($2);
        }
    |   bundleDef       {
            $$ = $1;
            COUT << "Resolving indexed array ..." << ENDL;
        }
    |   functionDef %prec PREFER_SHIFT {
            $$ = $1;
            COUT << "Resolving function definition ..." << ENDL;
        }
    |   portPropertyDef     {
            $$ = $1;
            SET_NODE_END($$);
            COUT << "Resolving port property definition ... " << ENDL;
        }
    |   '{' valueList '}'     {
            $$ = $2;
            COUT << "List ... " << ENDL;
    }
    |   '{' valueList COMMA '}'     {
            $$ = $2;
            COUT << "List ... " << ENDL;
    }
    ;

%%

void yyerror(const char *s){

//    This function is called by the lexer. We do not know how many arguments exist when
//    called. It is safer not to get the arguments to avoid an out of bound read.

//    va_list ap;
//    va_start(ap, s);

//    if(yylloc.first_line)
//      fprintf(stderr, "%d.%d-%d.%d: error: ", yylloc.first_line, yylloc.first_column,
//          yylloc.last_line, yylloc.last_column);
//    vfprintf(stderr, s, ap);
//    fprintf(stderr, "\n");
//    fprintf(stderr, "On file %s.\n", currentFile);

    cout << "Parser reported error: " << s << endl;

    cout << "Unexpected token: ";
    if (!yytext || yytext[0] == '\0') {
        cout << "UNKNOWN";
    } else {
        cout << yytext;
    }

    cout << " on line: " <<  yylineno;
    if (yylloc.first_column > 0) {
        cout << ", column: " << yylloc.first_column;
    }
    cout <<  " in " << currentFile << endl;

    LangError newError;
    newError.type = LangError::Syntax;
    if (yytext && yytext[0] != '\0') {
    newError.errorTokens.push_back(std::string(yytext));
    } else {
 newError.errorTokens.push_back(std::string());
}
    newError.filename = string(currentFile);
    newError.lineNumber = yylineno;
    newError.columnNumber = yylloc.first_column;
    newError.endLineNumber = yylloc.last_line;
    newError.endColumnNumber = yylloc.last_column;
    parseErrors.push_back(newError);
}

std::vector<LangError> getErrors() {
    return parseErrors;
}

void recordComment(int line, int column, const char *text) {
    SourceComment comment;
    comment.line = line;
    comment.column = column;
    comment.text = text && text[0] == '#' ? text + 1 : (text ? text : "");
    if (!comment.text.empty() && comment.text.back() == '\r') {
        comment.text.pop_back();
    }
    parseComments.push_back(comment);
}

std::vector<SourceComment> getComments() {
    return parseComments;
}

static void propagateFilenames(AST *node, const std::string &relFilename, const std::string &absFilename) {
    if (!node) return;
    node->setFilenames(relFilename, absFilename);
    for (auto &child : node->getChildren()) {
        propagateFilenames(child.get(), relFilename, absFilename);
    }
}

static void applyFeatureConditionToList(ListNode *list, const std::shared_ptr<AST> &outerCond) {
    if (!list || !outerCond) return;
    for (const auto &child : list->getChildren()) {
        if (!child) continue;
        auto existingCond = child->getCompilerProperty("_feature_condition");
        if (existingCond) {
            auto combined = std::make_shared<ExpressionNode>(
                ExpressionNode::And, outerCond, existingCond,
                currentFile, child->getLine(), child->getColumn());
            child->setCompilerProperty("_feature_condition", combined);
        } else {
            child->setCompilerProperty("_feature_condition", outerCond);
        }
    }
}

static void addLiteralError(const std::string &literal, const std::string &reason,
                            int line, int column) {
    LangError newError;
    newError.type = LangError::InvalidLiteral;
    newError.errorTokens = {literal, reason};
    newError.filename = string(currentFile);
    newError.lineNumber = line;
    newError.columnNumber = column;
    parseErrors.push_back(newError);
}

static int hexDigitValue(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return 10 + (c - 'a');
    if (c >= 'A' && c <= 'F') return 10 + (c - 'A');
    return -1;
}

ValueNode *makeStringLiteral(char *text, int line, int column) {
    std::string raw(text);
    free(text);
    if (raw.size() >= 3 && raw[0] == 'r' && (raw[1] == '"' || raw[1] == '\'')) {
        return new ValueNode(raw.substr(2, raw.size() - 3), currentFile, line, column);
    }
    std::string content = raw.size() >= 2 ? raw.substr(1, raw.size() - 2) : std::string();
    std::string out;
    out.reserve(content.size());
    for (size_t i = 0; i < content.size(); ++i) {
        if (content[i] != '\\') {
            out.push_back(content[i]);
            continue;
        }
        if (i + 1 >= content.size()) {
            addLiteralError("\\", "Unterminated escape sequence in string literal.", line, column);
            break;
        }
        char esc = content[++i];
        switch (esc) {
            case '\\': out.push_back('\\'); break;
            case '"':  out.push_back('"');  break;
            case '\'': out.push_back('\''); break;
            case 'n':  out.push_back('\n'); break;
            case 'r':  out.push_back('\r'); break;
            case 't':  out.push_back('\t'); break;
            case '0':  out.push_back('\0'); break;
            case 'a':  out.push_back('\a'); break;
            case 'b':  out.push_back('\b'); break;
            case 'f':  out.push_back('\f'); break;
            case 'v':  out.push_back('\v'); break;
            case '\n':
                break;
            case '\r':
                if (i + 1 < content.size() && content[i + 1] == '\n') {
                    ++i;
                }
                break;
            case 'x': {
                if (i + 2 < content.size()) {
                    int hi = hexDigitValue(content[i + 1]);
                    int lo = hexDigitValue(content[i + 2]);
                    if (hi >= 0 && lo >= 0) {
                        out.push_back(static_cast<char>((hi << 4) | lo));
                        i += 2;
                        break;
                    }
                }
                addLiteralError("\\x", "Invalid hex escape sequence in string literal.", line, column);
                break;
            }
            default:
                addLiteralError(std::string("\\") + esc,
                                "Unknown escape sequence in string literal.", line, column);
                out.push_back(esc);
                break;
        }
    }
    return new ValueNode(out, currentFile, line, column);
}

ValueNode *makeSuffixedLiteral(char *text, int line, int column) {
    std::string literal(text);
    free(text);
    // Hex and binary digits run up to the suffix. Decimal digits (with the
    // fraction and exponent) run up to the first i, u or f.
    size_t start = 0;
    int base = 10;
    if (literal.size() > 2 && literal[0] == '0' &&
        (literal[1] == 'x' || literal[1] == 'X' || literal[1] == 'b' || literal[1] == 'B')) {
        base = (literal[1] == 'x' || literal[1] == 'X') ? 16 : 2;
        start = 2;
    }
    size_t suffixStart = start;
    while (suffixStart < literal.size()) {
        char c = literal[suffixStart];
        bool digit = base == 16 ? isxdigit((unsigned char) c) != 0
                   : base == 2  ? (c == '0' || c == '1')
                                : (c != 'i' && c != 'u' && c != 'f');
        if (!digit && c != '_') {
            break;
        }
        suffixStart++;
    }
    std::string digits;
    for (size_t i = start; i < suffixStart; i++) {
        if (literal[i] != '_') {
            digits += literal[i];
        }
    }
    std::string suffix = literal.substr(suffixStart);
    std::string type = ValueNode::literalSuffixType(suffix);

    ValueNode *node;
    if (suffix[0] == 'f') {
        node = new ValueNode(strtod(digits.c_str(), nullptr), currentFile, line, column);
    } else {
        errno = 0;
        uint64_t value = strtoull(digits.c_str(), nullptr, base);
        if (errno == ERANGE) {
            addLiteralError(literal, "The value does not fit in 64 bits.", line, column);
        } else if (suffix[0] == 'i' && value > uint64_t(INT64_MAX)) {
            addLiteralError(literal, "The value does not fit in " + type + ".", line, column);
        }
        node = new ValueNode(static_cast<int64_t>(value), currentFile, line, column);
    }
    node->setLiteralSuffix(suffix);
    return node;
}

ValueNode *negateLiteral(ValueNode *value, int line, int column) {
    ValueNode *negated;
    if (value->getNodeType() == AST::Real) {
        negated = new ValueNode(-value->getRealValue(), currentFile, line, column);
    } else if (value->hasUnsignedSuffix() && value->getIntValue() != 0) {
        addLiteralError("-" + value->toText(0, 2, false),
                        "Unsigned literals can't be negative.", line, column);
        // Left positive so checkLiteralRanges() doesn't report it again
        return value;
    } else {
        negated = new ValueNode(
            static_cast<int64_t>(0 - static_cast<uint64_t>(value->getIntValue())),
            currentFile, line, column);
    }
    negated->setLiteralSuffix(value->getLiteralSuffix());
    delete value;
    return negated;
}

// Literals with a fixed width suffix must fit their type. Checked once the
// tree is complete, so that -128i8 is checked after it is negated. UInt and
// Size have the size the framework gives them and are checked by the
// compiler.
static void checkLiteralRanges(const ASTNode &node) {
    if (!node) {
        return;
    }
    if (node->getNodeType() == AST::Int) {
        auto value = std::static_pointer_cast<ValueNode>(node);
        const std::string &suffix = value->getLiteralSuffix();
        if (suffix.size() > 1 && suffix != "usize" && suffix != "u64" && suffix != "i64") {
            int bits = atoi(suffix.c_str() + 1);
            int64_t intValue = value->getIntValue();
            bool fits;
            if (suffix[0] == 'u') {
                fits = static_cast<uint64_t>(intValue) <= (uint64_t(1) << bits) - 1;
            } else {
                fits = intValue >= -(int64_t(1) << (bits - 1)) &&
                       intValue <= (int64_t(1) << (bits - 1)) - 1;
            }
            if (!fits) {
                LangError newError;
                newError.type = LangError::InvalidLiteral;
                newError.errorTokens = {value->toText(0, 2, false),
                                        "The value does not fit in " + value->getLiteralType() + "."};
                node->copyLocationTo(newError);
                parseErrors.push_back(newError);
            }
        }
    }
    for (const auto &child : node->getChildren()) {
        checkLiteralRanges(child);
    }
}

AST *parse(const char *filename, const char*sourceFilename){
    FILE * file;
    AST *ast = NULL;
    if (sourceFilename == nullptr) {
        sourceFilename = filename;
    }

    char *lc;
    if (!(lc =setlocale (LC_ALL, "C"))) {
        COUT << "Error C setting locale.";
    }

    parseErrors.clear();
    parseComments.clear();
    file = fopen(filename, "r");

    if (!file){
        LangError newError;
        newError.type = LangError::SystemError;
        newError.errorTokens.push_back(std::strerror(errno));
        newError.errorTokens.push_back(std::string(filename));
        newError.lineNumber = yylineno;
        parseErrors.push_back(newError);
        COUT << "Can't open " << filename << ENDL;;
        return NULL;
    }

    currentFile = sourceFilename;

    COUT << "Analysing: " << filename << ENDL;
    COUT << "===========" << ENDL;

    tree_head = new AST;
    tree_head->setFilenames(sourceFilename, filename);
    yyin = file;
    yyrestart(file);
    yylineno = 1;
    yycolumn = 1;
    yyparse();
    fclose(file);
    for (const auto &child : tree_head->getChildren()) {
        checkLiteralRanges(child);
    }

    if (parseErrors.size() > 0) {
        COUT << ENDL << "Number of Errors: " << parseErrors.size() << ENDL;
        delete tree_head;
        return NULL;
    }
    propagateFilenames(tree_head, sourceFilename, filename);
    ast = tree_head;
    COUT << "Completed Analysing: " << filename << ENDL;
    return ast;
}

