%code {
/*
 * Koshary - Parser (CMP(N)403)
 *
 * Phase 1: complete lexer + parser (zero shift/reduce or reduce/reduce conflicts).
 * Phase 2: self-contained compiler in src/lexer.l + src/parser.y (no extra .c/.h).
 *
 * Team ownership sections in this file:
 *   [SHARED]  - Locked structs, enums, %union, helper prototypes (Peter Day 1)
 *   [PETER]   - Symbol table, nested scopes, unused-var warnings, print_symtab, main()
 *   [SEIF]    - Quadruple engine & core-language quadruple actions (+ int->float bonus)
 *   [YASSIN]  - Class/object semantic checks, class/object quads (+ ctor/access bonus)
 *   [YOUSSEF] - Syntax error recovery rules & core semantic checks (+ bonus checks)
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdarg.h>

extern int yylex(void);
extern int yylineno;
extern char *yytext;
extern FILE *yyin;
extern int lex_errors;

void yyerror(const char *s);
int syntax_errors = 0;

/* ============================================================================
 * [PETER] Symbol Table, Scope & Driver Data Structures
 * ============================================================================ */

/* ---------- Diagnostic collector ([YOUSSEF] / shared) ---------- */
typedef struct DiagMsg {
    int             is_warning;
    int             line;
    char           *text;
    struct DiagMsg *next;
} DiagMsg;

static DiagMsg *syntax_msgs_head = NULL, *syntax_msgs_tail = NULL;
static DiagMsg *sem_msgs_head    = NULL, *sem_msgs_tail    = NULL;
int semantic_errors   = 0;
int semantic_warnings = 0;

/* ---------- Quadruple buffer ([SEIF] extends actions & control flow) ---------- */
typedef struct Quad {
    char *op;
    char *arg1;
    char *arg2;
    char *res;
} Quad;

static Quad *quads      = NULL;
static int   quad_count = 0;
static int   quad_cap   = 0;
static int   temp_count = 0;
static int   label_count = 0;

/* ---------- Symbol table global state ([PETER]) ---------- */
static Scope  *global_scope     = NULL;
static Scope  *current_scope    = NULL;
static Scope  *all_scopes_head  = NULL;
static Scope  *all_scopes_tail  = NULL;
static int     next_scope_id    = 0;
static int     block_counter    = 0;

static Symbol *class_stack[64];
static int     class_top        = 0;
static Symbol *current_class    = NULL;
static Symbol *current_func     = NULL;

static int     aux_scope_counter = 0;
static TypeInfo pending_decl_type;

/* ---------- Utility helpers ---------- */
static char *xstrdup(const char *s) {
    if (!s) return NULL;
    size_t len = strlen(s);
    char *copy = (char *)malloc(len + 1);
    if (!copy) {
        fprintf(stderr, "Fatal: out of memory\n");
        exit(3);
    }
    memcpy(copy, s, len + 1);
    return copy;
}

static void *xcalloc(size_t n, size_t size) {
    void *p = calloc(n, size);
    if (!p) {
        fprintf(stderr, "Fatal: out of memory\n");
        exit(3);
    }
    return p;
}

static void diag_append(DiagMsg **head, DiagMsg **tail, int is_warning, int line, const char *text) {
    DiagMsg *m = (DiagMsg *)xcalloc(1, sizeof(DiagMsg));
    m->is_warning = is_warning;
    m->line = line;
    m->text = xstrdup(text);
    if (!*head) *head = *tail = m;
    else { (*tail)->next = m; *tail = m; }
}

void record_lex_error(int line, const char *message) {
    char buf[512];
    snprintf(buf, sizeof(buf), LEXICAL_ERROR_PREFIX " (line %d): %s", line, message);
    diag_append(&syntax_msgs_head, &syntax_msgs_tail, 0, line, buf);
    fprintf(stderr, "%s\n", buf);
}

void sem_error(int line, const char *fmt, ...) {
    char buf[512];
    va_list ap;
    va_start(ap, fmt);
    vsnprintf(buf, sizeof(buf), fmt, ap);
    va_end(ap);

    diag_append(&sem_msgs_head, &sem_msgs_tail, 0, line, buf);
    fprintf(stderr, SEMANTIC_ERROR_PREFIX " (line %d): %s\n", line, buf);
    semantic_errors++;
}

void sem_warning(int line, const char *fmt, ...) {
    char buf[512];
    va_list ap;
    va_start(ap, fmt);
    vsnprintf(buf, sizeof(buf), fmt, ap);
    va_end(ap);

    diag_append(&sem_msgs_head, &sem_msgs_tail, 1, line, buf);
    semantic_warnings++;
}

/* ---------- Quadruple API ([SEIF] uses/extends these) ---------- */
static void ensure_quad_cap(void) {
    if (quad_count < quad_cap) return;
    quad_cap = (quad_cap == 0) ? 128 : quad_cap * 2;
    quads = (Quad *)realloc(quads, (size_t)quad_cap * sizeof(Quad));
    if (!quads) {
        fprintf(stderr, "Fatal: out of memory\n");
        exit(3);
    }
}

static Quad make_quad(const char *op, const char *arg1, const char *arg2, const char *res) {
    return (Quad){ xstrdup(op ? op : ""), xstrdup(arg1 ? arg1 : "-"),
                   xstrdup(arg2 ? arg2 : "-"), xstrdup(res ? res : "-") };
}

int emit(const char *op, const char *arg1, const char *arg2, const char *res) {
    ensure_quad_cap();
    quads[quad_count] = make_quad(op, arg1, arg2, res);
    return quad_count++;
}

int emit_at(int index, const char *op, const char *arg1, const char *arg2, const char *res) {
    if (index < 0 || index >= quad_count) return -1;
    /* A caller may reuse operands from the row being patched. */
    Quad old = quads[index];
    quads[index] = make_quad(op, arg1, arg2, res);
    free(old.op);
    free(old.arg1);
    free(old.arg2);
    free(old.res);
    return index;
}

void patch_result(int index, const char *res) {
    if (index < 0 || index >= quad_count) return;
    char *old = quads[index].res;
    quads[index].res = xstrdup(res ? res : "-");
    free(old);
}

int next_quad(void) {
    return quad_count;
}

char *new_temp(void) {
    char buf[32];
    snprintf(buf, sizeof(buf), "t%d", temp_count++);
    return xstrdup(buf);
}

char *new_label(void) {
    char buf[32];
    snprintf(buf, sizeof(buf), "L%d", label_count++);
    return xstrdup(buf);
}

void print_quads(void) {
    printf("\n========== QUADRUPLES ==========\n");
    if (quad_count == 0) {
        printf("(no quadruples generated yet)\n");
        return;
    }
    printf("%-5s %-16s %-16s %-16s %-16s\n", "#", "OP", "ARG1", "ARG2", "RESULT");
    printf("-------------------------------------------------------------------------\n");
    for (int i = 0; i < quad_count; i++) {
        printf("%-5d %-16s %-16s %-16s %-16s\n",
               i, quads[i].op, quads[i].arg1, quads[i].arg2, quads[i].res);
    }
}

/* ---------- String helpers ---------- */
const char *datatype_str(DataType kind) {
    switch (kind) {
        case TYPE_INT:    return "rakam";
        case TYPE_FLOAT:  return "kasr";
        case TYPE_CHAR:   return "harf";
        case TYPE_STRING: return "kalam";
        case TYPE_BOOL:   return "ah_la";
        case TYPE_VOID:   return "wala_haga";
        case TYPE_OBJECT: return "object";
        case TYPE_NULL:   return "fady";
        case TYPE_ERROR:  return "<error>";
        default:          return "<unknown>";
    }
}

const char *typeinfo_str(TypeInfo t, char *buf, size_t n) {
    const char *base = (t.kind == TYPE_OBJECT && t.class_name)
                       ? t.class_name
                       : datatype_str(t.kind);
    if (t.is_array)
        snprintf(buf, n, "%s[]", base);
    else
        snprintf(buf, n, "%s", base);
    return buf;
}

const char *symkind_str(SymKind k) {
    switch (k) {
        case SYM_VAR:    return "var";
        case SYM_CONST:  return "const";
        case SYM_ARRAY:  return "array";
        case SYM_FUNC:   return "func";
        case SYM_CLASS:  return "class";
        case SYM_ATTR:   return "attr";
        case SYM_METHOD: return "method";
        case SYM_CTOR:   return "ctor";
        case SYM_OBJECT: return "object";
        case SYM_PARAM:  return "param";
        default:         return "?";
    }
}

const char *scopekind_str(ScopeKind k) {
    switch (k) {
        case SCOPE_GLOBAL: return "global";
        case SCOPE_CLASS:  return "class";
        case SCOPE_FUNC:   return "func";
        case SCOPE_METHOD: return "method";
        case SCOPE_CTOR:   return "ctor";
        case SCOPE_BLOCK:  return "block";
        case SCOPE_LOOP:   return "loop";
        case SCOPE_SWITCH: return "switch";
        default:           return "?";
    }
}

const char *access_str(AccessMod a) {
    switch (a) {
        case ACCESS_PUBLIC:  return "makshoof";
        case ACCESS_PRIVATE: return "serri";
        default:             return "default";
    }
}

/* ---------- Type & AST-fragment builders ---------- */
TypeInfo make_type(DataType kind, const char *class_name, int is_array) {
    TypeInfo t;
    t.kind = kind;
    t.class_name = xstrdup(class_name);
    t.is_array = is_array;
    return t;
}

ExprInfo make_expr(DataType type, const char *class_name, const char *place, int line) {
    ExprInfo e;
    memset(&e, 0, sizeof(e));
    e.type = type;
    e.class_name = xstrdup(class_name);
    e.place = xstrdup(place);
    e.line = line;
    return e;
}

ArgList *arg_list_create(void) {
    return (ArgList *)xcalloc(1, sizeof(ArgList));
}

ArgList *arg_list_append(ArgList *list, ExprInfo info) {
    if (!list) list = arg_list_create();
    ArgNode *node = (ArgNode *)xcalloc(1, sizeof(ArgNode));
    node->info = info;
    if (!list->head) list->head = list->tail = node;
    else { list->tail->next = node; list->tail = node; }
    list->count++;
    return list;
}

DeclItem *decl_item_create(const char *name, int line, int is_array, int array_size,
                           int has_init, ExprInfo init_expr, ArgList *init_args) {
    DeclItem *d = (DeclItem *)xcalloc(1, sizeof(DeclItem));
    d->name       = xstrdup(name);
    d->line       = line;
    d->is_array   = is_array;
    d->array_size = array_size;
    d->has_init   = has_init;
    d->init_expr  = init_expr;
    d->init_args  = init_args;
    return d;
}

DeclList *decl_list_append(DeclList *list, DeclItem *item) {
    if (!list) list = (DeclList *)xcalloc(1, sizeof(DeclList));
    if (!list->head) list->head = list->tail = item;
    else { list->tail->next = item; list->tail = item; }
    return list;
}

SymListNode *sym_list_append(SymListNode *head, Symbol *s) {
    SymListNode *node = (SymListNode *)xcalloc(1, sizeof(SymListNode));
    node->sym = s;
    if (!head) return node;
    SymListNode *cur = head;
    while (cur->next) cur = cur->next;
    cur->next = node;
    return head;
}

/* ---------- Scope & Symbol Table API ([PETER]) ---------- */
Scope *scope_push(const char *name, ScopeKind kind) {
    Scope *sc = (Scope *)xcalloc(1, sizeof(Scope));
    sc->id     = next_scope_id++;
    sc->kind   = kind;
    sc->name   = xstrdup(name ? name : scopekind_str(kind));
    sc->parent = current_scope;
    sc->depth  = current_scope ? current_scope->depth + 1 : 0;

    if (!all_scopes_head) all_scopes_head = all_scopes_tail = sc;
    else { all_scopes_tail->next_all = sc; all_scopes_tail = sc; }

    current_scope = sc;
    return sc;
}

Scope *scope_pop(void) {
    Scope *popped = current_scope;
    if (current_scope && current_scope != global_scope) {
        current_scope = current_scope->parent;
    }
    return popped;
}

void symtab_init(void) {
    if (global_scope) return;
    global_scope = scope_push("global", SCOPE_GLOBAL);
}

void block_enter(void) {
    char name[64];
    snprintf(name, sizeof(name), "block#%d", ++block_counter);
    scope_push(name, SCOPE_BLOCK);
}

void block_exit(void) {
    scope_pop();
}

/* while / repeat / for / switch scopes. The name carries a unique number
 * so nested loops stay distinguishable in print_symtab. */
Scope *push_aux_scope(ScopeKind kind, const char *prefix) {
    char name[64];
    snprintf(name, sizeof(name), "%s#%d", prefix, ++aux_scope_counter);
    return scope_push(name, kind);
}

Scope *sym_current_scope(void) { return current_scope; }
Symbol *sym_current_class(void) { return current_class; }
Symbol *sym_current_func(void) { return current_func; }

int sym_within_scope(ScopeKind kind) {
    for (Scope *sc = current_scope; sc; sc = sc->parent)
        if (sc->kind == kind) return 1;
    return 0;
}

Symbol *sym_lookup_in(Scope *scope, const char *name) {
    if (!scope || !name) return NULL;
    for (Symbol *s = scope->symbols; s; s = s->next) {
        if (strcmp(s->name, name) == 0) return s;
    }
    return NULL;
}

Symbol *sym_lookup_current(const char *name) {
    return sym_lookup_in(current_scope, name);
}

Symbol *sym_lookup(const char *name) {
    if (!name) return NULL;
    for (Scope *sc = current_scope; sc; sc = sc->parent) {
        Symbol *s = sym_lookup_in(sc, name);
        if (s) return s;
    }
    return NULL;
}

Symbol *sym_lookup_class(const char *class_name) {
    if (!class_name) return NULL;
    for (Scope *sc = current_scope; sc; sc = sc->parent) {
        for (Symbol *s = sc->symbols; s; s = s->next) {
            if (s->kind == SYM_CLASS && strcmp(s->name, class_name) == 0)
                return s;
        }
    }
    return NULL;
}

Symbol *sym_lookup_member(const char *class_name, const char *member_name) {
    Symbol *cls = sym_lookup_class(class_name);
    if (!cls || !cls->member_scope) return NULL;
    return sym_lookup_in(cls->member_scope, member_name);
}

void sym_mark_init(Symbol *s) {
    if (s) s->is_initialized = 1;
}

Symbol *sym_insert(Scope *scope, const char *name, SymKind kind, TypeInfo type, int line) {
    if (!scope) scope = current_scope ? current_scope : global_scope;
    Symbol *s = (Symbol *)xcalloc(1, sizeof(Symbol));
    s->name      = xstrdup(name);
    s->kind      = kind;
    s->type      = make_type(type.kind, type.class_name, type.is_array);
    s->scope_id  = scope->id;
    s->line_decl = line;
    s->is_const  = (kind == SYM_CONST);
    s->is_param  = (kind == SYM_PARAM);
    s->access    = ACCESS_DEFAULT;

    if (!scope->symbols) scope->symbols = scope->symbols_tail = s;
    else { scope->symbols_tail->next = s; scope->symbols_tail = s; }
    return s;
}

/* Insert one declarator as soon as it is reduced, so a later initializer in
 * the same list (`rakam x = 1, z = x + 2`) can already see `x`.
 * The type production records pending_decl_type before the list starts. */
static void bind_decl_symbol(DeclItem *d) {
    if (!d) return;
    TypeInfo ti = make_type(pending_decl_type.kind, pending_decl_type.class_name, d->is_array);
    SymKind kind = d->is_array ? SYM_ARRAY
                 : (pending_decl_type.kind == TYPE_OBJECT ? SYM_OBJECT : SYM_VAR);
    Symbol *s = sym_insert(current_scope, d->name, kind, ti, d->line);
    if (d->is_array) s->array_size = d->array_size;
    if (d->has_init) sym_mark_init(s);
    d->sym = s;
}

void sym_add_param(Symbol *fn, const char *name, TypeInfo type, int is_array, int line) {
    TypeInfo ptype = make_type(type.kind, type.class_name, is_array);
    Symbol *ps = sym_insert(current_scope, name, SYM_PARAM, ptype, line);
    ps->is_initialized = 1;
    ps->is_param = 1;
    if (is_array) ps->array_size = -1;

    if (!fn) return;
    ParamInfo *p = (ParamInfo *)xcalloc(1, sizeof(ParamInfo));
    p->name = xstrdup(name);
    p->type = make_type(type.kind, type.class_name, is_array);
    p->is_array = is_array;

    if (!fn->params) fn->params = p;
    else {
        ParamInfo *cur = fn->params;
        while (cur->next) cur = cur->next;
        cur->next = p;
    }
    fn->param_count++;
}

void sym_mark_used(Symbol *s) {
    if (s) s->is_used = 1;
}

Symbol *sym_enter_class(const char *name, int line) {
    /* [YASSIN]: check duplicate class declaration here using sym_lookup_current(name) */
    Symbol *cls = sym_insert(current_scope, name, SYM_CLASS,
                             make_type(TYPE_OBJECT, name, 0), line);
    cls->is_initialized = 1;

    char sname[128];
    snprintf(sname, sizeof(sname), "class:%s", name);
    cls->member_scope = scope_push(sname, SCOPE_CLASS);

    if (class_top < 64) class_stack[class_top++] = cls;
    current_class = cls;
    return cls;
}

void sym_exit_class(void) {
    scope_pop();
    if (class_top > 0) class_top--;
    current_class = (class_top > 0) ? class_stack[class_top - 1] : NULL;
}

Symbol *sym_begin_func(const char *name, TypeInfo ret_type, int line,
                       int is_ctor, AccessMod access) {
    SymKind kind = is_ctor ? SYM_CTOR : (current_class ? SYM_METHOD : SYM_FUNC);
    TypeInfo ftype = is_ctor
                     ? make_type(TYPE_OBJECT, current_class ? current_class->name : name, 0)
                     : ret_type;

    Symbol *fn = sym_insert(current_scope, name, kind, ftype, line);
    fn->access = access;
    fn->is_initialized = 1;

    char sname[160];
    if (current_class)
        snprintf(sname, sizeof(sname), "%s:%s.%s", symkind_str(kind), current_class->name, name);
    else
        snprintf(sname, sizeof(sname), "%s:%s", symkind_str(kind), name);

    ScopeKind sk = is_ctor ? SCOPE_CTOR : (current_class ? SCOPE_METHOD : SCOPE_FUNC);
    scope_push(sname, sk);
    current_func = fn;
    return fn;
}

void sym_end_func(void) {
    scope_pop();
    current_func = NULL;
}

/* [PETER]: Unused-variable check across every scope (reported as warnings). */
void check_unused_symbols(void) {
    for (Scope *sc = all_scopes_head; sc; sc = sc->next_all) {
        for (Symbol *s = sc->symbols; s; s = s->next) {
            if ((s->kind == SYM_VAR || s->kind == SYM_CONST ||
                 s->kind == SYM_ARRAY || s->kind == SYM_OBJECT ||
                 s->kind == SYM_ATTR || s->kind == SYM_PARAM) &&
                !s->is_used) {
                sem_warning(s->line_decl, "unused %s '%s' in scope '%s'",
                            symkind_str(s->kind), s->name, sc->name);
            }
        }
    }
}

void print_symtab(void) {
    printf("\n========== SYMBOL TABLE ==========\n");
    if (!all_scopes_head) {
        printf("(empty)\n");
        return;
    }

    for (Scope *sc = all_scopes_head; sc; sc = sc->next_all) {
        printf("\n[Scope #%d | kind=%s | name=%s | depth=%d | parent=",
               sc->id, scopekind_str(sc->kind), sc->name, sc->depth);
        if (sc->parent) printf("#%d %s", sc->parent->id, sc->parent->name);
        else printf("none");
        printf("]\n");
        if (!sc->symbols) {
            printf("  (no symbols)\n");
            continue;
        }
        printf("  %-16s %-8s %-14s %-6s %-5s %-5s %-9s %-6s %-5s %-5s %s\n",
               "NAME", "KIND", "TYPE", "CONST", "INIT", "USED", "ACCESS", "ARR", "LINE", "SID", "PARAMS");
        printf("  ------------------------------------------------------------------------------------------------------\n");
        for (Symbol *s = sc->symbols; s; s = s->next) {
            const char *base = s->type.class_name ? s->type.class_name : datatype_str(s->type.kind);
            char arr_str[16] = "-", suffix[20] = "";
            if (s->type.is_array) {
                if (s->array_size < 0) {
                    strcpy(arr_str, "[]");
                    strcpy(suffix, "[]");
                } else {
                    snprintf(arr_str, sizeof(arr_str), "%d", s->array_size);
                    snprintf(suffix, sizeof(suffix), "[%s]", arr_str);
                }
            }

            printf("  %-16s %-8s ", s->name, symkind_str(s->kind));
            int width = printf("%s%s", base, suffix);
            printf("%*s %-6s %-5s %-5s %-9s %-6s %-5d %-5d ",
                   width < 14 ? 14 - width : 0, "",
                   s->is_const ? "yes" : "no",
                   s->is_initialized ? "yes" : "no",
                   s->is_used ? "yes" : "no",
                   access_str(s->access_mod),
                   arr_str,
                   s->line_decl,
                   s->scope_id);
            if (s->kind == SYM_FUNC || s->kind == SYM_METHOD || s->kind == SYM_CTOR) {
                if (!s->params) printf("(none)");
                for (ParamInfo *p = s->params; p; p = p->next) {
                    const char *base = p->type.class_name ? p->type.class_name : datatype_str(p->type.kind);
                    printf("%s%s%s %s", p == s->params ? "" : ", ", base, p->is_array ? "[]" : "", p->name);
                }
            } else if (s->member_scope) {
                printf("member_scope=#%d", s->member_scope->id);
            } else {
                printf("-");
            }
            putchar('\n');
        }
    }
}

void print_syntax_report(void) {
    printf("\n========== SYNTAX ERRORS ==========\n");
    if (!syntax_msgs_head) {
        printf("(none)\n");
        return;
    }
    for (DiagMsg *m = syntax_msgs_head; m; m = m->next) {
        printf("  %s\n", m->text);
    }
}

void print_semantic_report(void) {
    printf("\n========== SEMANTIC ERRORS & WARNINGS ==========\n");
    if (!sem_msgs_head) {
        printf("(none)\n");
        return;
    }
    for (DiagMsg *m = sem_msgs_head; m; m = m->next) {
        printf("  [%s] line %d: %s\n",
               m->is_warning ? "WARNING" : "ERROR", m->line, m->text);
    }
}
}

