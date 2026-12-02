prog=pg-owner-audit

usage() {
  cat <<EOT
Usage: $prog [--admin-role <role>] [--expect-owner <role>] [--all-dbs]
             [--include-system] [--limit <n>] <conninfo>

Read-only audit of object ownership and role membership. <conninfo> is any
libpq conninfo: postgres://... or "host=h user=u dbname=d".

On managed Postgres (AlloyDB, Cloud SQL) the admin role is not a superuser and
can only manage objects owned by roles it is a member of. Reports:
  1. databases and owners (flagged when not --expect-owner)
  2. objects per owner per database
  3. owners the admin role is NOT a member of (key finding)
  4. with --expect-owner: example objects owned by someone else (--limit each)
  5. login roles that own objects

Options:
  --admin-role <r>     role that must be a member of every owner (default postgres)
  --expect-owner <r>   role that should own databases and objects
  --all-dbs            audit every connectable non-template database
  --include-system     include pg_catalog, information_schema and extension members
  --limit <n>          examples per database for section 4 (default 20)

Only catalog queries run; no user table rows are read. Objects owned by
pg_database_owner (the public schema) count as owned by the database owner.

Exit codes:
  0  clean
  1  findings: owner outside admin membership, or --expect-owner mismatch
  3  usage or connection error
EOT
}

admin=postgres
expect=
all_dbs=false
sys=false
limit=20
while [ $# -gt 0 ]; do
  case "$1" in
  --admin-role) admin=${2:?--admin-role needs a value}; shift 2 ;;
  --expect-owner) expect=${2:?--expect-owner needs a value}; shift 2 ;;
  --limit) limit=${2:?--limit needs a value}; shift 2 ;;
  --all-dbs) all_dbs=true; shift ;;
  --include-system) sys=true; shift ;;
  -h | --help) usage; exit 0 ;;
  -*) usage >&2; exit 3 ;;
  *) break ;;
  esac
