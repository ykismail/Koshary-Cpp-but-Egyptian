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

/* ============================================================================
 * [SEIF] Quadruple generation helpers for the core (non-class) language
 *
 * Quad layout used by every helper below (unused fields print as "-"):
 *   arithmetic / relational / logical   OP     a      b      t      t = a OP b
 *   unary                               NEG/NOT a     -      t
 *   copy                                ASSIGN v      -      x      x = v
 *   arrays                              ARR_LOAD  arr  idx   t      t = arr[idx]
 *                                       ARR_STORE v    idx   arr    arr[idx] = v
 *   jumps / labels (target in RESULT)   LABEL - - L,  JMP - - L,  JZ c - L
 *   calls                               PARAM v - -,  CALL f n t (t = "-" for void)
 *   functions                           FUNC_BEGIN f - -,  FUNC_END f - -,  RET [v] - -
 *   I/O                                 PRINT v - -,  INPUT - - x
 *   conversion (bonus)                  INT_TO_FLOAT v - t
 *
 * Jumps target symbolic labels (LABEL rows), so no quad index ever needs to be
 * backpatched; the control-flow stack below remembers the open labels instead.
 * ============================================================================ */

ExprInfo make_expr(DataType type, const char *class_name, const char *place, int line);

/* ---------- Control-flow stack: loop/switch labels for khalas & kammel ---------- */
typedef enum { CF_LOOP, CF_SWITCH } CtrlKind;

typedef struct CtrlFrame {
    CtrlKind kind;
    char    *l_start;     /* loops: top of the loop (condition, or body for kamel) */
    char    *l_cont;      /* loops: `kammel` target */
    char    *l_body;      /* lef: first quad of the body */
    char    *l_end;       /* `khalas` target: first quad after the statement */
    char    *sw_value;    /* hasab: place holding the tested value */
    DataType sw_type;     /* hasab: type of the tested value */
    char    *sw_next;     /* hasab: label of the next law_kan test, if pending */
    int      sw_has_body; /* hasab: a clause body has been emitted (fallthrough) */
} CtrlFrame;

static CtrlFrame *ctrl_stack = NULL;
static int        ctrl_top   = 0;
static int        ctrl_cap   = 0;

/* Returns the index of the new frame. Grammar actions keep that index in a
 * mid-rule value rather than a pointer, because the stack may be reallocated. */
static int ctrl_push(CtrlKind kind) {
    if (ctrl_top == ctrl_cap) {
        ctrl_cap = ctrl_cap ? ctrl_cap * 2 : 16;
        ctrl_stack = (CtrlFrame *)realloc(ctrl_stack, (size_t)ctrl_cap * sizeof(CtrlFrame));
        if (!ctrl_stack) {
            fprintf(stderr, "Fatal: out of memory\n");
            exit(3);
        }
    }
    memset(&ctrl_stack[ctrl_top], 0, sizeof(CtrlFrame));
    ctrl_stack[ctrl_top].kind = kind;
    return ctrl_top++;
}

/* Close the frame at `index` (and anything a syntax error left open above it). */
static void ctrl_pop_to(int index) {
    if (index >= 0 && index < ctrl_top) ctrl_top = index;
}

static CtrlFrame *ctrl_at(int index) {
    return (index >= 0 && index < ctrl_top) ? &ctrl_stack[index] : NULL;
}

/* Innermost loop (want_loop_only) or innermost loop-or-switch frame. */
static CtrlFrame *ctrl_innermost(int want_loop_only) {
    for (int i = ctrl_top - 1; i >= 0; i--) {
        if (!want_loop_only || ctrl_stack[i].kind == CF_LOOP) return &ctrl_stack[i];
    }
    return NULL;
}

static void emit_label(const char *label) {
    emit("LABEL", NULL, NULL, label);
}

static void emit_jump(const char *label) {
    emit("JMP", NULL, NULL, label);
}

/* `khalas` leaves the innermost loop or hasab; `kammel` restarts the innermost
 * loop. Outside a loop nothing is emitted ([YOUSSEF] reports that error). */
static void gen_break(void) {
    CtrlFrame *f = ctrl_innermost(0);
    if (f) emit_jump(f->l_end);
}

static void gen_continue(void) {
    CtrlFrame *f = ctrl_innermost(1);
    if (f) emit_jump(f->l_cont);
}

static const char *coerce_place(const ExprInfo *e, DataType target);

/* Start of a `law_kan v:` clause (case_label != NULL) or of `ay_haga:` (NULL).
 * Each test jumps to the next test when it fails; a body that runs to its end
 * falls through to the next body, skipping that clause's test. */
static void gen_switch_clause(const ExprInfo *case_label) {
    CtrlFrame *f = NULL;
    for (int i = ctrl_top - 1; i >= 0 && !f; i--)
        if (ctrl_stack[i].kind == CF_SWITCH) f = &ctrl_stack[i];
    if (!f) return;

    char *fall = NULL;
    if (f->sw_has_body) {
        fall = new_label();
        emit_jump(fall);
    }
    if (f->sw_next) {
        emit_label(f->sw_next);
        f->sw_next = NULL;
    }
    if (case_label) {
        const char *case_value = coerce_place(case_label, f->sw_type);
        char *t = new_temp();
        emit("EQ", f->sw_value, case_value, t);
        f->sw_next = new_label();
        emit("JZ", t, NULL, f->sw_next);
    }
    if (fall) emit_label(fall);
    f->sw_has_body = 1;
}

/* ---------- Array element references ----------
 * `a[i]` cannot be loaded when it is reduced, because it may be the target of
 * an assignment. The element reference keeps the array in `place` and the
 * index place in `sval` (unused for non-literal expressions) until the context
 * is known: as a value it becomes ARR_LOAD, as a target ARR_STORE. */
static int is_elem_ref(const ExprInfo *e) {
    return e->sval != NULL && !e->is_const_val;
}

static ExprInfo to_rvalue(ExprInfo e) {
    if (e.member_name && e.is_lvalue) {      /* [YASSIN]: obj.attr read -> GET_ATTR */
        char *t = new_temp();
        emit("GET_ATTR", e.base_obj, e.member_name, t);
        e.place = t;
        e.base_obj = e.member_name = NULL;
        e.is_lvalue = 0;
        return e;
    }
    if (is_elem_ref(&e)) {
        char *t = new_temp();
        emit("ARR_LOAD", e.place, e.sval, t);
        e.place = t;
        e.sval = NULL;
        e.is_lvalue = 0;
    }
    return e;
}

/* ---------- Implicit int -> float conversion (bonus) ---------- */
static const char *coerce_place(const ExprInfo *e, DataType target) {
    if (target == TYPE_FLOAT && e->type == TYPE_INT && !e->is_array && e->place) {
        char *t = new_temp();
        emit("INT_TO_FLOAT", e->place, NULL, t);
        return t;
    }
    return e->place;
}

/* ---------- Expressions ---------- */
typedef enum { BIN_ARITH, BIN_MOD, BIN_REL, BIN_LOGIC } BinKind;

static ExprInfo gen_binary(const char *op, BinKind kind, ExprInfo a, ExprInfo b, int line) {
    const char *pa = a.place, *pb = b.place;
    DataType result = a.type;

    if (kind == BIN_ARITH || kind == BIN_REL) {
        if (a.type == TYPE_INT && b.type == TYPE_FLOAT) {
            pa = coerce_place(&a, TYPE_FLOAT);
            result = TYPE_FLOAT;
        } else if (a.type == TYPE_FLOAT && b.type == TYPE_INT) {
            pb = coerce_place(&b, TYPE_FLOAT);
            result = TYPE_FLOAT;
        }
    }
    if (kind == BIN_MOD) result = TYPE_INT;
    if (kind == BIN_REL || kind == BIN_LOGIC) result = TYPE_BOOL;

    char *t = new_temp();
    emit(op, pa, pb, t);
    return make_expr(result, NULL, t, line);
}

static ExprInfo gen_unary(const char *op, ExprInfo a, DataType result, int line) {
    char *t = new_temp();
    emit(op, a.place, NULL, t);
    return make_expr(result, NULL, t, line);
}

/* ---------- Stores: `=`, compound assignment, ++/--, edini ----------
 * [YASSIN]: an attribute target (obj.attr) is written with SET_ATTR. For
 * obj.arr[i], GET_ATTR loads the array reference first, so the element is then
 * an ordinary ARR_LOAD / ARR_STORE on that temporary.
 * A bare attribute name inside a method is stored like a variable. */
/* Code runs at the top level and inside function, method and constructor
 * bodies; a declaration directly in a fasl body declares attributes instead. */
static int in_code_context(void) {
    return current_class == NULL || current_func != NULL;
}

static int is_attr_target(const ExprInfo *e) {
    return e->member_name != NULL;
}

static void gen_store(ExprInfo lhs, ExprInfo rhs) {
    const char *v = coerce_place(&rhs, lhs.type);
    if (is_attr_target(&lhs))
        emit("SET_ATTR", lhs.base_obj, lhs.member_name, v);       /* [YASSIN] */
    else if (is_elem_ref(&lhs))
        emit("ARR_STORE", v, lhs.sval, lhs.place);
    else
        emit("ASSIGN", v, NULL, lhs.place);
}

/* x op= v  ->  OP x v x          a[i] op= v  ->  ARR_LOAD, OP, ARR_STORE
 *                                o.a op= v   ->  GET_ATTR, OP, SET_ATTR */