%define parse.error verbose
%expect 0
%locations

/*
 * [SHARED] Types & user-facing message macros exposed in parser.tab.h
 * before YYSTYPE and the unqualified %code implementation,
 * so lexer.l, the prologue, grammar actions, and epilogue all see them.
 * Must use standard C types only.
 */
%code requires {
#define SUCCESS_MESSAGE         "Tamam ya basha! Eshta w fol 3alek ✔"
#define FAILURE_MESSAGE         "Mesh tamam ya basha ✘"
#define LEXICAL_ERROR_PREFIX    "Harf gharib: eh dah ya negm?"
#define SYNTAX_ERROR_PREFIX     "Ya3ni eh ya coach? Fahemny"
#define SEMANTIC_ERROR_PREFIX   "Ghalat ya m3allem"

typedef enum {
    TYPE_UNKNOWN = 0,
    TYPE_INT,
    TYPE_FLOAT,
    TYPE_CHAR,
    TYPE_STRING,
    TYPE_BOOL,
    TYPE_VOID,
    TYPE_OBJECT,
    TYPE_NULL,
    TYPE_ERROR
} DataType;

typedef enum {
    SYM_VAR = 0,
    SYM_CONST,
    SYM_ARRAY,
    SYM_FUNC,
    SYM_CLASS,
    SYM_ATTR,
    SYM_METHOD,
    SYM_CTOR,
    SYM_OBJECT,
    SYM_PARAM
} SymKind;

typedef enum {
    SCOPE_GLOBAL = 0,
    SCOPE_CLASS,
    SCOPE_FUNC,
    SCOPE_METHOD,
    SCOPE_CTOR,
    SCOPE_BLOCK,
    SCOPE_LOOP,
    SCOPE_SWITCH
} ScopeKind;

typedef enum {
    ACCESS_DEFAULT = 0,
    ACCESS_PUBLIC,
    ACCESS_PRIVATE
} AccessMod;

typedef struct TypeInfo {
    DataType kind;
    char    *class_name;   /* non-NULL when kind == TYPE_OBJECT */
    int      is_array;
} TypeInfo;

typedef struct ParamInfo {
    char             *name;
    TypeInfo          type;
    int               is_array;
    struct ParamInfo *next;
} ParamInfo;

typedef struct Scope Scope;

typedef struct Symbol {
    char          *name;
    SymKind        kind;
    TypeInfo       type;
    int            scope_id;
    int            line_decl;
    int            is_const;
    int            is_initialized;
    int            is_used;
    int            is_param;
    int            array_size;     /* >0 for fixed array, -1 for unsized param */
    union {
        AccessMod access_mod;
        AccessMod access;          /* existing grammar actions use this spelling */
    };
    ParamInfo     *params;         /* SYM_FUNC / SYM_METHOD / SYM_CTOR */
    int            param_count;
    Scope         *member_scope;   /* SYM_CLASS -> scope holding attrs/methods/ctors */
    struct Symbol *next;
} Symbol;

struct Scope {
    int           id;
    ScopeKind     kind;
    char         *name;
    int           depth;
    Scope        *parent;
    Symbol       *symbols;
    Symbol       *symbols_tail;
    struct Scope *next_all;        /* preserves every scope for print_symtab() */
};

typedef struct ExprInfo {
    DataType type;
    char    *class_name;
    int      is_array;
    char    *place;        /* temp / var / literal name ([SEIF] & [YASSIN]) */
    int      is_lvalue;
    int      is_const_val;
    int      ival;
    double   fval;
    char    *sval;
    char    *base_obj;     /* object place/name for obj.attr / obj.m() ([YASSIN]) */
    char    *member_name;  /* attr/method name for dot access ([YASSIN]) */
    int      line;
    Symbol  *sym;          /* resolved declaration, if any */
} ExprInfo;

typedef struct ArgNode {
    ExprInfo        info;
    struct ArgNode *next;
} ArgNode;

typedef struct ArgList {
    ArgNode *head;
    ArgNode *tail;
    int      count;
} ArgList;

typedef struct DeclItem {
    char            *name;
    int              line;
    int              is_array;
    int              array_size;
    int              has_init;
    ExprInfo         init_expr;
    ArgList         *init_args;
    Symbol          *sym;          /* Symbol* filled when the declarator is bound */
    struct DeclItem *next;
} DeclItem;

typedef struct DeclList {
    DeclItem *head;
    DeclItem *tail;
} DeclList;

typedef struct SymListNode {
    Symbol             *sym;
    struct SymListNode *next;
} SymListNode;
}

