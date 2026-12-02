"""List every SQL write to one table in a source tree, and the columns each sets.

Finds writes that silently rely on column defaults or skip newly added columns.
Reads SQL out of Go string literals and .sql files; no SQL parser, so dynamic
SQL is reported under "unparsed mentions" instead of being guessed at.
"""

import argparse
import bisect
import os
import re
import sys
from dataclasses import dataclass, field
from pathlib import Path

PROG = "table-writers"
SKIP_DIRS = {".git", "node_modules"}
CONSTRAINT_START = re.compile(r"\s*(CONSTRAINT|PRIMARY|UNIQUE|FOREIGN|CHECK|LIKE|EXCLUDE)\b", re.I)
# Words that make a literal containing the table name look like SQL. UPDATE and
# INSERT alone are left out: "failed to update users" is an error message.
SQL_HINT = re.compile(r"\b(SELECT|FROM|JOIN|INTO|VALUES|WHERE|SET|TRUNCATE|COPY|ALTER|DELETE)\b", re.I)
CLAUSE_END = re.compile(r"(WHERE|FROM|RETURNING)\b", re.I)
SET_END = re.compile(r"(WHERE|RETURNING)\b", re.I)
ON_CONFLICT = re.compile(r"ON\s+CONFLICT\b", re.I)
DO_UPDATE = re.compile(r"DO\s+UPDATE\s+SET\b", re.I)
FUNC_DECL = re.compile(r"^func\s+(?:\([^)]*\)\s*)?(\w+)", re.M)


class Parser(argparse.ArgumentParser):
    def error(self, message):
        self.print_usage(sys.stderr)
        sys.stderr.write(f"{PROG}: {message}\n")
        sys.exit(3)


@dataclass
class Column:
    name: str
    not_null: bool = False
    has_default: bool = False


@dataclass
class Write:
    kind: str
    path: str
    line: int
    func: str
    cols: list | None = None  # None: INSERT without a column list
    conflict: str = ""  # "", "nothing" or "update"
    upsert_cols: list = field(default_factory=list)


# --- tiny SQL text scanner ------------------------------------------------


def blank_comments(s):
    """Blank SQL comments, keeping offsets and newlines so line numbers hold."""
    return re.sub(r"--[^\n]*|/\*.*?\*/", lambda m: re.sub(r"[^\n]", " ", m.group(0)), s, flags=re.S)


def top_chars(s, i=0):
    """Yield (index, char) outside quotes and parens; stops at an unmatched ')'."""
    depth, quote = 0, None
    while i < len(s):
        c = s[i]
        if quote:
            if c == quote:
                if s[i + 1:i + 2] == quote:
                    i += 1
                else:
                    quote = None
        elif c in "'\"":
            quote = c
        elif c == "(":
            depth += 1
        elif c == ")":
            if depth == 0:
                yield i, c
                return
            depth -= 1
        elif depth == 0:
            yield i, c
        i += 1


def is_word_start(s, i):
    return i == 0 or not (s[i - 1].isalnum() or s[i - 1] == "_")


def find_top(s, i, stop=None):
    """Index of the first top-level ';', unmatched ')' or `stop` match, else len(s)."""
    for idx, c in top_chars(s, i):
        if c in ");":
            return idx
        if stop and is_word_start(s, idx) and stop.match(s, idx):
            return idx
    return len(s)


def split_top(s):
    parts, start = [], 0
    for idx, c in top_chars(s):
        if c == ",":
            parts.append(s[start:idx])
            start = idx + 1
    parts.append(s[start:])
    return parts


def close_paren(s, open_idx):
    for idx, c in top_chars(s, open_idx + 1):
        if c == ")":
            return idx
    return -1


def ident(x):
    return x.strip().strip('"').lower().rsplit(".", 1)[-1].strip('"')


def set_columns(s):
    cols = []
    for seg in split_top(s):
        lhs = seg.split("=", 1)[0].strip()
        if lhs.startswith("("):
            cols += [ident(c) for c in lhs.strip("()").split(",")]
        else:
            cols.append(ident(lhs))
    return [c for c in cols if c]


# --- Go source ------------------------------------------------------------


def unescape(s):
    return re.sub(r"\\(.)", lambda m: " " if m.group(1) in "nt" else m.group(1), s, flags=re.S)