static void gen_compound(const char *op, ExprInfo lhs, ExprInfo rhs) {
    ExprInfo cur = to_rvalue(lhs);
    const char *v = (strcmp(op, "MOD") == 0) ? rhs.place : coerce_place(&rhs, lhs.type);
    if (is_attr_target(&lhs)) {                                   /* [YASSIN] */
        char *t = new_temp();
        emit(op, cur.place, v, t);
        emit("SET_ATTR", lhs.base_obj, lhs.member_name, t);
    } else if (is_elem_ref(&lhs)) {
        char *t = new_temp();
        emit(op, cur.place, v, t);
        emit("ARR_STORE", t, lhs.sval, lhs.place);
    } else {
        emit(op, cur.place, v, lhs.place);
    }
}

static void gen_step(const char *op, ExprInfo lhs) {
    ExprInfo one = (lhs.type == TYPE_FLOAT)
                   ? make_expr(TYPE_FLOAT, NULL, "1.0", lhs.line)
                   : make_expr(TYPE_INT, NULL, "1", lhs.line);
    one.is_const_val = 1;
    gen_compound(op, lhs, one);
}

static void gen_input(ExprInfo target) {
    if (is_attr_target(&target)) {                                /* [YASSIN] */
        char *t = new_temp();
        emit("INPUT", NULL, NULL, t);
        emit("SET_ATTR", target.base_obj, target.member_name, t);
    } else if (is_elem_ref(&target)) {
        char *t = new_temp();
        emit("INPUT", NULL, NULL, t);
        emit("ARR_STORE", t, target.sval, target.place);
    } else {
        emit("INPUT", NULL, NULL, target.place);
    }
}

/* ---------- Function calls: PARAM per argument, then CALL ---------- */
static char *gen_call(const char *name, Symbol *fn, ArgList *args) {
    int n = args ? args->count : 0;
    const char **places = n ? (const char **)xcalloc((size_t)n, sizeof(char *)) : NULL;

    /* Arguments are already evaluated; convert them to the parameter types
     * first, so every PARAM row of one call is contiguous. */
    ParamInfo *p = (fn && (fn->kind == SYM_FUNC || fn->kind == SYM_METHOD ||
                           fn->kind == SYM_CTOR)) ? fn->params : NULL;
    int i = 0;
    for (ArgNode *a = args ? args->head : NULL; a; a = a->next, i++) {
        places[i] = (p && !p->is_array) ? coerce_place(&a->info, p->type.kind) : a->info.place;
        if (p) p = p->next;
    }
    for (i = 0; i < n; i++) emit("PARAM", places[i], NULL, NULL);
    free(places);

    char count[16];
    snprintf(count, sizeof(count), "%d", n);
    int returns_value = !(fn && fn->type.kind == TYPE_VOID && !fn->type.is_array);
    char *t = returns_value ? new_temp() : NULL;
    emit("CALL", name, count, t);
    return t;
}