%code provides {
/* The generated header is the only interface needed by the scanner. */
void symtab_init(void);
Scope *scope_push(const char *name, ScopeKind kind);
Scope *scope_pop(void);
Scope *sym_current_scope(void);
Symbol *sym_current_class(void);
Symbol *sym_current_func(void);
int sym_within_scope(ScopeKind kind);
Symbol *sym_lookup_in(Scope *scope, const char *name);
Symbol *sym_lookup_current(const char *name);
Symbol *sym_lookup(const char *name);
Symbol *sym_lookup_class(const char *class_name);
Symbol *sym_lookup_member(const char *class_name, const char *member_name);
Symbol *sym_insert(Scope *scope, const char *name, SymKind kind, TypeInfo type, int line);
void sym_mark_init(Symbol *s);
void sym_mark_used(Symbol *s);
void check_unused_symbols(void);
void print_symtab(void);

/* Quads are zero-based. emit appends, emit_at replaces a previously emitted
 * row (-1 if absent), and patch_result updates only its result field. */
int emit(const char *op, const char *arg1, const char *arg2, const char *res);
int emit_at(int index, const char *op, const char *arg1, const char *arg2, const char *res);
void patch_result(int index, const char *res);
int next_quad(void);
char *new_temp(void);
char *new_label(void);
void sem_error(int line, const char *fmt, ...);
void sem_warning(int line, const char *fmt, ...);
void record_lex_error(int line, const char *message);
}