def go_literals(src):
    """(offset, content) of every string literal, skipping comments and runes."""
    out, i, n = [], 0, len(src)
    while i < n:
        c, two = src[i], src[i:i + 2]
        if two == "//":
            j = src.find("\n", i)
            i = n if j < 0 else j
        elif two == "/*":
            j = src.find("*/", i + 2)
            i = n if j < 0 else j + 2
        elif c == "`":
            j = src.find("`", i + 1)
            j = n if j < 0 else j
            out.append((i + 1, src[i + 1:j]))
            i = j + 1
        elif c in "\"'":
            j = i + 1
            while j < n and src[j] not in (c, "\n"):
                j += 2 if src[j] == "\\" else 1
            if c == '"':
                out.append((i + 1, unescape(src[i + 1:j])))
            i = j + 1
        else:
            i += 1
    return out


class Source:
    """One file, with offset -> line and line -> enclosing Go func lookups."""

    def __init__(self, rel, text):
        self.rel = rel
        self.text = text
        self.newlines = [m.start() for m in re.finditer("\n", text)]
        self.funcs = [(self.line_at(m.start()), m.group(1)) for m in FUNC_DECL.finditer(text)]

    def line_at(self, offset):
        return bisect.bisect_left(self.newlines, offset) + 1

    def func_at(self, line):
        k = bisect.bisect_right([ln for ln, _ in self.funcs], line) - 1
        return self.funcs[k][1] if k >= 0 else "-"


# --- statement recognition ------------------------------------------------


class Table:
    def __init__(self, name):
        self.name = name.lower()
        self.pat = rf'(?:public\.)?"?{re.escape(self.name)}"?(?![\w$])'
        self.word = re.compile(rf'(?<![\w.])(?:public\.)?"?{re.escape(self.name)}"?(?![\w$])', re.I)
        self.insert = re.compile(rf"\bINSERT\s+INTO\s+(?:ONLY\s+)?{self.pat}(?:\s+AS\s+\w+)?\s*", re.I)
        self.update = re.compile(rf"\bUPDATE\s+(?:ONLY\s+)?{self.pat}(?:\s+(?:AS\s+)?(?!SET\b)\w+)?\s+SET\b", re.I)
        self.delete = re.compile(rf"\bDELETE\s+FROM\s+(?:ONLY\s+)?{self.pat}", re.I)
        self.truncate = re.compile(rf"\bTRUNCATE\s+(?:TABLE\s+)?(?:ONLY\s+)?{self.pat}", re.I)
        self.copy = re.compile(rf"\bCOPY\s+{self.pat}\s*\(", re.I)
        self.create = re.compile(rf"CREATE\s+(?:UNLOGGED\s+)?TABLE\s+(?:IF\s+NOT\s+EXISTS\s+)?{self.pat}\s*\(", re.I)
        self.alter = re.compile(rf"ALTER\s+TABLE\s+(?:ONLY\s+)?{self.pat}\s+(.*?);", re.I | re.S)
        copy_from = r'CopyFrom\s*\([^,]*,\s*pgx\.Identifier\{\s*(?:"public"\s*,\s*)?"%s"\s*\}\s*,\s*\[\]string\{([^}]*)\}'
        self.copy_from = re.compile(copy_from % re.escape(self.name), re.I | re.S)
        self.read = re.compile(r"\b(?:FROM|JOIN)\s+(?:ONLY\s+)?$", re.I)


def parse_insert(m, s):
    pos, cols = m.end(), None
    if s[pos:pos + 1] == "(":
        close = close_paren(s, pos)
        inner = s[pos + 1:close]
        if not re.match(r"\s*(SELECT|WITH|VALUES)\b", inner, re.I):
            cols = [ident(c) for c in split_top(inner)]
            pos = close + 1
    end = find_top(s, pos)
    conflict, upsert_cols = "", []
    idx = find_top(s, pos, ON_CONFLICT)
    if ON_CONFLICT.match(s, idx):
        du = DO_UPDATE.search(s, idx, end)
        if du:
            conflict = "update"
            upsert_cols = set_columns(s[du.end():find_top(s, du.end(), SET_END)])
        else:
            conflict = "nothing"
    return cols, conflict, upsert_cols, end


def statements(tbl, s):
    """Yield (kind, start, end, cols, conflict, upsert_cols) for one SQL text."""
    for m in tbl.insert.finditer(s):
        cols, conflict, upsert_cols, end = parse_insert(m, s)
        yield "INSERT", m.start(), end, cols, conflict, upsert_cols
    for m in tbl.update.finditer(s):
        cols = set_columns(s[m.end():find_top(s, m.end(), CLAUSE_END)])
        yield "UPDATE", m.start(), find_top(s, m.end()), cols, "", []
    for m in tbl.delete.finditer(s):
        yield "DELETE", m.start(), m.end(), [], "", []
    for m in tbl.truncate.finditer(s):
        yield "TRUNCATE", m.start(), m.end(), [], "", []
    for m in tbl.copy.finditer(s):
        close = close_paren(s, m.end() - 1)
        yield "COPY", m.start(), close, [ident(c) for c in split_top(s[m.end():close])], "", []