done
[ $# -eq 1 ] || { usage >&2; exit 3; }
conn=$1
[[ $limit =~ ^[0-9]+$ ]] || { echo "$prog: --limit must be a number" >&2; exit 3; }

export PGOPTIONS='-c default_transaction_read_only=on -c statement_timeout=15000'
export PGAPPNAME=$prog

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# psql reads the SQL from stdin so that :'var' interpolation works.
run() {
  local c=$1 sql=$2
  psql "$c" -XAtq -v ON_ERROR_STOP=1 -F $'\t' \
    -v admin="$admin" -v expect="$expect" -v sys="$sys" -v lim="$limit" <<<"$sql"
}

conn_for_db() {
  local name=$1 enc
  if [[ $conn =~ ^postgres(ql)?:// ]]; then
    enc=$(printf '%s' "$name" | od -An -tx1 -v | tr -d '\n' | sed -E 's/ /%/g')
    sed -E "s|^([a-z]+://[^/?#]*)(/[^?#]*)?|\1/$enc|" <<<"$conn"
  elif [[ $conn == *=* ]]; then
    # libpq takes the last occurrence of a repeated key.
    name=${name//\\/\\\\}
    printf "%s dbname='%s'" "$conn" "${name//\'/\\\'}"
  else
    printf "dbname='%s'" "${name//\'/\\\'}"
  fi
}

table() {
  awk -F'\t' '
    { for (i = 1; i <= NF; i++) { c[NR, i] = $i; if (length($i) > w[i]) w[i] = length($i) } if (NF > nf) nf = NF }
    END { for (r = 1; r <= NR; r++) { l = ""; for (i = 1; i <= nf; i++) l = l sprintf("%-*s%s", w[i], c[r, i], i < nf ? "  " : ""); sub(/ +$/, "", l); print "  " l } }'
}

# --- queries -------------------------------------------------------------

sql_dbs="select d.datname, pg_get_userbyid(d.datdba), pg_has_role(:'admin', d.datdba, 'MEMBER'),
  r.rolcanlogin, d.datallowconn and has_database_privilege(d.datname, 'CONNECT')
from pg_database d join pg_roles r on r.oid = d.datdba
where not d.datistemplate order by 1"

# Owned objects with extension members and system schemas filtered out.
# 'implicit' pg_database_owner resolves to the actual database owner.
sql_objs="with fix as (
  select coalesce((select oid from pg_roles where rolname = 'pg_database_owner'), 0) as pdo,
         (select datdba from pg_database where datname = current_database()) as dbo
), objs as (
  select c.relowner as o,
    case c.relkind when 'v' then 'view' when 'm' then 'matview' when 'S' then 'sequence' else 'table' end as kind,
    n.nspname as fsch, n.nspname as sch, c.relname as nm, 'pg_class'::regclass as cls, c.oid as id
  from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where c.relkind in ('r', 'p', 'f', 'v', 'm', 'S')
  union all
  select p.proowner, 'function', n.nspname, n.nspname, p.proname, 'pg_proc'::regclass, p.oid
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  union all
  select t.typowner, 'type', n.nspname, n.nspname, t.typname, 'pg_type'::regclass, t.oid
  from pg_type t join pg_namespace n on n.oid = t.typnamespace
  left join pg_class c on c.oid = t.typrelid
  where t.typcategory <> 'A' and (t.typtype in ('b', 'd', 'e', 'r') or (t.typtype = 'c' and c.relkind = 'c'))
  union all
  select s.nspowner, 'schema', s.nspname, null, s.nspname, 'pg_namespace'::regclass, s.oid from pg_namespace s
  union all
  select e.extowner, 'extension', n.nspname, null, e.extname, 'pg_extension'::regclass, e.oid
  from pg_extension e join pg_namespace n on n.oid = e.extnamespace
), vis as (
  select r.rolname, r.rolcanlogin, o.kind, o.sch, o.nm,
         pg_has_role(:'admin', r.oid, 'MEMBER') as member
  from objs o cross join fix
  join pg_roles r on r.oid = case when o.o = fix.pdo then fix.dbo else o.o end
  where :'sys'::boolean or (
    o.fsch !~ '^pg_(toast|temp)' and o.fsch not in ('pg_catalog', 'information_schema')
    and not exists (select 1 from pg_depend d where d.classid = o.cls and d.objid = o.id and d.deptype = 'e'))
)"

sql_counts="$sql_objs
select current_database(), rolname, member, rolcanlogin, kind, count(*) from vis group by 1, 2, 3, 4, 5 order by 1, 2, 5"

sql_examples="$sql_objs
select current_database(), kind, case when sch is null then nm else sch || '.' || nm end, rolname
from vis where rolname <> :'expect' order by kind, sch, nm limit :lim"

# --- collect -------------------------------------------------------------

if ! run "$conn" "select 1 from pg_roles where rolname = :'admin'" >"$tmp/admin" 2>"$tmp/err"; then
  cat "$tmp/err" >&2
  exit 3
fi
[ -s "$tmp/admin" ] || { echo "$prog: admin role not found: $admin" >&2; exit 3; }

run "$conn" "$sql_dbs" >"$tmp/dbs.tsv" || exit 3

if $all_dbs; then
  targets=()
  while IFS=$'\t' read -r name _ _ _ ok; do
    if [ "$ok" = t ]; then
      targets+=("$name")
    else
      echo "note: skipping $name: not connectable" >&2
    fi
  done <"$tmp/dbs.tsv"
else
  targets=("")
fi

: >"$tmp/all.tsv"
: >"$tmp/ex.tsv"
for name in "${targets[@]}"; do
  if [ -n "$name" ]; then c=$(conn_for_db "$name"); else c=$conn; fi
  if ! run "$c" "$sql_counts" >>"$tmp/all.tsv" 2>"$tmp/err"; then
    if $all_dbs; then
      echo "note: skipping $name: $(head -n1 "$tmp/err")" >&2
      continue
    fi
    cat "$tmp/err" >&2
    exit 3
  fi
  [ -z "$expect" ] || run "$c" "$sql_examples" >>"$tmp/ex.tsv" || exit 3
done

# Databases join the owner rows so a non-member database owner is a finding too.
awk -F'\t' '{ print $1 "\t" $2 "\t" $3 "\t" $4 "\tdatabase\t1" }' "$tmp/dbs.tsv" >"$tmp/dbrows.tsv"

status=0

# --- 1. databases --------------------------------------------------------

echo "== 1. databases"
{
  printf 'database\towner\tflag\n'
  awk -F'\t' -v e="$expect" '{ print $1 "\t" $2 "\t" (e != "" && $2 != e ? "owner != " e : "") }' "$tmp/dbs.tsv"
} | table
if [ -n "$expect" ] && awk -F'\t' -v e="$expect" '$2 != e { f = 1 } END { exit !f }' "$tmp/dbs.tsv"; then
  status=1
fi

# --- 2. objects by owner -------------------------------------------------

echo
echo "== 2. objects by owner"
{
  printf 'database\towner\tschemas\ttables\tviews\tmatviews\tseqs\tfuncs\ttypes\texts\n'
  awk -F'\t' '
    BEGIN { n = split("schema table view matview sequence function type extension", K, " ") }
    { k = $1 SUBSEP $2; if (!(k in seen)) { seen[k] = 1; order[++m] = k }; cnt[k, $5] = $6 }
    END { for (i = 1; i <= m; i++) { split(order[i], p, SUBSEP); l = p[1] "\t" p[2]
      for (j = 1; j <= n; j++) l = l "\t" (cnt[order[i], K[j]] + 0); print l } }' "$tmp/all.tsv"
} | table

# --- 3 and 5. owners by risk ---------------------------------------------

# Prints "owner  dbs  kind=n ..." for owners other than admin; $1 is
# "no-membership" (admin not a member) or "login" (rolcanlogin).
owners_table() {
  cat "$tmp/all.tsv" "$tmp/dbrows.tsv" | awk -F'\t' -v admin="$admin" -v mode="$1" '
    BEGIN { n = split("database schema table view matview sequence function type extension", K, " ") }
    $2 != admin && (mode == "login" ? $4 == "t" : $3 == "f") {
      o = $2; if (!(o in seen)) { seen[o] = 1; order[++m] = o }
      if (!((o, $1) in dbseen)) { dbseen[o, $1] = 1; dbs[o] = dbs[o] (dbs[o] == "" ? "" : ",") $1 }
      cnt[o, $5] += $6
    }
    END { for (i = 1; i <= m; i++) { o = order[i]; s = ""
      for (j = 1; j <= n; j++) if (cnt[o, K[j]]) s = s (s == "" ? "" : " ") K[j] "=" cnt[o, K[j]]
      print o "\t" dbs[o] "\t" s } }'
}

echo
echo "== 3. owners not covered by admin role '$admin'"
rows=$(owners_table no-membership)
if [ -n "$rows" ]; then
  { printf 'owner\tdatabases\tobjects\n'; echo "$rows"; } | table
  status=1
else
  echo "  none"
fi

# --- 4. expected-owner mismatches ----------------------------------------

if [ -n "$expect" ]; then
  echo
  echo "== 4. objects not owned by '$expect' (up to $limit per database)"
  if [ -s "$tmp/ex.tsv" ]; then
    { printf 'database\ttype\tobject\towner\n'; cat "$tmp/ex.tsv"; } | table
    status=1
  else
    echo "  none"
  fi
fi

echo
echo "== 5. login roles owning objects"
rows=$(owners_table login)
if [ -n "$rows" ]; then
  { printf 'owner\tdatabases\tobjects\n'; echo "$rows"; } | table
else
  echo "  none"
fi

exit $status
