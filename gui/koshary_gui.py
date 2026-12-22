#!/usr/bin/env python3
"""Koshary GUI: write or open a program, compile it with ./koshary, and see the
quadruples, syntax errors, semantic errors and the symbol table in tabs.

    make                              # build ./koshary first
    python3 gui/koshary_gui.py [file.ksh]

Only the Python standard library (tkinter) is used. The GUI does not change the
compiler: it sends the program to ./koshary on standard input and splits its
output into the four sections. On Windows, when there is no koshary.exe, the
compiler built in WSL (./koshary) is run through `wsl`.
"""
import os
import re
import shutil
import subprocess
import sys
import tkinter as tk
import tkinter.font as tkfont
from tkinter import filedialog, messagebox, ttk

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

SECTIONS = [("quads", "QUADRUPLES"), ("syntax", "SYNTAX ERRORS"),
            ("semantic", "SEMANTIC ERRORS & WARNINGS"), ("symtab", "SYMBOL TABLE")]
HEADER = re.compile(r"^=+ (.+?) =+$")
LINE_REF = re.compile(r"\(line (\d+)|\bline (\d+):")
KEYWORDS = ("rakam kasr harf kalam ah_la wala_haga sabet law gher_kda toolma lef kamel lehad "
            "hasab law_kan ay_haga khalas kammel rag3 fasl gedid ana makshoof serri adeek "
            "edini fady aywa la2 w aw msh").split()

SAMPLE = """\
fasl Counter {
    serri rakam count = 0;
    makshoof wala_haga add(rakam n) {
        count += n;
    }
    makshoof rakam get() { rag3 count; }
}
sabet rakam LIMIT = 3;
rakam twice(rakam v) { rag3 v * 2; }
Counter c = gedid Counter();
lef (rakam i = 0; i < LIMIT; i++) {
    c.add(twice(i));
}
adeek(c.get());
"""

# colours of the project report
NAVY, TEAL, ORANGE = "#102d40", "#007368", "#f2a65a"
ERR_BG, WARN_BG, OK_BG = "#fde2e1", "#fff1d6", "#e3f4ec"


# ---------------------------------------------------------------- compiler
def compiler_command():
    """The command that runs the compiler, or None if it is not built."""
    if os.environ.get("KOSHARY"):
        return [os.environ["KOSHARY"]]
    native = os.path.join(ROOT, "koshary")
    if os.name == "nt":
        exe = os.path.join(ROOT, "koshary.exe")
        if os.path.exists(exe):
            return [exe]
        if shutil.which("wsl") and os.path.exists(native):
            return ["wsl", "-e", "./koshary"]
        return None
    return [native] if os.path.exists(native) else None


def run(cmd, data=b""):
    flags = 0x08000000 if os.name == "nt" else 0  # CREATE_NO_WINDOW: no console flash
    return subprocess.run(cmd, input=data, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                          cwd=ROOT, timeout=60, creationflags=flags)


def parse_output(text):
    """Split the compiler output into its four sections and the summary line."""
    names = {title: key for key, title in SECTIONS}
    parts = {key: [] for key, _ in SECTIONS}
    current, summary = None, ""
    for line in text.splitlines():
        m = HEADER.match(line.strip())
        if m and m.group(1) in names:
            current = names[m.group(1)]
        elif line.startswith(("Tamam ya basha", "Mesh tamam ya basha")):
            summary, current = line.strip(), None
        elif current:
            parts[current].append(line.rstrip())
    return {k: "\n".join(v).strip("\n") for k, v in parts.items()}, summary


def diagnostics(section, text):
    """(line in the output, source line, 'error' or 'warning') for each message."""
    found = []
    for i, line in enumerate(text.split("\n"), start=1):
        m = LINE_REF.search(line)
        if m:
            kind = "warning" if "[WARNING]" in line else "error"
            found.append((i, int(m.group(1) or m.group(2)), kind))
    return found