%union {
    int          ival;
    double       fval;
    int          bval;
    char        *sval;
    TypeInfo     tinfo;
    ExprInfo     einfo;
    ArgList     *alist;
    DeclItem    *ditem;
    DeclList    *dlist;
    SymListNode *slist;
    Symbol      *sym;
    Scope       *scope;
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

/* ---------- nonterminal types ---------- */
%type <tinfo> type
%type <ival>  access_opt
%type <ditem> decl_item
%type <dlist> decl_list
%type <slist> var_decl
%type <einfo> expr postfix_expr literal case_label expr_opt
%type <alist> arg_list arg_list_opt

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
    : INT         { $$ = pending_decl_type = make_type(TYPE_INT,    NULL, 0); }
    | FLOAT       { $$ = pending_decl_type = make_type(TYPE_FLOAT,  NULL, 0); }
    | CHAR        { $$ = pending_decl_type = make_type(TYPE_CHAR,   NULL, 0); }
    | STRING      { $$ = pending_decl_type = make_type(TYPE_STRING, NULL, 0); }
    | BOOL        { $$ = pending_decl_type = make_type(TYPE_BOOL,   NULL, 0); }
    | VOID        { $$ = pending_decl_type = make_type(TYPE_VOID,   NULL, 0); }
    | IDENTIFIER  {
        /* Class name used as a type. Also stashed for decl_item binding. */
        Symbol *cls = sym_lookup_class($1);
        if (cls) sym_mark_used(cls);
        $$ = pending_decl_type = make_type(TYPE_OBJECT, $1, 0);
    }
    ;

/* ================= declarations ================= */

/*
 * [PETER]: Each decl_item inserts itself (see bind_decl_symbol) as soon as it
 * reduces, then var_decl returns that Symbol list so
 * `member : access_opt var_decl` can retag them as SYM_ATTR + AccessMod.
 * Earlier names in `rakam x = 1, z = x + 2` are already in scope for `z`.
 * [YOUSSEF]: Redeclaration / type-compatibility checks belong on decl_item
 *   (the symbol is inserted there) or immediately after bind_decl_symbol.
 * [SEIF]: Emit ASSIGN / array-init quadruples for items with has_init.
 * [YASSIN]: When the declarator's type kind is TYPE_OBJECT, verify the class exists.
 */
var_decl
    : type decl_list ';' {
        SymListNode *syms = NULL;
        for (DeclItem *d = $2 ? $2->head : NULL; d; d = d->next) {
            if (d->sym) syms = sym_list_append(syms, (Symbol *)d->sym);
        }
        $$ = syms;
    }
    ;

decl_list
    : decl_item               { $$ = decl_list_append(NULL, $1); }
    | decl_list ',' decl_item { $$ = decl_list_append($1, $3); }
    ;

decl_item
    : IDENTIFIER {
        $$ = decl_item_create($1, @1.first_line, 0, 0, 0,
                              make_expr(TYPE_UNKNOWN, NULL, NULL, @1.first_line), NULL);
        bind_decl_symbol($$);
    }
    | IDENTIFIER '=' expr {
        $$ = decl_item_create($1, @1.first_line, 0, 0, 1, $3, NULL);
        bind_decl_symbol($$);
    }
    | IDENTIFIER '[' INT_LITERAL ']' {
        $$ = decl_item_create($1, @1.first_line, 1, $3, 0,
                              make_expr(TYPE_UNKNOWN, NULL, NULL, @1.first_line), NULL);
        bind_decl_symbol($$);
    }
    | IDENTIFIER '[' INT_LITERAL ']' '=' '{' arg_list '}' {
        $$ = decl_item_create($1, @1.first_line, 1, $3, 1,
                              make_expr(TYPE_UNKNOWN, NULL, NULL, @1.first_line), $7);
        bind_decl_symbol($$);
    }
    ;

const_decl
    : CONST type IDENTIFIER '=' expr ';' {
        /* [YOUSSEF]: check redeclaration & init type compatibility */
        /* [SEIF]: emit ASSIGN for constant */
        Symbol *s = sym_insert(current_scope, $3, SYM_CONST, $2, @3.first_line);
        s->is_const = 1;
        sym_mark_init(s);
    }
    ;

/* ================= functions ================= */

func_decl
    : type IDENTIFIER '('
      {
          /* [YOUSSEF]: check duplicate function in current scope */
          /* [SEIF]: emit FUNC_BEGIN */
          sym_begin_func($2, $1, @2.first_line, 0, ACCESS_DEFAULT);
      }
      param_list_opt ')' block
      {
          /* [SEIF]: emit FUNC_END */
          sym_end_func();
      }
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
    : type IDENTIFIER {
        sym_add_param(current_func, $2, $1, 0, @2.first_line);
    }
    | type IDENTIFIER '[' ']' {
        sym_add_param(current_func, $2, $1, 1, @2.first_line);
    }
    ;

/* ================= classes ================= */

class_decl
    : CLASS IDENTIFIER '{'
      {
          /* [YASSIN]: duplicate class check + CLASS_BEGIN quad */
          sym_enter_class($2, @2.first_line);
      }
      member_list '}'
      {
          /* [YASSIN]: CLASS_END quad */
          sym_exit_class();
      }
    ;

member_list
    : /* empty */
    | member_list member
    ;

member
    : access_opt var_decl {
        /* [PETER]: Tag every symbol from var_decl as a class attribute + access mod. */
        for (SymListNode *n = $2; n; n = n->next) {
            Symbol *s = (Symbol *)n->sym;
            if (s) {
                s->kind = SYM_ATTR;
                s->access = (AccessMod)$1;
            }
        }
    }
    | access_opt type IDENTIFIER '('
      {
          /* [YASSIN]: duplicate method check + METHOD_BEGIN quad */
          sym_begin_func($3, $2, @3.first_line, 0, (AccessMod)$1);
      }
      param_list_opt ')' block
      {
          /* [YASSIN]: METHOD_END quad */
          sym_end_func();
      }
    | access_opt IDENTIFIER '('
      {
          /* [YASSIN]: bonus ctor checks (name matches class) + CTOR_BEGIN quad */
          sym_begin_func($2, make_type(TYPE_VOID, NULL, 0), @2.first_line, 1, (AccessMod)$1);
      }
      param_list_opt ')' block
      {
          /* [YASSIN]: CTOR_END quad */
          sym_end_func();
      }
    ;

access_opt
    : /* empty */  { $$ = ACCESS_DEFAULT; }
    | PUBLIC       { $$ = ACCESS_PUBLIC; }
    | PRIVATE      { $$ = ACCESS_PRIVATE; }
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
    | BREAK ';'                                 /* [YOUSSEF] loop/switch check; [SEIF] JMP */
    | CONTINUE ';'                              /* [YOUSSEF] loop check; [SEIF] JMP */
    | RETURN ';'                                /* [YOUSSEF] func/void check; [SEIF] RET */
    | RETURN expr ';'                           /* [YOUSSEF] func/ret-type check; [SEIF] RET */
    | PRINT '(' expr ')' ';'                    /* [SEIF] PRINT quad */
    | INPUT '(' postfix_expr ')' ';' {          /* [YOUSSEF] lvalue check; [SEIF] INPUT quad */
        if ($3.sym) sym_mark_init((Symbol *)$3.sym);
    }
    | ';'                                       /* empty statement */
    ;

block
    : '{' { block_enter(); } stmt_list '}' { block_exit(); }
    ;

stmt_list
    : /* empty */
    | stmt_list statement
    ;

/* [YOUSSEF]: lvalue/const/type checks. [SEIF]/[YASSIN]: ASSIGN / SET_ATTR / ARR_STORE quads. */
assignment
    : postfix_expr '=' expr {
        if ($1.sym) sym_mark_init((Symbol *)$1.sym);
    }
    | postfix_expr ADD_ASSIGN expr {
        if ($1.sym) { sym_mark_used((Symbol *)$1.sym); sym_mark_init((Symbol *)$1.sym); }
    }
    | postfix_expr SUB_ASSIGN expr {
        if ($1.sym) { sym_mark_used((Symbol *)$1.sym); sym_mark_init((Symbol *)$1.sym); }
    }
    | postfix_expr MUL_ASSIGN expr {
        if ($1.sym) { sym_mark_used((Symbol *)$1.sym); sym_mark_init((Symbol *)$1.sym); }
    }
    | postfix_expr DIV_ASSIGN expr {
        if ($1.sym) { sym_mark_used((Symbol *)$1.sym); sym_mark_init((Symbol *)$1.sym); }
    }
    | postfix_expr MOD_ASSIGN expr {
        if ($1.sym) { sym_mark_used((Symbol *)$1.sym); sym_mark_init((Symbol *)$1.sym); }
    }
    | postfix_expr INC {
        if ($1.sym) { sym_mark_used((Symbol *)$1.sym); sym_mark_init((Symbol *)$1.sym); }
    }
    | postfix_expr DEC {
        if ($1.sym) { sym_mark_used((Symbol *)$1.sym); sym_mark_init((Symbol *)$1.sym); }
    }
    | INC postfix_expr {
        if ($2.sym) { sym_mark_used((Symbol *)$2.sym); sym_mark_init((Symbol *)$2.sym); }
    }
    | DEC postfix_expr {
        if ($2.sym) { sym_mark_used((Symbol *)$2.sym); sym_mark_init((Symbol *)$2.sym); }
    }
    ;

if_stmt
    : IF '(' expr ')' statement %prec LOWER_THAN_ELSE
    | IF '(' expr ')' statement ELSE statement
    ;

while_stmt
    : WHILE '(' expr ')' { push_aux_scope(SCOPE_LOOP, "while"); }
      statement
      { scope_pop(); }
    ;

repeat_stmt
    : REPEAT { push_aux_scope(SCOPE_LOOP, "repeat"); }
      statement UNTIL '(' expr ')' ';'
      { scope_pop(); }
    ;

for_stmt
    : FOR '(' { push_aux_scope(SCOPE_LOOP, "for"); }
      for_init ';' expr_opt ';' for_update ')' statement
      { scope_pop(); }
    ;

for_init
    : /* empty */
    | assignment
    | type IDENTIFIER '=' expr {
        Symbol *s = sym_insert(current_scope, $2,
                               ($1.kind == TYPE_OBJECT) ? SYM_OBJECT : SYM_VAR,
                               $1, @2.first_line);
        sym_mark_init(s);
    }
    ;

for_update
    : /* empty */
    | assignment
    ;

expr_opt
    : /* empty */   { $$ = make_expr(TYPE_BOOL, NULL, NULL, yylineno); }
    | expr          { $$ = $1; }
    ;

switch_stmt
    : SWITCH '(' expr ')' '{' { push_aux_scope(SCOPE_SWITCH, "switch"); }
      case_list default_opt '}'
      { scope_pop(); }
    ;

case_list
    : /* empty */
    | case_list case_clause
    ;

case_clause
    : CASE case_label ':' stmt_list
    ;

case_label
    : INT_LITERAL {
        char buf[32]; snprintf(buf, sizeof(buf), "%d", $1);
        $$ = make_expr(TYPE_INT, NULL, buf, yylineno);
        $$.is_const_val = 1; $$.ival = $1;
    }
    | '-' INT_LITERAL {
        char buf[32]; snprintf(buf, sizeof(buf), "%d", -$2);
        $$ = make_expr(TYPE_INT, NULL, buf, yylineno);
        $$.is_const_val = 1; $$.ival = -$2;
    }
    | CHAR_LITERAL {
        $$ = make_expr(TYPE_CHAR, NULL, $1, yylineno);
        $$.is_const_val = 1; $$.sval = $1;
    }
    | BOOL_LITERAL {
        $$ = make_expr(TYPE_BOOL, NULL, $1 ? "aywa" : "la2", yylineno);
        $$.is_const_val = 1; $$.ival = $1;
    }
    | STRING_LITERAL {
        $$ = make_expr(TYPE_STRING, NULL, $1, yylineno);
        $$.is_const_val = 1; $$.sval = $1;
    }
    ;

default_opt
    : /* empty */
    | DEFAULT ':' stmt_list
    ;

/* ================= expressions ================= */

/* [SEIF]: emit binary/unary quads & propagate $$.place.
 * [YOUSSEF]: operand type checking & constant div-by-zero checks. */
expr
    : expr OR  expr         { $$ = make_expr(TYPE_BOOL, NULL, NULL, yylineno); }
    | expr AND expr         { $$ = make_expr(TYPE_BOOL, NULL, NULL, yylineno); }
    | expr EQ  expr         { $$ = make_expr(TYPE_BOOL, NULL, NULL, yylineno); }
    | expr NE  expr         { $$ = make_expr(TYPE_BOOL, NULL, NULL, yylineno); }
    | expr '<' expr         { $$ = make_expr(TYPE_BOOL, NULL, NULL, yylineno); }
    | expr '>' expr         { $$ = make_expr(TYPE_BOOL, NULL, NULL, yylineno); }
    | expr LE  expr         { $$ = make_expr(TYPE_BOOL, NULL, NULL, yylineno); }
    | expr GE  expr         { $$ = make_expr(TYPE_BOOL, NULL, NULL, yylineno); }
    | expr '+' expr         { $$ = make_expr($1.type, NULL, NULL, yylineno); }
    | expr '-' expr         { $$ = make_expr($1.type, NULL, NULL, yylineno); }
    | expr '*' expr         { $$ = make_expr($1.type, NULL, NULL, yylineno); }
    | expr '/' expr         { $$ = make_expr($1.type, NULL, NULL, yylineno); }
    | expr '%' expr         { $$ = make_expr(TYPE_INT, NULL, NULL, yylineno); }
    | '-' expr %prec UMINUS { $$ = make_expr($2.type, NULL, NULL, yylineno); }
    | '!' expr              { $$ = make_expr(TYPE_BOOL, NULL, NULL, yylineno); }
    | postfix_expr {
        /* Mark symbol read/used only when postfix_expr is evaluated as a value. */
        if ($1.sym) sym_mark_used((Symbol *)$1.sym);
        $$ = $1;
    }
    | literal               { $$ = $1; }
    | '(' expr ')'          { $$ = $2; }
    | NEW IDENTIFIER '(' arg_list_opt ')' {
        /* [YASSIN]: verify class exists, check ctor args, emit NEW quad */
        Symbol *cls = sym_lookup_class($2);
        if (cls) {
            sym_mark_used(cls);
            Symbol *ctor = sym_lookup_in(cls->member_scope, cls->name);
            if (ctor && ctor->kind == SYM_CTOR) sym_mark_used(ctor);
        }
        $$ = make_expr(TYPE_OBJECT, $2, NULL, @2.first_line);
        $$.is_lvalue = 0;
    }
    ;

postfix_expr
    : IDENTIFIER {
        Symbol *s = sym_lookup($1);
        if (s) {
            $$ = make_expr(s->type.kind, s->type.class_name, s->name, yylineno);
            $$.is_array = s->type.is_array;
            $$.sym = s;
        } else {
            $$ = make_expr(TYPE_UNKNOWN, NULL, $1, yylineno);
        }
        $$.is_lvalue = 1;
    }
    | THIS {
        /* [YASSIN]: report error if sym_current_class() == NULL.
         * Leave sym NULL so `ana` is not recorded as a use of the class symbol. */
        if (current_class)
            $$ = make_expr(TYPE_OBJECT, current_class->name, "this", @1.first_line);
        else
            $$ = make_expr(TYPE_UNKNOWN, NULL, "this", @1.first_line);
        $$.is_lvalue = 0;
    }
    | IDENTIFIER '(' arg_list_opt ')' {
        /* [YOUSSEF]: check func exists + arg count/types. [SEIF]: emit PARAM + CALL. */
        Symbol *fn = sym_lookup($1);
        if (fn) {
            sym_mark_used(fn);
            $$ = make_expr(fn->type.kind, fn->type.class_name, fn->name, yylineno);
            $$.sym = fn;
        } else {
            $$ = make_expr(TYPE_UNKNOWN, NULL, $1, yylineno);
        }
        $$.is_lvalue = 0;
    }
    | postfix_expr '.' IDENTIFIER {
        /* [YASSIN]: check undeclared obj/attr + serri access + GET_ATTR quad */
        if ($1.sym) sym_mark_used((Symbol *)$1.sym);
        Symbol *mem = ($1.type == TYPE_OBJECT && $1.class_name)
                      ? sym_lookup_member($1.class_name, $3)
                      : NULL;
        if (mem) {
            $$ = make_expr(mem->type.kind, mem->type.class_name, mem->name, yylineno);
            $$.is_array = mem->type.is_array;
            $$.sym = mem;
        } else {
            $$ = make_expr(TYPE_UNKNOWN, NULL, $3, yylineno);
        }
        $$.base_obj = xstrdup($1.place);
        $$.member_name = xstrdup($3);
        $$.is_lvalue = 1;
    }
    | postfix_expr '.' IDENTIFIER '(' arg_list_opt ')' {
        /* [YASSIN]: check undeclared obj/method + arg count/types + CALL_METHOD quad */
        if ($1.sym) sym_mark_used((Symbol *)$1.sym);
        Symbol *mem = ($1.type == TYPE_OBJECT && $1.class_name)
                      ? sym_lookup_member($1.class_name, $3)
                      : NULL;
        if (mem) {
            sym_mark_used(mem);
            $$ = make_expr(mem->type.kind, mem->type.class_name, mem->name, yylineno);
            $$.sym = mem;
        } else {
            $$ = make_expr(TYPE_UNKNOWN, NULL, $3, yylineno);
        }
        $$.base_obj = xstrdup($1.place);
        $$.member_name = xstrdup($3);
        $$.is_lvalue = 0;
    }
    | postfix_expr '[' expr ']' {
        /* [YOUSSEF]: verify array type & int index. [SEIF]: emit ARR_LOAD/store info. */
        /* Defer the read until expr or a read-modify-write action, just
         * as for a scalar. The index expression has its own read tracking. */
        $$ = make_expr($1.type, $1.class_name, $1.place, yylineno);
        $$.is_array = 0;
        $$.sym = $1.sym;
        $$.is_lvalue = 1;
    }
    ;

literal
    : INT_LITERAL {
        char buf[32]; snprintf(buf, sizeof(buf), "%d", $1);
        $$ = make_expr(TYPE_INT, NULL, buf, yylineno);
        $$.is_const_val = 1; $$.ival = $1;
    }
    | FLOAT_LITERAL {
        char buf[64]; snprintf(buf, sizeof(buf), "%g", $1);
        $$ = make_expr(TYPE_FLOAT, NULL, buf, yylineno);
        $$.is_const_val = 1; $$.fval = $1;
    }
    | CHAR_LITERAL {
        $$ = make_expr(TYPE_CHAR, NULL, $1, yylineno);
        $$.is_const_val = 1; $$.sval = $1;
    }
    | STRING_LITERAL {
        $$ = make_expr(TYPE_STRING, NULL, $1, yylineno);
        $$.is_const_val = 1; $$.sval = $1;
    }
    | BOOL_LITERAL {
        $$ = make_expr(TYPE_BOOL, NULL, $1 ? "aywa" : "la2", yylineno);
        $$.is_const_val = 1; $$.ival = $1;
    }
    | NULL_LITERAL {
        $$ = make_expr(TYPE_NULL, NULL, "fady", yylineno);
        $$.is_const_val = 1;
    }
    ;

arg_list_opt
    : /* empty */  { $$ = arg_list_create(); }
    | arg_list     { $$ = $1; }
    ;

arg_list
    : expr               { $$ = arg_list_append(NULL, $1); }
    | arg_list ',' expr  { $$ = arg_list_append($1, $3); }
    ;

%%

void yyerror(const char *s) {
    /* drop bison's generic "syntax error, " prefix and keep the reason */
    if (strncmp(s, "syntax error, ", 14) == 0) s += 14;

    char buf[512];
    if (yytext == NULL || yytext[0] == '\0')
        snprintf(buf, sizeof(buf), SYNTAX_ERROR_PREFIX " (line %d, end of file): %s", yylineno, s);
    else
        snprintf(buf, sizeof(buf), SYNTAX_ERROR_PREFIX " (line %d, near '%s'): %s", yylineno, yytext, s);

    diag_append(&syntax_msgs_head, &syntax_msgs_tail, 0, yylineno, buf);
    fprintf(stderr, "%s\n", buf);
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

    symtab_init();
    int result = yyparse();
    if (argc > 1) fclose(yyin);
    check_unused_symbols();

    /* Program evaluation requires all four sections: */
    print_quads();
    print_syntax_report();
    print_semantic_report();
    print_symtab();

    if (result == 0 && lex_errors == 0 && syntax_errors == 0 && semantic_errors == 0) {
        printf("\n" SUCCESS_MESSAGE "\n");
        return 0;
    }
    printf("\n" FAILURE_MESSAGE " (%d lexical, %d syntax, %d semantic error(s), %d warning(s))\n",
           lex_errors, syntax_errors, semantic_errors, semantic_warnings);
    return 1;
}