/* `rag3 v` converts v to the enclosing function's kasr return type. */
static void gen_return(ExprInfo *value) {
    const char *v = NULL;
    if (value) {
        Symbol *fn = current_func;
        v = (fn && !fn->type.is_array) ? coerce_place(value, fn->type.kind) : value->place;
    }
    emit("RET", v, NULL, NULL);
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
                 : (pending_decl_type.class_name ? SYM_OBJECT : SYM_VAR);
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
    /* Duplicate classes are reported by sem_check_class_decl before this runs. */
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

/* ============================================================================
 * [YOUSSEF] Core (non-class) semantic analyzer & syntax-error recovery helpers
 *
 * Each sem_check_* function is called from a grammar action and reports
 * through sem_error / sem_warning, so every message has a line number and the
 * reason. An expression whose type is already unknown or wrong (TYPE_UNKNOWN,
 * TYPE_ERROR) is never reported again: one mistake gives one message.
 *
 * Class, member and attribute-assignment checks are in the [YASSIN] block below.
 *
 * Type rules:
 *   - rakam widens to kasr implicitly; nothing else converts (kasr -> rakam is an error).
 *   - fady can be stored in any object; objects need the same class.
 *   - arithmetic needs rakam/kasr, % needs rakam, < > <= >= need numbers or two harf,
 *     == != need comparable types, && || ! need ah_la, conditions must be ah_la.
 * ============================================================================ */

/* A line that already has a syntax or lexical error gets no semantic errors:
 * after recovery they are almost always consequences of the broken code
 * (e.g. `law (x wd y)` recovering and then reading `wd y` as a declaration). */
static int line_has_syntax_error(int line) {
    for (DiagMsg *m = syntax_msgs_head; m; m = m->next)
        if (m->line == line) return 1;
    return 0;
}

#define SEM_ERROR(line, ...) \
    do { if (!line_has_syntax_error(line)) sem_error((line), __VA_ARGS__); } while (0)

static int type_known(DataType t) {
    return t != TYPE_UNKNOWN && t != TYPE_ERROR;
}

static int type_numeric(DataType t) {
    return t == TYPE_INT || t == TYPE_FLOAT;
}

/* Value of an `error` token in an expression position (header, argument, case label). */
static ExprInfo syntax_error_expr(int line) {
    return make_expr(TYPE_ERROR, NULL, NULL, line);
}

static int is_syntax_error_expr(const ExprInfo *e) {
    return e->type == TYPE_ERROR && e->place == NULL;
}

/* "rakam", "kasr[]", "Point", "fady", ... for messages. */
static const char *expr_type_name(const ExprInfo *e, char *buf, size_t n) {
    TypeInfo t;
    t.kind = e->type;
    t.class_name = e->class_name;
    t.is_array = e->is_array;
    return typeinfo_str(t, buf, n);
}

/* Name of a variable, element or call, for messages. */
static const char *expr_name(const ExprInfo *e) {
    if (e->sym) return e->sym->name;
    if (e->member_name) return e->member_name;
    return e->place ? e->place : "?";
}

static const char *kind_word(SymKind k) {
    switch (k) {
        case SYM_VAR:    return "variable";
        case SYM_CONST:  return "constant";
        case SYM_ARRAY:  return "array";
        case SYM_FUNC:   return "function";
        case SYM_CLASS:  return "class";
        case SYM_ATTR:   return "attribute";
        case SYM_METHOD: return "method";
        case SYM_CTOR:   return "constructor";
        case SYM_OBJECT: return "object";
        case SYM_PARAM:  return "parameter";
        default:         return "name";
    }
}

/* Can a value `src` be stored where type `dst` is expected?
 * Unknown / erroneous types are accepted (already reported). */
static int types_compatible(TypeInfo dst, const ExprInfo *src) {
    if (!type_known(dst.kind) || !type_known(src->type)) return 1;
    if (src->type == TYPE_NULL) return dst.kind == TYPE_OBJECT && !dst.is_array;
    if (dst.is_array != src->is_array) return 0;
    if (dst.kind == TYPE_OBJECT || src->type == TYPE_OBJECT) {
        if (dst.kind != src->type) return 0;
        if (!dst.class_name || !src->class_name) return 1;
        return strcmp(dst.class_name, src->class_name) == 0;
    }
    if (dst.kind == src->type) return 1;
    return dst.kind == TYPE_FLOAT && src->type == TYPE_INT && !dst.is_array;
}

/* Extra reason appended to a type-mismatch message (may be ""). */
static const char *compat_hint(TypeInfo dst, const ExprInfo *src) {
    if (dst.kind == TYPE_INT && src->type == TYPE_FLOAT && !src->is_array && !dst.is_array)
        return " (kasr is never converted to rakam implicitly)";
    if (src->type == TYPE_VOID) return " (a wala_haga call has no value)";
    if (src->type == TYPE_NULL) return " (fady can only be stored in an object)";
    return "";
}

/* ---------- Declarations ---------- */

/* Same name twice in one scope. The outermost block of a function body also
 * may not redeclare a parameter (C++ rule): they belong to the same function. */
static void sem_check_redeclaration(const char *name, int line, const char *what) {
    Symbol *prev = sym_lookup_current(name);
    if (prev) {
        SEM_ERROR(line, "redeclaration of %s '%s': already declared as a %s on line %d in this scope",
                  what, name, kind_word(prev->kind), prev->line_decl);
        return;
    }
    Scope *sc = current_scope;
    if (sc && sc->kind == SCOPE_BLOCK && sc->parent &&
        (sc->parent->kind == SCOPE_FUNC || sc->parent->kind == SCOPE_METHOD ||
         sc->parent->kind == SCOPE_CTOR)) {
        Symbol *p = sym_lookup_in(sc->parent, name);
        if (p && p->kind == SYM_PARAM)
            SEM_ERROR(line, "redeclaration of %s '%s': it is already a parameter (line %d)",
                      what, name, p->line_decl);
    }
}

/* One declarator of `type a, b = e, c[3] = {...};` (type in pending_decl_type).
 * Called before the symbol is bound. */
static void sem_check_decl(const char *name, int line, const ExprInfo *init,
                           int is_array, int size, ArgList *init_list) {
    char b1[64], b2[64];
    TypeInfo elem = pending_decl_type;
    elem.is_array = 0;

    sem_check_redeclaration(name, line, is_array ? "array" : "variable");
    if (elem.kind == TYPE_VOID) {
        SEM_ERROR(line, "%s '%s' cannot have type wala_haga", is_array ? "array" : "variable", name);
        return;
    }
    if (is_array && size <= 0)
        SEM_ERROR(line, "array '%s' must have a positive size, got %d", name, size);
    if (init && !types_compatible(elem, init))
        SEM_ERROR(line, "type mismatch: cannot initialize '%s' of type '%s' with a '%s' value%s",
                  name, typeinfo_str(elem, b1, sizeof b1),
                  expr_type_name(init, b2, sizeof b2), compat_hint(elem, init));
    if (init_list) {
        if (size > 0 && init_list->count > size)
            SEM_ERROR(line, "too many initial values for array '%s': its size is %d, got %d",
                      name, size, init_list->count);
        int k = 0;
        for (ArgNode *a = init_list->head; a; a = a->next, k++) {
            if (!types_compatible(elem, &a->info))
                SEM_ERROR(line, "type mismatch: element %d of array '%s' must be '%s', got '%s'%s",
                          k, name, typeinfo_str(elem, b1, sizeof b1),
                          expr_type_name(&a->info, b2, sizeof b2), compat_hint(elem, &a->info));
        }
    }
}

static void sem_check_const_decl(const char *name, int line, TypeInfo t, const ExprInfo *init) {
    char b1[64], b2[64];
    sem_check_redeclaration(name, line, "constant");
    if (t.kind == TYPE_VOID) {
        SEM_ERROR(line, "constant '%s' cannot have type wala_haga", name);
        return;
    }
    if (!types_compatible(t, init))
        SEM_ERROR(line, "type mismatch: cannot initialize constant '%s' of type '%s' with a '%s' value%s",
                  name, typeinfo_str(t, b1, sizeof b1),
                  expr_type_name(init, b2, sizeof b2), compat_hint(t, init));
}

/* Called while the function's own scope (holding only parameters) is current. */
static void sem_check_param(const char *name, int line, TypeInfo t) {
    Symbol *prev = sym_lookup_current(name);
    if (prev)
        SEM_ERROR(line, "duplicate parameter '%s' (already declared on line %d)", name, prev->line_decl);
    if (t.kind == TYPE_VOID)
        SEM_ERROR(line, "parameter '%s' cannot have type wala_haga", name);
}

/* ---------- Reading values ---------- */

static Symbol **uninit_warned = NULL;
static int      uninit_warned_count = 0;

/* Reading a variable that has not been given a value yet (warned once per variable).
 * The check follows source order, like most compilers' simple flow-insensitive check. */
static void sem_check_init_read(const ExprInfo *e, int line) {
    Symbol *s = e->sym;
    if (!s || e->member_name || e->base_obj || e->is_array) return;
    if (s->kind != SYM_VAR && s->kind != SYM_ARRAY && s->kind != SYM_OBJECT) return;
    if (s->is_initialized) return;
    if (current_class && !current_func) return;   /* attribute initializers in a fasl body */
    for (int i = 0; i < uninit_warned_count; i++)
        if (uninit_warned[i] == s) return;
    uninit_warned = (Symbol **)realloc(uninit_warned, (size_t)(uninit_warned_count + 1) * sizeof(Symbol *));
    if (!uninit_warned) {
        fprintf(stderr, "Fatal: out of memory\n");
        exit(3);
    }
    uninit_warned[uninit_warned_count++] = s;
    sem_warning(line, "'%s' is used before being initialized", s->name);
}

/* A name used as a value: it must be a variable, not a function or class. */
static void sem_check_rvalue(ExprInfo *e, int line) {
    if (e->sym && e->is_lvalue && !e->member_name) {
        Symbol *s = e->sym;
        if (s->kind == SYM_FUNC || s->kind == SYM_METHOD || s->kind == SYM_CTOR) {
            SEM_ERROR(line, "'%s' is a %s; call it as %s(...)", s->name, kind_word(s->kind), s->name);
            e->type = TYPE_ERROR;
            return;
        }
        if (s->kind == SYM_CLASS) {
            SEM_ERROR(line, "'%s' is a class name, not a value", s->name);
            e->type = TYPE_ERROR;
            return;
        }
    }
    sem_check_init_read(e, line);
}

/* ---------- Stores: =, op=, ++/--, edini ---------- */

/* Can `e` be written? `verb` completes "cannot ... X". Returns 0 after an error. */
static int sem_check_target(const ExprInfo *e, int line, const char *verb) {
    if (!e->sym && !e->member_name && !type_known(e->type) && e->is_lvalue)
        return 0;                                   /* undeclared: already reported */
    if (!e->is_lvalue) {
        if (e->place && strcmp(e->place, "this") == 0)
            SEM_ERROR(line, "cannot %s 'ana' (it is not a variable)", verb);
        else
            SEM_ERROR(line, "cannot %s the result of calling '%s'", verb, expr_name(e));
        return 0;
    }
    Symbol *s = e->sym;
    if (is_attr_target(e) && !s) return 0;          /* bad member: already reported */
    if (s) {
        if (s->kind == SYM_CONST) {
            SEM_ERROR(line, "cannot %s constant '%s' (declared sabet on line %d)", verb, s->name, s->line_decl);
            return 0;
        }
        if (s->kind == SYM_FUNC || s->kind == SYM_METHOD || s->kind == SYM_CTOR ||
            s->kind == SYM_CLASS) {
            SEM_ERROR(line, "cannot %s '%s': it is a %s, not a variable", verb, s->name, kind_word(s->kind));
            return 0;
        }
    }
    if (e->is_array) {
        SEM_ERROR(line, "cannot %s the whole array '%s'; use an element such as %s[0]",
                  verb, expr_name(e), expr_name(e));
        return 0;
    }
    return 1;
}

static void sem_check_attr_assign(const ExprInfo *lhs, const ExprInfo *rhs, int line);

static void sem_check_assign(const ExprInfo *lhs, const ExprInfo *rhs, int line) {
    char b1[64], b2[64];
    if (!sem_check_target(lhs, line, "assign to")) return;
    if (is_attr_target(lhs)) {
        sem_check_attr_assign(lhs, rhs, line);      /* [YASSIN] */
        return;
    }
    TypeInfo dst;
    dst.kind = lhs->type;
    dst.class_name = lhs->class_name;
    dst.is_array = 0;
    if (!types_compatible(dst, rhs))
        SEM_ERROR(line, "type mismatch: cannot assign a '%s' value to '%s' of type '%s'%s",
                  expr_type_name(rhs, b1, sizeof b1), expr_name(lhs),
                  typeinfo_str(dst, b2, sizeof b2), compat_hint(dst, rhs));
}

static int is_const_zero(const ExprInfo *e) {
    if (!e->is_const_val) return 0;
    return (e->type == TYPE_INT && e->ival == 0) || (e->type == TYPE_FLOAT && e->fval == 0.0);
}

/* x op= v, where op is one of + - * / % */
static void sem_check_compound(const ExprInfo *lhs, const ExprInfo *rhs, const char *op, int line) {
    char b1[64], b2[64];
    if (!sem_check_target(lhs, line, "modify")) return;
    sem_check_init_read(lhs, line);
    if (!type_known(lhs->type) || !type_known(rhs->type)) return;

    int is_mod = (strcmp(op, "%=") == 0);
    int ok = !rhs->is_array &&
             (is_mod ? (lhs->type == TYPE_INT && rhs->type == TYPE_INT)
                     : (type_numeric(lhs->type) && type_numeric(rhs->type)));
    if (!ok) {
        SEM_ERROR(line, "type mismatch: operator '%s' cannot be applied to '%s' and '%s'%s",
                  op, expr_type_name(lhs, b1, sizeof b1), expr_type_name(rhs, b2, sizeof b2),
                  is_mod ? " (both must be rakam)" : " (both must be rakam or kasr)");
        return;
    }
    if (lhs->type == TYPE_INT && rhs->type == TYPE_FLOAT) {
        SEM_ERROR(line, "type mismatch: '%s' is rakam and cannot hold the kasr result of '%s'",
                  expr_name(lhs), op);
        return;
    }
    if ((strcmp(op, "/=") == 0 || is_mod) && is_const_zero(rhs))
        SEM_ERROR(line, "%s by zero in '%s'", is_mod ? "modulo" : "division", op);
}

/* x++ / x-- / ++x / --x */
static void sem_check_step(const ExprInfo *e, const char *op, int line) {
    char b1[64];
    if (!sem_check_target(e, line, strcmp(op, "++") == 0 ? "increment" : "decrement")) return;
    sem_check_init_read(e, line);
    if (type_known(e->type) && !type_numeric(e->type))
        SEM_ERROR(line, "type mismatch: operator '%s' needs a rakam or kasr operand, got '%s'",
                  op, expr_type_name(e, b1, sizeof b1));
}

static void sem_check_input(const ExprInfo *e, int line) {
    char b1[64];
    if (!sem_check_target(e, line, "read input (edini) into")) return;
    if (type_known(e->type) &&
        (e->type == TYPE_OBJECT || e->type == TYPE_NULL || e->type == TYPE_VOID))
        SEM_ERROR(line, "edini can only read a rakam, kasr, harf, kalam or ah_la value; '%s' is '%s'",
                  expr_name(e), expr_type_name(e, b1, sizeof b1));
}

static void sem_check_print(const ExprInfo *e, int line) {
    if (e->type == TYPE_VOID)
        SEM_ERROR(line, "adeek cannot print '%s': a wala_haga call has no value", expr_name(e));
    else if (type_known(e->type) && e->is_array)
        SEM_ERROR(line, "adeek cannot print the whole array '%s'; print its elements", expr_name(e));
}

/* ---------- Expressions ---------- */

/* Comparable with == / != ? */
static int types_equatable(const ExprInfo *a, const ExprInfo *b) {
    if (type_numeric(a->type) && type_numeric(b->type)) return 1;
    int a_obj = (a->type == TYPE_OBJECT || a->type == TYPE_NULL);
    int b_obj = (b->type == TYPE_OBJECT || b->type == TYPE_NULL);
    if (a_obj && b_obj) {
        if (a->type == TYPE_OBJECT && b->type == TYPE_OBJECT && a->class_name && b->class_name)
            return strcmp(a->class_name, b->class_name) == 0;
        return 1;
    }
    return a->type == b->type && a->type != TYPE_VOID;
}

/* Binary operator `op` (source spelling) on a and b; `res` is the generated result. */
static void sem_check_binary(const char *op, const ExprInfo *a, const ExprInfo *b,
                             ExprInfo *res, int line) {
    char b1[64], b2[64];
    int arith = !strcmp(op, "+") || !strcmp(op, "-") || !strcmp(op, "*") || !strcmp(op, "/");
    int mod   = !strcmp(op, "%");
    int order = !strcmp(op, "<") || !strcmp(op, ">") || !strcmp(op, "<=") || !strcmp(op, ">=");
    int equal = !strcmp(op, "==") || !strcmp(op, "!=");

    if (!type_known(a->type) || !type_known(b->type)) {
        if (arith || mod) res->type = TYPE_ERROR;
        return;
    }
    int ok;
    if (a->is_array || b->is_array) ok = 0;
    else if (arith) ok = type_numeric(a->type) && type_numeric(b->type);
    else if (mod)   ok = a->type == TYPE_INT && b->type == TYPE_INT;
    else if (order) ok = (type_numeric(a->type) && type_numeric(b->type)) ||
                         (a->type == TYPE_CHAR && b->type == TYPE_CHAR);
    else if (equal) ok = types_equatable(a, b);
    else            ok = a->type == TYPE_BOOL && b->type == TYPE_BOOL;   /* && || */

    if (!ok) {
        const char *need = arith ? "rakam or kasr" : mod ? "rakam" :
                           order ? "numbers or two harf" : equal ? "comparable types" : "ah_la";
        SEM_ERROR(line, "type mismatch: operator '%s' cannot be applied to '%s' and '%s' (needs %s)",
                  op, expr_type_name(a, b1, sizeof b1), expr_type_name(b, b2, sizeof b2), need);
        if (arith || mod) res->type = TYPE_ERROR;
        return;
    }
    if ((!strcmp(op, "/") || mod) && is_const_zero(b))
        SEM_ERROR(line, "%s by zero", mod ? "modulo" : "division");
}

static void sem_check_unary(const char *op, const ExprInfo *a, ExprInfo *res, int line) {
    char b1[64];
    if (!type_known(a->type)) return;
    int neg = (strcmp(op, "-") == 0);
    int ok = !a->is_array && (neg ? type_numeric(a->type) : a->type == TYPE_BOOL);
    if (!ok) {
        SEM_ERROR(line, "type mismatch: operator '%s' cannot be applied to '%s' (needs %s)",
                  op, expr_type_name(a, b1, sizeof b1), neg ? "rakam or kasr" : "ah_la");
        if (neg) res->type = TYPE_ERROR;
    }
}

/* name(args): `fn` is what sym_lookup found (or NULL), `res` the call's value. */
static void sem_check_call(const char *name, Symbol *fn, ArgList *args, int line, ExprInfo *res) {
    char b1[64], b2[64];
    if (!fn) {
        SEM_ERROR(line, "call to undeclared function '%s'", name);
        res->type = TYPE_ERROR;
        return;
    }
    if (fn->kind == SYM_CTOR) {
        SEM_ERROR(line, "constructor '%s' can only be called with gedid", name);
        res->type = TYPE_ERROR;
        return;
    }
    if (fn->kind != SYM_FUNC && fn->kind != SYM_METHOD) {
        SEM_ERROR(line, "'%s' is a %s, not a function, so it cannot be called", name, kind_word(fn->kind));
        res->type = TYPE_ERROR;
        return;
    }
    int n = args ? args->count : 0;
    for (ArgNode *a = args ? args->head : NULL; a; a = a->next)
        if (is_syntax_error_expr(&a->info)) return;  /* broken argument list: already reported */
    if (n != fn->param_count) {
        SEM_ERROR(line, "'%s' expects %d argument(s), got %d", name, fn->param_count, n);
        return;
    }
    int i = 1;
    ParamInfo *p = fn->params;
    for (ArgNode *a = args ? args->head : NULL; a && p; a = a->next, p = p->next, i++) {
        if (!types_compatible(p->type, &a->info))
            SEM_ERROR(line, "type mismatch: argument %d ('%s') of '%s' must be '%s', got '%s'%s",
                      i, p->name, name, typeinfo_str(p->type, b1, sizeof b1),
                      expr_type_name(&a->info, b2, sizeof b2), compat_hint(p->type, &a->info));
    }
}

/* arr[idx]: arr must be an array, idx a rakam, and a constant idx within the size. */
static void sem_check_index(const ExprInfo *arr, const ExprInfo *idx, int line) {
    char b1[64];
    if (type_known(arr->type) && !arr->is_array)
        SEM_ERROR(line, "'%s' is not an array, so it cannot be indexed", expr_name(arr));
    if (type_known(idx->type) && (idx->type != TYPE_INT || idx->is_array)) {
        SEM_ERROR(line, "type mismatch: array index must be rakam, got '%s'",
                  expr_type_name(idx, b1, sizeof b1));
        return;
    }
    if (arr->is_array && arr->sym && arr->sym->array_size > 0 &&
        idx->is_const_val && idx->type == TYPE_INT &&
        (idx->ival < 0 || idx->ival >= arr->sym->array_size))
        SEM_ERROR(line, "index %d is out of range for array '%s' of size %d (valid: 0..%d)",
                  idx->ival, arr->sym->name, arr->sym->array_size, arr->sym->array_size - 1);
}

/* ---------- Control flow ---------- */

static void sem_check_condition(const ExprInfo *e, const char *stmt, int line) {
    char b1[64];
    if (type_known(e->type) && (e->type != TYPE_BOOL || e->is_array))
        SEM_ERROR(line, "type mismatch: the condition of '%s' must be ah_la, got '%s'",
                  stmt, expr_type_name(e, b1, sizeof b1));
}

static void sem_check_break(int line) {
    if (!sym_within_scope(SCOPE_LOOP) && !sym_within_scope(SCOPE_SWITCH))
        SEM_ERROR(line, "khalas used outside a loop or hasab");
}

static void sem_check_continue(int line) {
    if (!sym_within_scope(SCOPE_LOOP))
        SEM_ERROR(line, "kammel used outside a loop");
}

static void sem_check_return(const ExprInfo *value, int line) {
    char b1[64], b2[64];
    Symbol *fn = current_func;
    if (!fn) {
        SEM_ERROR(line, "rag3 used outside a function");
        return;
    }
    if (fn->kind == SYM_CTOR) {
        if (value) SEM_ERROR(line, "constructor '%s' cannot return a value", fn->name);
        return;
    }
    TypeInfo rt = fn->type;
    if (rt.kind == TYPE_VOID && !rt.is_array) {
        if (value) SEM_ERROR(line, "'%s' is wala_haga, so rag3 cannot return a value", fn->name);
        return;
    }
    if (!value) {
        SEM_ERROR(line, "'%s' must return a '%s' value (rag3 without a value)",
                  fn->name, typeinfo_str(rt, b1, sizeof b1));
        return;
    }
    if (!types_compatible(rt, value))
        SEM_ERROR(line, "type mismatch: '%s' returns '%s', but rag3 gives a '%s' value%s",
                  fn->name, typeinfo_str(rt, b1, sizeof b1),
                  expr_type_name(value, b2, sizeof b2), compat_hint(rt, value));
}

/* hasab: value type per switch scope, plus the labels seen so far (duplicates). */
typedef struct CaseSeen {
    char            *text;
    int              line;
    struct CaseSeen *next;
} CaseSeen;

typedef struct SwitchSeen {
    int                scope_id;
    DataType           type;
    CaseSeen          *labels;
    struct SwitchSeen *next;
} SwitchSeen;

static SwitchSeen *switches_seen = NULL;

/* Called once the hasab scope is current. */
static void sem_switch_begin(const ExprInfo *value, int line) {
    char b1[64];
    DataType t = value->type;
    if (type_known(t) && (value->is_array || t == TYPE_OBJECT || t == TYPE_NULL || t == TYPE_VOID)) {
        SEM_ERROR(line, "type mismatch: the hasab value must be rakam, kasr, harf, kalam or ah_la, got '%s'",
                  expr_type_name(value, b1, sizeof b1));
        t = TYPE_ERROR;
    }
    SwitchSeen *sw = (SwitchSeen *)xcalloc(1, sizeof(SwitchSeen));
    sw->scope_id = current_scope ? current_scope->id : -1;
    sw->type = t;
    sw->next = switches_seen;
    switches_seen = sw;
}

static void sem_check_case_label(const ExprInfo *label, int line) {
    char b1[64], b2[64];
    SwitchSeen *sw = NULL;
    for (Scope *sc = current_scope; sc && !sw; sc = sc->parent) {
        if (sc->kind != SCOPE_SWITCH) continue;
        for (SwitchSeen *s = switches_seen; s; s = s->next)
            if (s->scope_id == sc->id) { sw = s; break; }
        break;
    }
    if (!sw || !type_known(label->type) || !label->place) return;

    TypeInfo t;
    t.kind = sw->type;
    t.class_name = NULL;
    t.is_array = 0;
    if (!types_compatible(t, label)) {
        SEM_ERROR(line, "type mismatch: law_kan label %s is '%s', but the hasab value is '%s'",
                  label->place, expr_type_name(label, b1, sizeof b1), typeinfo_str(t, b2, sizeof b2));
        return;
    }
    for (CaseSeen *c = sw->labels; c; c = c->next) {
        if (strcmp(c->text, label->place) == 0) {
            SEM_ERROR(line, "duplicate law_kan label %s in this hasab (first used on line %d)",
                      label->place, c->line);
            return;
        }
    }
    CaseSeen *c = (CaseSeen *)xcalloc(1, sizeof(CaseSeen));
    c->text = xstrdup(label->place);
    c->line = line;
    c->next = sw->labels;
    sw->labels = c;
}

/* ============================================================================
 * [YASSIN] Class & object semantic checks and quadruples
 *
 * Quad layout (unused fields print as "-"):
 *   classes       CLASS_BEGIN C - -          CLASS_END C - -
 *   methods       METHOD_BEGIN C.m - -       METHOD_END C.m - -
 *   constructors  CTOR_BEGIN C.C - -         CTOR_END C.C - -
 *   objects       NEW C - t                  t = new object of class C
 *   attributes    GET_ATTR obj a t           t = obj.a
 *                 SET_ATTR obj a v           obj.a = v
 *   calls         PARAM obj; PARAM v ...; CALL_METHOD C.m n t
 *                 n counts the arguments, not the receiver; t = "-" for wala_haga
 *
 * `ana` is the place "this". Attribute initializers become SET_ATTR this ...
 * rows directly between CLASS_BEGIN and CLASS_END: they run for each NEW.
 *
 * Like the core checks, an expression of unknown type is never reported again.
 * The compiler is single-pass, so classes and members are declared before use.
 * ============================================================================ */

/* Classes with a syntax error in their body may have lost members to error
 * recovery, so a "missing" member of such a class is not reported. */
typedef struct ClassNote {
    Symbol           *cls;
    int               errors_before;
    int               closed;
    int               broken;
    struct ClassNote *next;
} ClassNote;

static ClassNote *class_notes = NULL;

static void class_note_open(Symbol *cls) {
    ClassNote *n = (ClassNote *)xcalloc(1, sizeof(ClassNote));
    n->cls = cls;
    n->errors_before = syntax_errors + lex_errors;
    n->next = class_notes;
    class_notes = n;
}

static int class_is_broken(const Symbol *cls) {
    for (ClassNote *n = class_notes; n; n = n->next)
        if (n->cls == cls)
            return n->closed ? n->broken : (syntax_errors + lex_errors != n->errors_before);
    return 0;
}

static void class_note_close(const Symbol *cls) {
    for (ClassNote *n = class_notes; n; n = n->next) {
        if (n->cls != cls) continue;
        n->broken = class_is_broken(cls);
        n->closed = 1;
        return;
    }
}

/* Inside a class its own name means that class, even if it is a duplicate. */
static Symbol *resolve_class(const char *name) {
    if (current_class && name && strcmp(current_class->name, name) == 0) return current_class;
    return sym_lookup_class(name);
}

/* "Class.member", or just the member when the class is unknown. */
static char *qualified_name(const char *cls, const char *member) {
    if (!cls) return xstrdup(member);
    size_t n = strlen(cls) + strlen(member) + 2;
    char *q = (char *)xcalloc(n, 1);
    snprintf(q, n, "%s.%s", cls, member);
    return q;
}

/* ---------- Class names ---------- */

/* `Foo x = gedid Foo();` is one mistake, so it is reported once per line. */
static void report_bad_class(const char *name, int line) {
    static char *last_name = NULL;
    static int   last_line = 0;
    if (last_name && last_line == line && strcmp(last_name, name) == 0) return;
    last_name = xstrdup(name);
    last_line = line;

    Symbol *other = sym_lookup(name);
    if (other)
        SEM_ERROR(line, "'%s' is a %s, not a class", name, kind_word(other->kind));
    else
        SEM_ERROR(line, "undeclared class '%s'", name);
}

/* A class name used as a type. An undeclared one gives TYPE_ERROR (keeping the
 * name for the symbol table), so whatever uses the type is not reported again. */
static TypeInfo class_type(const char *name, int line, int report) {
    Symbol *cls = resolve_class(name);
    if (cls) {
        sym_mark_used(cls);
        return make_type(TYPE_OBJECT, name, 0);
    }
    if (report) report_bad_class(name, line);
    return make_type(TYPE_ERROR, name, 0);
}

static void sem_check_class_decl(const char *name, int line) {
    Symbol *prev = sym_lookup_current(name);
    if (prev && prev->kind == SYM_CLASS)
        SEM_ERROR(line, "duplicate class '%s': already declared on line %d in this scope",
                  name, prev->line_decl);
    else
        sem_check_redeclaration(name, line, "class");
}

/* ---------- Methods and constructors ---------- */

static void sem_check_method_decl(const char *name, int line) {
    if (current_class && strcmp(name, current_class->name) == 0)
        SEM_ERROR(line, "method '%s' has the name of its class; a constructor is written without a return type",
                  name);
    sem_check_redeclaration(name, line, "method");
}

static void sem_check_ctor_decl(const char *name, int line) {
    if (current_class && strcmp(name, current_class->name) != 0)
        SEM_ERROR(line, "constructor '%s' must have the same name as its class '%s' (a method needs a return type)",
                  name, current_class->name);
    sem_check_redeclaration(name, line, "constructor");
}

static void begin_member_func(const char *begin_op, const char *name, TypeInfo ret,
                              int line, int is_ctor, AccessMod access) {
    sym_begin_func(name, ret, line, is_ctor, access);
    emit(begin_op, qualified_name(current_class ? current_class->name : NULL, name), NULL, NULL);
}

static void end_member_func(const char *end_op, const char *name) {
    emit(end_op, qualified_name(current_class ? current_class->name : NULL, name), NULL, NULL);
    sym_end_func();
}

/* ---------- Member access ---------- */

static void sem_check_access(const Symbol *cls, const Symbol *mem, int line) {
    if (mem->access == ACCESS_PRIVATE && current_class != cls)
        SEM_ERROR(line, "%s '%s' is serri in class '%s', so it cannot be used outside that class",
                  kind_word(mem->kind), mem->name, cls->name);
}

/* Find `name` in the class of `obj` and check that it may be used here.
 * Returns NULL after reporting why it cannot be (or if `obj` was already bad). */
static Symbol *resolve_member(const ExprInfo *obj, const char *name, int want_method, int line) {
    char b[64];
    if (!type_known(obj->type)) return NULL;
    if (obj->is_array) {
        SEM_ERROR(line, "'%s' is an array, so it has no member '%s'; use an element such as %s[0].%s",
                  expr_name(obj), name, expr_name(obj), name);
        return NULL;
    }
    if (obj->type != TYPE_OBJECT) {
        SEM_ERROR(line, "'%s' is '%s', not an object, so it has no member '%s'",
                  expr_name(obj), expr_type_name(obj, b, sizeof b), name);
        return NULL;
    }
    Symbol *cls = resolve_class(obj->class_name);
    if (!cls) return NULL;

    Symbol *mem = sym_lookup_in(cls->member_scope, name);
    if (!mem) {
        if (!class_is_broken(cls))
            SEM_ERROR(line, "class '%s' has no %s '%s'%s", cls->name,
                      want_method ? "method" : "attribute", name,
                      cls == current_class ? " declared before this line" : "");
        return NULL;
    }
    if (mem->kind == SYM_CTOR) {
        SEM_ERROR(line, "constructor '%s' can only be called with gedid", name);
        return NULL;
    }
    if (want_method && mem->kind != SYM_METHOD) {
        SEM_ERROR(line, "'%s' is an attribute of class '%s', not a method, so it cannot be called",
                  name, cls->name);
        return NULL;
    }
    if (!want_method && mem->kind == SYM_METHOD) {
        SEM_ERROR(line, "'%s' is a method of class '%s'; call it as %s(...)", name, cls->name, name);
        return NULL;
    }
    sem_check_access(cls, mem, line);
    return mem;
}

/* The object left of a '.': check it as a value, then load it if needed. */
static ExprInfo eval_receiver(ExprInfo obj, int line) {
    sem_check_rvalue(&obj, line);
    if (obj.sym) sym_mark_used(obj.sym);
    return to_rvalue(obj);     /* a.b.c loads a.b, pts[i].x loads pts[i] */
}

/* obj.attr: only a reference; to_rvalue / gen_store emit GET_ATTR / SET_ATTR. */
static ExprInfo make_attr_ref(ExprInfo obj, const char *name, int line) {
    obj = eval_receiver(obj, line);
    Symbol *mem = resolve_member(&obj, name, 0, line);
    ExprInfo e = mem ? make_expr(mem->type.kind, mem->type.class_name, name, line)
                     : make_expr(TYPE_ERROR, NULL, name, line);
    e.is_array    = mem ? mem->type.is_array : 0;
    e.sym         = mem;
    e.base_obj    = xstrdup(obj.place);
    e.member_name = xstrdup(name);
    e.is_lvalue   = 1;
    return e;
}

static void sem_check_attr_assign(const ExprInfo *lhs, const ExprInfo *rhs, int line) {
    char b1[64], b2[64];
    TypeInfo dst = lhs->sym->type;
    if (types_compatible(dst, rhs)) return;
    /* The class scope that owns the attribute is named "class:C". */
    const char *owner = "";
    for (Scope *sc = all_scopes_head; sc; sc = sc->next_all)
        if (sc->id == lhs->sym->scope_id) owner = sc->name + strlen("class:");
    SEM_ERROR(line, "type mismatch: cannot assign a '%s' value to attribute '%s.%s' of type '%s'%s",
              expr_type_name(rhs, b1, sizeof b1), owner, lhs->sym->name,
              typeinfo_str(dst, b2, sizeof b2), compat_hint(dst, rhs));
}

/* `rakam n = 4;` / `rakam a[2] = {1, 2};` directly in a fasl body. */
static void gen_attr_init(const char *name, const ExprInfo *init) {
    emit("SET_ATTR", "this", name, coerce_place(init, pending_decl_type.kind));
}

static void gen_attr_array_init(const char *name, ArgList *values) {
    char *arr = new_temp();
    int k = 0;
    emit("GET_ATTR", "this", name, arr);
    for (ArgNode *a = values ? values->head : NULL; a; a = a->next, k++) {
        char idx[16];
        snprintf(idx, sizeof(idx), "%d", k);
        emit("ARR_STORE", coerce_place(&a->info, pending_decl_type.kind), idx, arr);
    }
}

/* ---------- Method calls and gedid ---------- */

/* PARAM receiver; PARAM per argument; CALL_METHOD C.m n t */
static char *gen_method_call(const char *receiver, const char *cls, const char *name,
                             Symbol *fn, ArgList *args) {
    int n = args ? args->count : 0, i = 0;
    const char **places = (const char **)xcalloc((size_t)n + 1, sizeof(char *));
    ParamInfo *p = fn ? fn->params : NULL;

    /* Convert first, so the PARAM rows of one call are contiguous. */
    for (ArgNode *a = args ? args->head : NULL; a; a = a->next, i++) {
        places[i] = (p && !p->is_array) ? coerce_place(&a->info, p->type.kind) : a->info.place;
        if (p) p = p->next;
    }
    emit("PARAM", receiver, NULL, NULL);
    for (i = 0; i < n; i++) emit("PARAM", places[i], NULL, NULL);
    free(places);

    char count[16];
    snprintf(count, sizeof(count), "%d", n);
    int no_value = fn && (fn->kind == SYM_CTOR || fn->type.kind == TYPE_VOID);
    char *t = no_value ? NULL : new_temp();
    emit("CALL_METHOD", qualified_name(cls, name), count, t);
    return t;
}

static ExprInfo make_method_call(ExprInfo obj, const char *name, ArgList *args, int line) {
    obj = eval_receiver(obj, line);
    Symbol *mem = resolve_member(&obj, name, 1, line);
    const char *cls = obj.type == TYPE_OBJECT ? obj.class_name : NULL;
    ExprInfo e = mem ? make_expr(mem->type.kind, mem->type.class_name, NULL, line)
                     : make_expr(TYPE_ERROR, NULL, NULL, line);
    e.sym = mem;
    e.place = gen_method_call(obj.place, cls, name, mem, args);
    if (mem) {
        sym_mark_used(mem);
        sem_check_call(qualified_name(cls, name), mem, args, line, &e);
    }
    return e;
}

/* gedid C(args): NEW C - t, then the constructor (if any) runs on t. */
static ExprInfo make_new(const char *name, ArgList *args, int line) {
    TypeInfo type = class_type(name, line, 1);
    ExprInfo e = make_expr(type.kind, type.class_name, new_temp(), line);
    emit("NEW", name, NULL, e.place);
    if (type.kind != TYPE_OBJECT) return e;

    Symbol *cls = resolve_class(name), *ctor = NULL;
    for (Symbol *s = cls->member_scope->symbols; s && !ctor; s = s->next)
        if (s->kind == SYM_CTOR && strcmp(s->name, name) == 0) ctor = s;
    if (!ctor) {
        if (args && args->count > 0 && !class_is_broken(cls))
            SEM_ERROR(line, "class '%s' has no constructor, so gedid %s() takes no arguments, got %d",
                      name, name, args->count);
        return e;
    }
    sym_mark_used(ctor);
    sem_check_access(cls, ctor, line);
    /* Same argument rules as a method; sem_check_call only refuses constructors
     * because they cannot be called by name. */
    Symbol callable = *ctor;
    callable.kind = SYM_METHOD;
    sem_check_call(name, &callable, args, line, &e);
    gen_method_call(e.place, name, name, ctor, args);
    return e;
}

/* ---------- Syntax-error recovery ----------
 * After each top-level item every scope, function, class and control frame it
 * opened is closed again, unless a syntax error made bison drop the end of a
 * construct. Then close what is left, so later code lands in the global scope
 * and is not checked against a half-parsed function or class. */
static void recover_top_level(void) {
    if (syntax_errors == 0 && lex_errors == 0) return;
    while (current_scope && current_scope != global_scope) scope_pop();
    current_func  = NULL;
    current_class = NULL;
    class_top     = 0;
    ctrl_pop_to(0);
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
%type <einfo> expr postfix_expr literal case_label expr_opt header_expr
%type <alist> arg_list arg_list_opt
%type <sval>  if_head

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
    | top_list top_item  { recover_top_level(); }   /* [YOUSSEF] */
    ;

top_item
    : class_decl
    | func_decl
    | statement
    | error '}'          { yyerrok; }   /* [YOUSSEF] recovery: stray '}' at the top level */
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
        /* Class name used as a type. Also stashed for decl_item binding.
         * [YASSIN]: the class must exist. Any lookahead but a name means this
         * is a syntax error about to be reported, not a class name. */
        $$ = pending_decl_type = class_type($1, @1.first_line,
                                            yychar == YYEMPTY || yychar == IDENTIFIER);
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
 * [YASSIN]: Class names are verified where `type` is reduced (class_type).
 */
var_decl
    : type decl_list semi {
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
        sem_check_decl($1, @1.first_line, NULL, 0, 0, NULL);               /* [YOUSSEF] */
        $$ = decl_item_create($1, @1.first_line, 0, 0, 0,
                              make_expr(TYPE_UNKNOWN, NULL, NULL, @1.first_line), NULL);
        bind_decl_symbol($$);
    }
    | IDENTIFIER '=' expr {
        sem_check_decl($1, @1.first_line, &$3, 0, 0, NULL);                /* [YOUSSEF] */
        $$ = decl_item_create($1, @1.first_line, 0, 0, 1, $3, NULL);
        bind_decl_symbol($$);
        if (in_code_context())
            emit("ASSIGN", coerce_place(&$3, pending_decl_type.kind), NULL, $1);
        else
            gen_attr_init($1, &$3);                                        /* [YASSIN] */
    }
    | IDENTIFIER '=' error {
        /* [YOUSSEF] recovery: `rakam z = 1 +;` still declares z, so later uses
         * of z do not cascade into "undeclared identifier" errors. */
        sem_check_decl($1, @1.first_line, NULL, 0, 0, NULL);
        $$ = decl_item_create($1, @1.first_line, 0, 0, 1,
                              syntax_error_expr(@1.first_line), NULL);
        bind_decl_symbol($$);
    }
    | IDENTIFIER '[' INT_LITERAL ']' {
        sem_check_decl($1, @1.first_line, NULL, 1, $3, NULL);              /* [YOUSSEF] */
        $$ = decl_item_create($1, @1.first_line, 1, $3, 0,
                              make_expr(TYPE_UNKNOWN, NULL, NULL, @1.first_line), NULL);
        bind_decl_symbol($$);
    }
    | IDENTIFIER '[' INT_LITERAL ']' '=' '{' arg_list '}' {
        sem_check_decl($1, @1.first_line, NULL, 1, $3, $7);                /* [YOUSSEF] */
        $$ = decl_item_create($1, @1.first_line, 1, $3, 1,
                              make_expr(TYPE_UNKNOWN, NULL, NULL, @1.first_line), $7);
        bind_decl_symbol($$);
        /* [SEIF]: one ARR_STORE per initial value, at indexes 0, 1, ... */
        int k = 0;
        for (ArgNode *a = ($7 && in_code_context()) ? $7->head : NULL; a; a = a->next, k++) {
            char idx[16];
            snprintf(idx, sizeof(idx), "%d", k);
            emit("ARR_STORE", coerce_place(&a->info, pending_decl_type.kind), idx, $1);
        }
        if (!in_code_context()) gen_attr_array_init($1, $7);               /* [YASSIN] */
    }
    ;

const_decl
    : CONST type IDENTIFIER '=' expr semi {
        sem_check_const_decl($3, @3.first_line, $2, &$5);                  /* [YOUSSEF] */
        /* [SEIF]: emit ASSIGN for constant */
        Symbol *s = sym_insert(current_scope, $3, SYM_CONST, $2, @3.first_line);
        s->is_const = 1;
        sym_mark_init(s);
        emit("ASSIGN", coerce_place(&$5, $2.kind), NULL, $3);
    }
    ;

/* ================= functions ================= */

func_decl
    : type IDENTIFIER '('
      {
          sem_check_redeclaration($2, @2.first_line, "function");      /* [YOUSSEF] */
          sym_begin_func($2, $1, @2.first_line, 0, ACCESS_DEFAULT);
          emit("FUNC_BEGIN", $2, NULL, NULL);                 /* [SEIF] */
      }
      param_list_opt rparen block
      {
          emit("FUNC_END", $2, NULL, NULL);                   /* [SEIF] */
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
    | param_list ',' error   /* [YOUSSEF] recovery: skip a broken parameter */
    ;

param
    : type IDENTIFIER {
        sem_check_param($2, @2.first_line, $1);                            /* [YOUSSEF] */
        sym_add_param(current_func, $2, $1, 0, @2.first_line);
    }
    | type IDENTIFIER '[' ']' {
        sem_check_param($2, @2.first_line, $1);                            /* [YOUSSEF] */
        sym_add_param(current_func, $2, $1, 1, @2.first_line);
    }
    ;

/* ================= classes ================= */

class_decl
    : CLASS IDENTIFIER '{'
      {
          sem_check_class_decl($2, @2.first_line);            /* [YASSIN] */
          class_note_open(sym_enter_class($2, @2.first_line));
          emit("CLASS_BEGIN", $2, NULL, NULL);
      }
      member_list '}'
      {
          emit("CLASS_END", $2, NULL, NULL);                  /* [YASSIN] */
          class_note_close(current_class);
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
          sem_check_method_decl($3, @3.first_line);           /* [YASSIN] */
          begin_member_func("METHOD_BEGIN", $3, $2, @3.first_line, 0, (AccessMod)$1);
      }
      param_list_opt rparen block
      {
          end_member_func("METHOD_END", $3);                  /* [YASSIN] */
      }
    | access_opt IDENTIFIER '('
      {
          sem_check_ctor_decl($2, @2.first_line);             /* [YASSIN] */
          begin_member_func("CTOR_BEGIN", $2, make_type(TYPE_VOID, NULL, 0),
                            @2.first_line, 1, (AccessMod)$1);
      }
      param_list_opt rparen block
      {
          end_member_func("CTOR_END", $2);                    /* [YASSIN] */
      }
    | error ';'        { yyerrok; }     /* [YOUSSEF] recovery: skip a broken member */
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
    | assignment semi
    | expr semi                                 /* e.g. function / method call */
    | block
    | if_stmt
    | while_stmt
    | repeat_stmt
    | for_stmt
    | switch_stmt
    | BREAK semi         { sem_check_break(@1.first_line);    gen_break(); }      /* [YOUSSEF] check; [SEIF] JMP */
    | CONTINUE semi      { sem_check_continue(@1.first_line); gen_continue(); }   /* [YOUSSEF] check; [SEIF] JMP */
    | RETURN semi        { sem_check_return(NULL, @1.first_line); gen_return(NULL); } /* [YOUSSEF]; [SEIF] RET */
    | RETURN expr semi   { sem_check_return(&$2, @1.first_line);  gen_return(&$2); }  /* [YOUSSEF]; [SEIF] RET */
    | PRINT '(' expr ')' semi {                 /* [SEIF] PRINT quad */
        sem_check_print(&$3, @1.first_line);    /* [YOUSSEF] */
        emit("PRINT", $3.place, NULL, NULL);
    }
    | INPUT '(' postfix_expr ')' semi {         /* [YOUSSEF] lvalue check; [SEIF] INPUT quad */
        sem_check_input(&$3, @1.first_line);
        if ($3.sym) sym_mark_init((Symbol *)$3.sym);
        gen_input($3);
    }
    | ';'                                       /* empty statement */
    | error ';'          { yyerrok; }           /* [YOUSSEF] recovery: skip to the end of the statement */
    ;

/* [YOUSSEF] A missing ';' is reported once and the statement still counts, so
 * its actions (symbols, quads, scope closing) run as usual. Bison reaches this
 * state after its default reductions, e.g. `x = 5` followed by a new line. */
semi
    : ';'
    | error
    ;

block
    : '{' { block_enter(); } stmt_list block_end { block_exit(); }
    ;

/* [YOUSSEF] recovery: `{ ... broken }` still closes the block (and its scope). */
block_end
    : '}'
    | error '}'          { yyerrok; }
    ;

stmt_list
    : /* empty */
    | stmt_list statement
    ;

/* [YOUSSEF]: lvalue/const/type checks. [SEIF]/[YASSIN]: ASSIGN / SET_ATTR / ARR_STORE quads. */
assignment
    : postfix_expr '=' expr {
        sem_check_assign(&$1, &$3, @2.first_line);                  /* [YOUSSEF] */
        if ($1.sym) sym_mark_init((Symbol *)$1.sym);
        gen_store($1, $3);
    }
    | postfix_expr ADD_ASSIGN expr {
        sem_check_compound(&$1, &$3, "+=", @2.first_line);       /* [YOUSSEF] */
        if ($1.sym) { sym_mark_used((Symbol *)$1.sym); sym_mark_init((Symbol *)$1.sym); }
        gen_compound("ADD", $1, $3);
    }
    | postfix_expr SUB_ASSIGN expr {
        sem_check_compound(&$1, &$3, "-=", @2.first_line);       /* [YOUSSEF] */
        if ($1.sym) { sym_mark_used((Symbol *)$1.sym); sym_mark_init((Symbol *)$1.sym); }
        gen_compound("SUB", $1, $3);
    }
    | postfix_expr MUL_ASSIGN expr {
        sem_check_compound(&$1, &$3, "*=", @2.first_line);       /* [YOUSSEF] */
        if ($1.sym) { sym_mark_used((Symbol *)$1.sym); sym_mark_init((Symbol *)$1.sym); }
        gen_compound("MUL", $1, $3);
    }
    | postfix_expr DIV_ASSIGN expr {
        sem_check_compound(&$1, &$3, "/=", @2.first_line);       /* [YOUSSEF] */
        if ($1.sym) { sym_mark_used((Symbol *)$1.sym); sym_mark_init((Symbol *)$1.sym); }
        gen_compound("DIV", $1, $3);
    }
    | postfix_expr MOD_ASSIGN expr {
        sem_check_compound(&$1, &$3, "%=", @2.first_line);       /* [YOUSSEF] */
        if ($1.sym) { sym_mark_used((Symbol *)$1.sym); sym_mark_init((Symbol *)$1.sym); }
        gen_compound("MOD", $1, $3);
    }
    | postfix_expr INC {
        sem_check_step(&$1, "++", @2.first_line);                  /* [YOUSSEF] */
        if ($1.sym) { sym_mark_used((Symbol *)$1.sym); sym_mark_init((Symbol *)$1.sym); }
        gen_step("ADD", $1);
    }
    | postfix_expr DEC {
        sem_check_step(&$1, "--", @2.first_line);                  /* [YOUSSEF] */
        if ($1.sym) { sym_mark_used((Symbol *)$1.sym); sym_mark_init((Symbol *)$1.sym); }
        gen_step("SUB", $1);
    }
    | INC postfix_expr {
        sem_check_step(&$2, "++", @1.first_line);                  /* [YOUSSEF] */
        if ($2.sym) { sym_mark_used((Symbol *)$2.sym); sym_mark_init((Symbol *)$2.sym); }
        gen_step("ADD", $2);
    }
    | DEC postfix_expr {
        sem_check_step(&$2, "--", @1.first_line);                  /* [YOUSSEF] */
        if ($2.sym) { sym_mark_used((Symbol *)$2.sym); sym_mark_init((Symbol *)$2.sym); }
        gen_step("SUB", $2);
    }
    ;

/* [SEIF]: control-flow quads.
 *   law (c) S             c; JZ c Lelse; S; LABEL Lelse
 *   law (c) S gher_kda T  c; JZ c Lelse; S; JMP Lend; LABEL Lelse; T; LABEL Lend
 * if_head is shared by both forms so they still differ only at gher_kda. */
if_head
    : IF '(' header_expr rparen {
        sem_check_condition(&$3, "law", @1.first_line);            /* [YOUSSEF] */
        $$ = new_label();
        emit("JZ", $3.place, NULL, $$);
    }
    ;

if_stmt
    : if_head statement %prec LOWER_THAN_ELSE {
        emit_label($1);
    }
    | if_head statement ELSE {
        $<sval>$ = new_label();
        emit_jump($<sval>$);
        emit_label($1);
      }
      statement {
        emit_label($<sval>4);
      }
    ;

/* LABEL Lstart; c; JZ c Lend; S; JMP Lstart; LABEL Lend   (kammel -> Lstart) */
while_stmt
    : WHILE {
        $<sval>$ = new_label();
        emit_label($<sval>$);
      }
      '(' header_expr rparen {
        sem_check_condition(&$4, "toolma", @1.first_line);         /* [YOUSSEF] */
        push_aux_scope(SCOPE_LOOP, "while");
        $<ival>$ = ctrl_push(CF_LOOP);
        CtrlFrame *f = ctrl_at($<ival>$);
        f->l_start = f->l_cont = $<sval>2;
        f->l_end = new_label();
        emit("JZ", $4.place, NULL, f->l_end);
      }
      statement {
        CtrlFrame *f = ctrl_at($<ival>6);
        if (f) {
            emit_jump(f->l_start);
            emit_label(f->l_end);
        }
        ctrl_pop_to($<ival>6);
        scope_pop();
      }
    ;

/* LABEL Lstart; S; LABEL Lcont; c; JZ c Lstart; LABEL Lend
 * (repeat S until c is true; kammel -> Lcont, which re-tests c) */
repeat_stmt
    : REPEAT {
        push_aux_scope(SCOPE_LOOP, "repeat");
        $<ival>$ = ctrl_push(CF_LOOP);
        CtrlFrame *f = ctrl_at($<ival>$);
        f->l_start = new_label();
        f->l_cont  = new_label();
        f->l_end   = new_label();
        emit_label(f->l_start);
      }
      statement UNTIL {
        CtrlFrame *f = ctrl_at($<ival>2);
        if (f) emit_label(f->l_cont);
      }
      '(' header_expr rparen semi {
        sem_check_condition(&$7, "lehad", @3.first_line);          /* [YOUSSEF] */
        CtrlFrame *f = ctrl_at($<ival>2);
        if (f) {
            emit("JZ", $7.place, NULL, f->l_start);
            emit_label(f->l_end);
        }
        ctrl_pop_to($<ival>2);
        scope_pop();
      }
    ;

/* init; LABEL Lcond; c; JZ c Lend; JMP Lbody; LABEL Lcont; update; JMP Lcond;
 * LABEL Lbody; S; JMP Lcont; LABEL Lend
 * The update is parsed before the body, so the body jumps back to it.
 * An empty condition loops forever (no JZ). kammel -> Lcont (the update). */
for_stmt
    : FOR '(' {
        push_aux_scope(SCOPE_LOOP, "for");
        $<ival>$ = ctrl_push(CF_LOOP);
      }
      for_init ';' {
        CtrlFrame *f = ctrl_at($<ival>3);
        if (f) {
            f->l_start = new_label();
            emit_label(f->l_start);
        }
      }
      expr_opt ';' {
        CtrlFrame *f = ctrl_at($<ival>3);
        if (f) {
            f->l_end  = new_label();
            f->l_body = new_label();
            f->l_cont = new_label();
            if ($7.place) emit("JZ", $7.place, NULL, f->l_end);
            emit_jump(f->l_body);
            emit_label(f->l_cont);
        }
      }
      for_update ')' {
        CtrlFrame *f = ctrl_at($<ival>3);
        if (f) {
            emit_jump(f->l_start);
            emit_label(f->l_body);
        }
      }
      statement {
        CtrlFrame *f = ctrl_at($<ival>3);
        if (f) {
            emit_jump(f->l_cont);
            emit_label(f->l_end);
        }
        ctrl_pop_to($<ival>3);
        scope_pop();
      }
    ;

for_init
    : /* empty */
    | assignment
    | type IDENTIFIER '=' expr {
        sem_check_decl($2, @2.first_line, &$4, 0, 0, NULL);        /* [YOUSSEF] */
        Symbol *s = sym_insert(current_scope, $2,
                               $1.class_name ? SYM_OBJECT : SYM_VAR,
                               $1, @2.first_line);
        sym_mark_init(s);
        emit("ASSIGN", coerce_place(&$4, $1.kind), NULL, $2);   /* [SEIF] */
    }
    | error              /* [YOUSSEF] recovery: broken init, resume at ';' */
    ;

for_update
    : /* empty */
    | assignment
    | error              /* [YOUSSEF] recovery: broken update, resume at ')' */
    ;

expr_opt
    : /* empty */   { $$ = make_expr(TYPE_BOOL, NULL, NULL, yylineno); }
    | expr          {
        sem_check_condition(&$1, "lef", @1.first_line);            /* [YOUSSEF] */
        $$ = $1;
    }
    | error         { $$ = syntax_error_expr(@1.first_line); }     /* [YOUSSEF] recovery */
    ;

/* [YOUSSEF] The parenthesized expression of law / toolma / lehad / hasab.
 * A broken one is reported once and the statement is still parsed, so the
 * loop or switch it opens is closed again. */
header_expr
    : expr          { $$ = $1; }
    | error         { $$ = syntax_error_expr(@1.first_line); }
    ;

/* [YOUSSEF] `law (x > 0 {`: the missing ')' is reported and the body is still
 * parsed, instead of skipping everything up to the next ')' in the file. */
rparen
    : ')'
    | error
    ;
/* Also closes function / method / constructor headers and calls: `rakam f( {`
 * reports the missing ')' and still parses the body. */

/* [SEIF]: v; then per clause (see gen_switch_clause)
 *   law_kan k:  [JMP Lfall]; [LABEL Ltest]; EQ v k t; JZ t Lnext; [LABEL Lfall]; body
 *   ay_haga:    [JMP Lfall]; [LABEL Ltest]; [LABEL Lfall]; body
 * and finally [LABEL Lnext]; LABEL Lend.  khalas -> Lend. */
switch_stmt
    : SWITCH '(' header_expr rparen '{' {
        push_aux_scope(SCOPE_SWITCH, "switch");
        $<ival>$ = ctrl_push(CF_SWITCH);
        CtrlFrame *f = ctrl_at($<ival>$);
        f->l_end    = new_label();
        f->sw_value = xstrdup($3.place);
        f->sw_type  = $3.type;
        sem_switch_begin(&$3, @1.first_line);                      /* [YOUSSEF] */
      }
      case_list default_opt '}' {
        CtrlFrame *f = ctrl_at($<ival>6);
        if (f) {
            if (f->sw_next) emit_label(f->sw_next);
            emit_label(f->l_end);
        }
        ctrl_pop_to($<ival>6);
        scope_pop();
      }
    ;

case_list
    : /* empty */
    | case_list case_clause
    ;

case_clause
    : CASE case_label ':' {
        sem_check_case_label(&$2, @1.first_line);                  /* [YOUSSEF] */
        gen_switch_clause(&$2);
      }
      stmt_list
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
    | error { $$ = syntax_error_expr(@1.first_line); }   /* [YOUSSEF] recovery */
    ;

default_opt
    : /* empty */
    | DEFAULT ':' { gen_switch_clause(NULL); } stmt_list
    ;

/* ================= expressions ================= */

/* [SEIF]: emit binary/unary quads & propagate $$.place.
 * [YOUSSEF]: operand type checking & constant div-by-zero checks. */
expr
    : expr OR  expr         { $$ = gen_binary("OR",  BIN_LOGIC, $1, $3, yylineno); sem_check_binary("||", &$1, &$3, &$$, @2.first_line); }
    | expr AND expr         { $$ = gen_binary("AND", BIN_LOGIC, $1, $3, yylineno); sem_check_binary("&&", &$1, &$3, &$$, @2.first_line); }
    | expr EQ  expr         { $$ = gen_binary("EQ",  BIN_REL,   $1, $3, yylineno); sem_check_binary("==", &$1, &$3, &$$, @2.first_line); }
    | expr NE  expr         { $$ = gen_binary("NE",  BIN_REL,   $1, $3, yylineno); sem_check_binary("!=", &$1, &$3, &$$, @2.first_line); }
    | expr '<' expr         { $$ = gen_binary("LT",  BIN_REL,   $1, $3, yylineno); sem_check_binary("<", &$1, &$3, &$$, @2.first_line); }
    | expr '>' expr         { $$ = gen_binary("GT",  BIN_REL,   $1, $3, yylineno); sem_check_binary(">", &$1, &$3, &$$, @2.first_line); }
    | expr LE  expr         { $$ = gen_binary("LE",  BIN_REL,   $1, $3, yylineno); sem_check_binary("<=", &$1, &$3, &$$, @2.first_line); }
    | expr GE  expr         { $$ = gen_binary("GE",  BIN_REL,   $1, $3, yylineno); sem_check_binary(">=", &$1, &$3, &$$, @2.first_line); }
    | expr '+' expr         { $$ = gen_binary("ADD", BIN_ARITH, $1, $3, yylineno); sem_check_binary("+", &$1, &$3, &$$, @2.first_line); }
    | expr '-' expr         { $$ = gen_binary("SUB", BIN_ARITH, $1, $3, yylineno); sem_check_binary("-", &$1, &$3, &$$, @2.first_line); }
    | expr '*' expr         { $$ = gen_binary("MUL", BIN_ARITH, $1, $3, yylineno); sem_check_binary("*", &$1, &$3, &$$, @2.first_line); }
    | expr '/' expr         { $$ = gen_binary("DIV", BIN_ARITH, $1, $3, yylineno); sem_check_binary("/", &$1, &$3, &$$, @2.first_line); }
    | expr '%' expr         { $$ = gen_binary("MOD", BIN_MOD,   $1, $3, yylineno); sem_check_binary("%", &$1, &$3, &$$, @2.first_line); }
    | '-' expr %prec UMINUS { $$ = gen_unary("NEG", $2, $2.type,   yylineno); sem_check_unary("-", &$2, &$$, @1.first_line); }
    | '!' expr              { $$ = gen_unary("NOT", $2, TYPE_BOOL, yylineno); sem_check_unary("!", &$2, &$$, @1.first_line); }
    | postfix_expr {
        sem_check_rvalue(&$1, @1.first_line);   /* [YOUSSEF] function/class used as a value, use before init */
        /* Mark symbol read/used only when postfix_expr is evaluated as a value. */
        if ($1.sym) sym_mark_used((Symbol *)$1.sym);
        $$ = to_rvalue($1);   /* [SEIF]: a[i] read -> ARR_LOAD */
    }
    | literal               { $$ = $1; }
    | '(' expr ')'          { $$ = $2; }
    | NEW IDENTIFIER '(' arg_list_opt ')' {
        $$ = make_new($2, $4, @2.first_line);   /* [YASSIN] */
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
            SEM_ERROR(@1.first_line, "undeclared %s '%s'",
                      yychar == '.' ? "object" : "identifier", $1);   /* [YASSIN]: obj.x, obj.m() */
        }
        $$.is_lvalue = 1;
    }
    | THIS {
        /* [YASSIN]: leave sym NULL so `ana` is not recorded as a use of the class symbol. */
        if (current_class) {
            $$ = make_expr(TYPE_OBJECT, current_class->name, "this", @1.first_line);
        } else {
            SEM_ERROR(@1.first_line, "ana used outside a class");
            $$ = make_expr(TYPE_UNKNOWN, NULL, "this", @1.first_line);
        }
        $$.is_lvalue = 0;
    }
    | IDENTIFIER '(' arg_list_opt rparen {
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
        /* [SEIF]: result temp, NULL for wala_haga. [YASSIN]: m() is ana.m() inside a class */
        $$.place = (fn && fn->kind == SYM_METHOD && current_class)
                   ? gen_method_call("this", current_class->name, $1, fn, $3)
                   : gen_call($1, fn, $3);
        sem_check_call($1, fn, $3, @1.first_line, &$$);   /* [YOUSSEF] */
    }
    | postfix_expr '.' IDENTIFIER {
        $$ = make_attr_ref($1, $3, @3.first_line);          /* [YASSIN] */
    }
    | postfix_expr '.' IDENTIFIER '(' arg_list_opt ')' {
        $$ = make_method_call($1, $3, $5, @3.first_line);   /* [YASSIN] */
    }
    | postfix_expr '[' expr ']' {
        sem_check_index(&$1, &$3, @2.first_line);   /* [YOUSSEF] array type, rakam index, constant range */
        /* [SEIF]: emit ARR_LOAD/store info. */
        /* Defer the read until expr or a read-modify-write action, just
         * as for a scalar. The index expression has its own read tracking. */
        $1 = to_rvalue($1);   /* [SEIF]: never drop an index (a[i][j] is not 1-D) */
        $$ = make_expr($1.type, $1.class_name, $1.place, yylineno);
        $$.is_array = 0;
        $$.sym = $1.sym;
        $$.is_lvalue = 1;
        /* [SEIF]: index place (see is_elem_ref). [YASSIN]: for t.scores[i],
         * to_rvalue already loaded the array reference with GET_ATTR. */
        $$.sval = xstrdup($3.place ? $3.place : "-");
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
    /* [YOUSSEF] recovery: a broken argument is reported once; the call is not re-checked.
     * (A broken first argument is caught by rparen instead, to stay conflict-free.) */
    | arg_list ',' error { $$ = arg_list_append($1, syntax_error_expr(@3.first_line)); }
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