def scan_sql(tbl, src, base_line, s, writes, attributed, mentions, reads):
    """Scan one SQL text; base_line(i) maps an offset in `s` to a file line."""
    s = blank_comments(s)
    for kind, start, end, cols, conflict, upsert_cols in statements(tbl, s):
        line = base_line(start)
        writes.append(Write(kind, src.rel, line, src.func_at(line), cols, conflict, upsert_cols))
        attributed.update((src.rel, ln) for ln in range(line, base_line(end) + 1))
    for m in tbl.word.finditer(s):
        line = base_line(m.start())
        if (src.rel, line) in attributed:
            continue
        before = s[max(0, m.start() - 30):m.start()]
        (reads if tbl.read.search(before) else mentions).append((src.rel, line))


def scan_file(tbl, root, path, writes, attributed, mentions, reads):
    rel = os.path.relpath(path, root)
    text = path.read_text(errors="replace")
    src = Source(rel, text)
    if path.suffix == ".sql":
        scan_sql(tbl, src, src.line_at, text, writes, attributed, mentions, reads)
        return
    for m in tbl.copy_from.finditer(text):
        line = src.line_at(m.start())
        cols = re.findall(r'"([^"]*)"', m.group(1))
        writes.append(Write("COPY", rel, line, src.func_at(line), [c.lower() for c in cols]))
        attributed.update((rel, ln) for ln in range(line, src.line_at(m.end()) + 1))
    for offset, content in go_literals(text):
        exact = content.strip().strip('"').lower() == tbl.name
        if not (exact or (tbl.word.search(content) and SQL_HINT.search(content))):
            continue
        first = src.line_at(offset)
        scan_sql(tbl, src, lambda i, c=content, f=first: f + c.count("\n", 0, i), content, writes, attributed, mentions, reads)


# --- schema ---------------------------------------------------------------


def parse_column(item):
    m = re.match(r'\s*"?(\w+)"?\s+(.*)', item, re.S)
    if not m:
        return None
    rest = m.group(2)
    return Column(
        m.group(1).lower(),
        not_null=bool(re.search(r"\bNOT\s+NULL\b|\bPRIMARY\s+KEY\b", rest, re.I)),
        has_default=bool(re.search(r"\bDEFAULT\b|\bGENERATED\b.*\bAS\s+IDENTITY\b", rest, re.I)),
    )


def mark_primary_key(cols, spec):
    for name in spec.split(","):
        if ident(name) in cols:
            cols[ident(name)].not_null = True


def apply_alter_clause(cols, clause):
    m = re.match(r"\s*ADD\s+COLUMN\s+(?:IF\s+NOT\s+EXISTS\s+)?(.*)", clause, re.I | re.S)
    if m and (col := parse_column(m.group(1))):
        cols[col.name] = col
    m = re.match(r'\s*ALTER\s+COLUMN\s+"?(\w+)"?\s+SET\s+(DEFAULT|NOT\s+NULL)', clause, re.I)
    if m and m.group(1).lower() in cols:
        col = cols[m.group(1).lower()]
        if m.group(2).upper() == "DEFAULT":
            col.has_default = True
        else:
            col.not_null = True
    m = re.match(r"\s*ADD\s+(?:CONSTRAINT\s+\w+\s+)?PRIMARY\s+KEY\s*\(([^)]*)\)", clause, re.I)
    if m:
        mark_primary_key(cols, m.group(1))


def parse_schema(tbl, text):
    text = blank_comments(text)
    m = tbl.create.search(text)
    if not m:
        return None
    cols = {}
    body = text[m.end():close_paren(text, m.end() - 1)]
    for item in split_top(body):
        pk = re.match(r"\s*(?:CONSTRAINT\s+\w+\s+)?PRIMARY\s+KEY\s*\(([^)]*)\)", item, re.I)
        if pk:
            mark_primary_key(cols, pk.group(1))
        elif not CONSTRAINT_START.match(item) and (col := parse_column(item)):
            cols[col.name] = col
    for alter in tbl.alter.finditer(text):
        for clause in split_top(alter.group(1)):
            apply_alter_clause(cols, clause)
    return cols


def git_root(start):
    for d in [start, *start.parents]:
        if (d / ".git").exists():
            return d
    return None