# ---------------------------------------------------------------- window
class App:
    def __init__(self, root, path=None):
        self.root, self.path, self.dirty = root, None, False
        sw, sh = root.winfo_screenwidth(), root.winfo_screenheight()
        root.geometry("%dx%d+%d+%d" % (sw * 0.86, sh * 0.82, sw * 0.07, sh * 0.06))
        root.minsize(900, 500)
        families = set(tkfont.families())
        mono = next((f for f in ("Consolas", "DejaVu Sans Mono", "Menlo", "Liberation Mono")
                     if f in families), "Courier")
        self.mono = (mono, 11)
        self.mono_small = (mono, 10)
        self._style()
        self._toolbar()
        self._body()
        self.status = tk.Label(root, anchor="w", padx=10, pady=5, font=("TkDefaultFont", 10),
                               text="Press Compile (F5) to run the compiler.")
        self.status.pack(fill="x", side="bottom")
        for key, fn in (("<F5>", self.compile), ("<Control-Return>", self.compile),
                        ("<Control-o>", self.open), ("<Control-s>", self.save)):
            root.bind(key, lambda e, fn=fn: (fn(), "break")[1])
        if path:
            self.load(path)
        else:
            self.set_source(SAMPLE)
        self._title()

    # -- layout
    def _style(self):
        s = ttk.Style()
        if "clam" in s.theme_names():
            s.theme_use("clam")
        s.configure("Bar.TFrame", background=NAVY)
        s.configure("Bar.TLabel", background=NAVY, foreground="white", font=("TkDefaultFont", 13, "bold"))
        s.configure("Accent.TButton", background=ORANGE, foreground=NAVY, font=("TkDefaultFont", 10, "bold"))
        s.map("Accent.TButton", background=[("active", "#f6bd83")])
        s.configure("TNotebook.Tab", padding=(12, 4))

    def _toolbar(self):
        bar = ttk.Frame(self.root, style="Bar.TFrame", padding=(10, 6))
        bar.pack(fill="x")
        ttk.Label(bar, text="Koshary", style="Bar.TLabel").pack(side="left", padx=(0, 16))
        ttk.Button(bar, text="Open...", command=self.open).pack(side="left", padx=2)
        ttk.Button(bar, text="Save", command=self.save).pack(side="left", padx=2)
        self.examples = sorted(os.path.relpath(os.path.join(d, f), ROOT).replace(os.sep, "/")
                               for d, _, files in os.walk(os.path.join(ROOT, "tests"))
                               for f in files if f.endswith(".ksh"))
        self.example = ttk.Combobox(bar, values=self.examples, width=44, state="readonly")
        self.example.set("Examples (test programs)...")
        self.example.bind("<<ComboboxSelected>>", lambda e: self.load(os.path.join(ROOT, self.example.get())))
        self.example.pack(side="left", padx=10)
        ttk.Button(bar, text="Compile  (F5)", style="Accent.TButton", command=self.compile).pack(side="left", padx=2)
        ttk.Button(bar, text="Build compiler", command=self.build).pack(side="right", padx=2)

    def _body(self):
        pane = ttk.PanedWindow(self.root, orient="horizontal")
        pane.pack(fill="both", expand=True)

        left = ttk.Frame(pane)
        self.gutter = tk.Text(left, width=4, padx=4, takefocus=0, bd=0, state="disabled",
                              background="#eef3f5", foreground="#7a8b96", font=self.mono)
        self.editor = tk.Text(left, wrap="none", undo=True, font=self.mono, bd=0, padx=6,
                              insertbackground=NAVY, selectbackground="#cde6e3")
        ysb = ttk.Scrollbar(left, orient="vertical", command=self._yview)
        xsb = ttk.Scrollbar(left, orient="horizontal", command=self.editor.xview)
        self.editor.configure(yscrollcommand=lambda a, b: (ysb.set(a, b), self.gutter.yview_moveto(a)),
                              xscrollcommand=xsb.set)
        self.gutter.grid(row=0, column=0, sticky="ns")
        self.editor.grid(row=0, column=1, sticky="nsew")
        ysb.grid(row=0, column=2, sticky="ns")
        xsb.grid(row=1, column=1, sticky="ew")
        left.rowconfigure(0, weight=1)
        left.columnconfigure(1, weight=1)
        for tag, opts in (("kw", {"foreground": TEAL, "font": self.mono + ("bold",)}),
                          ("str", {"foreground": "#a35200"}), ("num", {"foreground": "#7a3e9d"}),
                          ("com", {"foreground": "#7a8b96"}),
                          ("err", {"background": ERR_BG}), ("warn", {"background": WARN_BG})):
            self.editor.tag_configure(tag, **opts)
        self.gutter.tag_configure("err", background="#f4a6a1", foreground=NAVY)
        self.gutter.tag_configure("warn", background="#f8d28f", foreground=NAVY)
        self.editor.tag_raise("err")
        self.editor.bind("<<Modified>>", self._changed)
        pane.add(left, weight=1)

        self.tabs = ttk.Notebook(pane)
        self.out = {}
        for key, title in SECTIONS:
            frame = ttk.Frame(self.tabs)
            t = tk.Text(frame, wrap="none", font=self.mono_small, bd=0, padx=8, pady=6,
                        state="disabled", background="#fbfcfd")
            ys = ttk.Scrollbar(frame, orient="vertical", command=t.yview)
            xs = ttk.Scrollbar(frame, orient="horizontal", command=t.xview)
            t.configure(yscrollcommand=ys.set, xscrollcommand=xs.set)
            t.grid(row=0, column=0, sticky="nsew")
            ys.grid(row=0, column=1, sticky="ns")
            xs.grid(row=1, column=0, sticky="ew")
            frame.rowconfigure(0, weight=1)
            frame.columnconfigure(0, weight=1)
            t.tag_configure("error", foreground="#b3261e")
            t.tag_configure("warning", foreground="#8a5a00")
            t.tag_configure("head", foreground=TEAL, font=self.mono_small + ("bold",))
            t.tag_configure("link", underline=False)
            self.tabs.add(frame, text=title.title())
            self.out[key] = t
        pane.add(self.tabs, weight=1)
        # the editor gets 42% of the width, the output (wide tables) the rest; set it
        # once the window has its real size
        def place_sash(event):
            if event.width > 200:
                pane.sashpos(0, int(event.width * 0.42))
                pane.unbind("<Configure>")
        pane.bind("<Configure>", place_sash)

    def _yview(self, *args):
        self.editor.yview(*args)
        self.gutter.yview(*args)

    # -- editor
    def set_source(self, text):
        self.editor.delete("1.0", "end")
        self.editor.insert("1.0", text)
        self.editor.edit_reset()
        self.editor.edit_modified(False)
        self.dirty = False
        self._refresh()

    def _changed(self, _event=None):
        # Tk sends <<Modified>> only when the flag changes, so reset it each time
        if self.editor.edit_modified():
            self.editor.edit_modified(False)
            self.dirty = True
            self._refresh()
            self._title()

    def _refresh(self):
        lines = int(self.editor.index("end-1c").split(".")[0])
        self.gutter.configure(state="normal")
        self.gutter.delete("1.0", "end")
        self.gutter.insert("1.0", "\n".join(str(i).rjust(3) for i in range(1, lines + 1)))
        self.gutter.configure(state="disabled")
        self.gutter.yview_moveto(self.editor.yview()[0])
        self._highlight()

    def _highlight(self):
        text = self.editor.get("1.0", "end-1c")
        for tag in ("kw", "str", "num", "com"):
            self.editor.tag_remove(tag, "1.0", "end")
        rules = [("num", r"\b\d+(\.\d+)?\b"), ("kw", r"\b(%s)\b" % "|".join(KEYWORDS)),
                 ("str", r"\"([^\"\\\n]|\\.)*\"?|'([^'\\\n]|\\.)*'"),
                 ("com", r"//[^\n]*|/\*.*?(\*/|$)")]
        for tag, pattern in rules:
            for m in re.finditer(pattern, text, re.S):
                self.editor.tag_add(tag, "1.0+%dc" % m.start(), "1.0+%dc" % m.end())
        for tag in ("num", "kw", "str", "com"):  # later rules win
            self.editor.tag_raise(tag)
        self.editor.tag_raise("err")
        self.editor.tag_raise("warn")

    def goto(self, line):
        self.editor.see("%d.0" % line)
        self.editor.mark_set("insert", "%d.0" % line)
        self.editor.focus_set()

    # -- files
    def load(self, path):
        try:
            with open(path, encoding="utf-8") as f:
                self.set_source(f.read().replace("\r\n", "\n"))
        except OSError as e:
            messagebox.showerror("Open", str(e))
            return
        self.path = path
        self._title()
        self.compile()

    def open(self):
        path = filedialog.askopenfilename(initialdir=os.path.join(ROOT, "tests"),
                                          filetypes=[("Koshary programs", "*.ksh"), ("All files", "*")])
        if path:
            self.load(path)

    def save(self):
        path = self.path or filedialog.asksaveasfilename(defaultextension=".ksh",
                                                         filetypes=[("Koshary programs", "*.ksh")])
        if not path:
            return
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            f.write(self.editor.get("1.0", "end-1c"))
        self.path = path
        self.dirty = False
        self._title()

    def _title(self):
        name = os.path.relpath(self.path, ROOT) if self.path else "untitled"
        star = " *" if self.dirty else ""
        self.root.title("Koshary compiler  \u2014  %s%s" % (name, star))

    # -- compiler
    def compile(self):
        cmd = compiler_command()
        if cmd is None:
            self._status("The compiler is not built yet: press 'Build compiler' or run make.", ERR_BG)
            return
        source = self.editor.get("1.0", "end-1c")
        try:
            result = run(cmd, source.encode("utf-8"))
        except (OSError, subprocess.TimeoutExpired) as e:
            self._status("Could not run %s: %s" % (" ".join(cmd), e), ERR_BG)
            return
        out = result.stdout.decode("utf-8", "replace")
        sections, summary = parse_output(out)
        if not summary and result.returncode not in (0, 1):
            self._status("The compiler failed to run (exit %d): %s" % (
                result.returncode, result.stderr.decode("utf-8", "replace").strip()[:300]), ERR_BG)
            return
        self.editor.tag_remove("err", "1.0", "end")
        self.editor.tag_remove("warn", "1.0", "end")
        self.gutter.tag_remove("err", "1.0", "end")
        self.gutter.tag_remove("warn", "1.0", "end")
        counts = {"error": 0, "warning": 0}
        quad_rows = sum(1 for l in sections["quads"].split("\n") if re.match(r"\d+\s", l))
        for key, title in SECTIONS:
            self._fill(key, sections[key])
        for key in ("syntax", "semantic"):
            for out_line, src_line, kind in diagnostics(key, sections[key]):
                counts[kind] += 1
                self._mark(key, out_line, src_line, kind)
        n_syntax = len(diagnostics("syntax", sections["syntax"]))
        titles = {"quads": "Quadruples (%d)" % quad_rows,
                  "syntax": "Lexical & syntax errors (%d)" % n_syntax,
                  "semantic": "Semantic errors (%d) & warnings (%d)" % (
                      counts["error"] - n_syntax, counts["warning"]),
                  "symtab": "Symbol table"}
        for i, (key, _) in enumerate(SECTIONS):
            self.tabs.tab(i, text=titles[key])
        if counts["error"]:
            self.tabs.select(1 if n_syntax else 2)
        ok = result.returncode == 0
        self._status("%s     (exit status %d)" % (summary or "done", result.returncode), OK_BG if ok else ERR_BG)

    def _fill(self, key, text):
        t = self.out[key]
        t.configure(state="normal")
        t.delete("1.0", "end")
        t.insert("1.0", text or "(none)")
        for i, line in enumerate(t.get("1.0", "end-1c").split("\n"), start=1):
            if line.startswith("[Scope") or line.startswith("#"):
                t.tag_add("head", "%d.0" % i, "%d.end" % i)
        t.configure(state="disabled")

    def _mark(self, key, out_line, src_line, kind):
        tag = "err" if kind == "error" else "warn"
        last = int(self.editor.index("end-1c").split(".")[0])
        if 1 <= src_line <= last:
            if kind == "error":  # an error line is never shown as a warning
                for w in (self.editor, self.gutter):
                    w.tag_remove("warn", "%d.0" % src_line, "%d.0+1l" % src_line)
            if kind == "error" or "err" not in self.editor.tag_names("%d.0" % src_line):
                self.editor.tag_add(tag, "%d.0" % src_line, "%d.0+1l" % src_line)
                self.gutter.tag_add(tag, "%d.0" % src_line, "%d.end" % src_line)
        t = self.out[key]
        name = "goto%d_%d" % (out_line, src_line)
        t.tag_add(kind, "%d.0" % out_line, "%d.end" % out_line)
        t.tag_add(name, "%d.0" % out_line, "%d.end" % out_line)
        t.tag_bind(name, "<Button-1>", lambda e, n=src_line: self.goto(n))
        t.tag_bind(name, "<Enter>", lambda e: t.configure(cursor="hand2"))
        t.tag_bind(name, "<Leave>", lambda e: t.configure(cursor=""))

    def _status(self, text, bg):
        self.status.configure(text=text, background=bg)

    def build(self):
        cmd = ["wsl", "-e", "make"] if os.name == "nt" else ["make"]
        self._status("Building the compiler with: %s ..." % " ".join(cmd), WARN_BG)
        self.root.configure(cursor="watch")
        self.root.update_idletasks()
        try:
            result = run(cmd)
            log = (result.stdout + result.stderr).decode("utf-8", "replace").strip()
            ok = result.returncode == 0
        except (OSError, subprocess.TimeoutExpired) as e:
            log, ok = str(e), False
        finally:
            self.root.configure(cursor="")
        if ok:
            self._status("Compiler built.", OK_BG)
            self.compile()
        else:
            self._status("Build failed.", ERR_BG)
            messagebox.showerror("Build failed", log[-2000:])


def dpi_aware():
    """Sharp text on scaled Windows displays (otherwise Windows blurs the window)."""
    if os.name == "nt":
        try:
            import ctypes
            ctypes.windll.shcore.SetProcessDpiAwareness(1)
        except (AttributeError, OSError):
            pass


def main():
    dpi_aware()
    root = tk.Tk()
    App(root, sys.argv[1] if len(sys.argv) > 1 else None)
    root.mainloop()


if __name__ == "__main__":
    main()