def find_schema(tbl, root):
    """schema.sql defining the table: under root first, then up to the git root."""
    stop = git_root(root)
    ancestors = []
    for d in root.parents:
        ancestors.append(d / "schema.sql")
        if d == stop:
            break
    candidates = sorted(root.rglob("schema.sql")) + ancestors
    for path in candidates:
        if path.is_file() and tbl.create.search(blank_comments(path.read_text(errors="replace"))):
            return path
    return None


# --- report ---------------------------------------------------------------


def source_files(root, include_tests):
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = sorted(d for d in dirnames if d not in SKIP_DIRS)
        for name in sorted(filenames):
            path = Path(dirpath) / name
            if "/migrations/" in str(path) or name == "schema.sql":
                continue
            if name.endswith(".sql") or (name.endswith(".go") and (include_tests or not name.endswith("_test.go"))):
                yield path


def unset_audit(audit, cols, set_cols):
    return [c for c in audit if c in cols and c not in set_cols]


def describe(w, cols, audit):
    out = [f"{w.kind:<8}{w.path}:{w.line}  {w.func}"]
    if w.cols is None:
        out.append("  columns: (no column list, positional)")
    elif w.cols:
        out.append("  sets: " + ", ".join(w.cols))
    if w.conflict == "nothing":
        out.append("  ON CONFLICT DO NOTHING")
    elif w.conflict == "update":
        out.append("  ON CONFLICT DO UPDATE SET: " + ", ".join(w.upsert_cols))
        missing = unset_audit(audit, cols or {}, w.upsert_cols)
        if missing:
            out.append("  upsert does not set (audit): " + ", ".join(missing))
    if cols is None:
        return out
    if w.kind == "INSERT" and w.cols is not None:
        out += insert_findings(cols, w.cols)
    if w.kind == "UPDATE" and not w.cols:
        out.append("  sets: (none parsed, SET list is probably built dynamically)")
    elif w.kind == "UPDATE":
        missing = unset_audit(audit, cols, w.cols)
        if missing:
            out.append("  does not set (audit): " + ", ".join(missing))
    return out


def insert_findings(cols, given):
    groups = [
        ("relies on default", lambda c: c.has_default),
        ("MISSING NOT NULL (insert will fail)", lambda c: c.not_null and not c.has_default),
        ("left NULL", lambda c: not c.not_null and not c.has_default),
    ]
    out = []
    for label, pred in groups:
        names = [c.name for c in cols.values() if c.name not in given and pred(c)]
        if names:
            out.append(f"  {label}: " + ", ".join(names))
    return out


def never_written(cols, writes):
    if any(w.cols is None for w in writes):
        return []
    written = set()
    for w in writes:
        written.update(w.cols or [])
        written.update(w.upsert_cols)
    return [c for c in cols if c not in written]


def main():
    ap = Parser(prog=PROG, description="List SQL writes to a table and the columns each sets. Always exits 0 unless usage is wrong.")
    ap.add_argument("--schema", help="schema.sql to read columns from (default: auto-find one defining the table)")
    ap.add_argument("--tests", action="store_true", help="also scan *_test.go")
    ap.add_argument("--audit", default="", metavar="COL,COL", help="flag UPDATEs and upserts that do not set these columns when the table has them (needs a schema)")
    ap.add_argument("--reads", action="store_true", help="list FROM/JOIN reads instead of only counting them")
    ap.add_argument("dir")
    ap.add_argument("table")
    args = ap.parse_args()

    root = Path(args.dir).resolve()
    if not root.is_dir():
        ap.error(f"not a directory: {args.dir}")
    tbl = Table(args.table)
    audit = [c.strip().lower() for c in args.audit.split(",") if c.strip()]

    writes, attributed, mentions, reads = [], set(), [], []
    for path in source_files(root, args.tests):
        scan_file(tbl, root, path, writes, attributed, mentions, reads)

    schema_path = Path(args.schema).resolve() if args.schema else find_schema(tbl, root)
    cols = parse_schema(tbl, schema_path.read_text(errors="replace")) if schema_path and schema_path.is_file() else None

    where = f"{schema_path}" if cols is not None else "none found, column checks skipped"
    print(f"{tbl.name}: {len(writes)} writes (schema: {where})")
    for w in writes:
        print("\n".join(describe(w, cols, audit)))
    if cols is not None:
        print("never written: " + (", ".join(never_written(cols, writes)) or "-"))
    print(f"reads (FROM/JOIN, not listed; --reads to list): {len(reads)}")
    if args.reads:
        print("\n".join(f"  {p}:{ln}" for p, ln in sorted(set(reads))))
    print("unparsed mentions:" + ("" if mentions else " -"))
    for p, ln in sorted(set(mentions)):
        print(f"  {p}:{ln}")


if __name__ == "__main__":
    main()
