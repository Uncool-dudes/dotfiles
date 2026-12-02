# Shared body of schema-parity and schema-drift. The nix wrapper prepends
# PARITY_SQL (path of the catalog query) and MODE=parity|drift. Both spin up a
# throwaway postgres, apply migrations, and diff catalogs; they differ only in
# the reference side: parity diffs against a schema.sql loaded into a second
# DB, drift diffs against a live database (read-only) at its applied version.

[ "$MODE" = parity ] || [ "$MODE" = drift ] || { echo "MODE must be parity or drift" >&2; exit 3; }
prog="schema-$MODE"

usage() {
  if [ "$MODE" = drift ]; then
    cat <<EOF
Usage: $prog [--table <name>] [--exclude-schema <schema> ...] <migrations-dir> <live-conninfo>

Compares the schema of the live database at <live-conninfo> (postgres://... or
"service=foo dbname=bar") with what <migrations-dir> produces. Strictly
read-only on the live side. Migrations are applied in a throwaway local
postgres (unix socket only, removed on exit) only up to and including the
version the live database reports, so a database that is merely behind is not
drift; pending files are listed separately. Without a version table, all
migrations are applied. Supports golang-migrate (*.up.sql) and tern
(NNN_name.sql) layouts.

Not compared: extension-member objects, schemas pg_* and information_schema,
--exclude-schema schemas, the version table, extensions the migrations do not
create, ownership and grants.

  --table <name>           version table (default schema_migrations, or
                           schema_version for tern; x-migrations-table in a
                           golang-migrate URL is honoured)
  --exclude-schema <name>  skip a schema (repeatable)

Exit codes:
  0  no drift
  1  drift
  2  migration failed to apply, live db dirty, or live version not in dir
  3  usage or connection error
EOF
  else
    cat <<EOF
Usage: $prog [--twice] <migrations-dir> <schema.sql>

Checks that applying <migrations-dir> from scratch yields the same schema as
<schema.sql>. Runs in a throwaway local postgres (unix socket only, removed on
exit). Supports golang-migrate (*.up.sql) and tern (NNN_name.sql, only the part
above the "create above / drop below" marker) layouts.

  --twice  also re-apply every migration except the lowest-numbered one, each in
           its own transaction, and report those that are not rerunnable

Exit codes:
  0  schemas match (and all migrations rerunnable with --twice)
  1  schemas differ, or a migration is not rerunnable
  2  a migration or schema.sql failed to apply
  3  usage error
EOF
  fi
}

twice=0
table_opt=
excluded=()
while [ $# -gt 0 ]; do
  case "$1" in
  --twice) [ "$MODE" = parity ] || { usage >&2; exit 3; }; twice=1; shift ;;
  --table)
    [ "$MODE" = drift ] && [ $# -ge 2 ] || { usage >&2; exit 3; }
    table_opt=$2; shift 2 ;;
  --exclude-schema)
    [ "$MODE" = drift ] && [ $# -ge 2 ] || { usage >&2; exit 3; }
    [[ $2 =~ ^[A-Za-z0-9_]+$ ]] || { echo "$prog: bad schema name: $2" >&2; exit 3; }
    excluded+=("$2"); shift 2 ;;
  -h | --help) usage; exit 0 ;;
  -*) usage >&2; exit 3 ;;
  *) break ;;
  esac
done
[ $# -eq 2 ] || { usage >&2; exit 3; }
dir=$1
[ -d "$dir" ] || { echo "$prog: not a directory: $dir" >&2; exit 3; }
dir=$(cd "$dir" && pwd)
if [ "$MODE" = parity ]; then
  schema=$2
  [ -f "$schema" ] || { echo "$prog: not a file: $schema" >&2; exit 3; }
  schema=$(cd "$(dirname "$schema")" && pwd)/$(basename "$schema")
else
  conninfo=$2
fi

# --- migration files, in version order ------------------------------------

if [ -n "$(find "$dir" -maxdepth 1 -name '*.up.sql' -print -quit)" ]; then
  layout=golang-migrate
  file_re='^([0-9]+)_.*\.up\.sql$'
else
  layout=tern
  file_re='^([0-9]+)_.*\.sql$'
fi

mapfile -t sorted < <(
  for path in "$dir"/*.sql; do
    f=${path##*/}
    if [[ $f =~ $file_re ]]; then
      printf '%d\t%s\n' "$((10#${BASH_REMATCH[1]}))" "$path"
    fi
  done | sort -n
)
[ ${#sorted[@]} -gt 0 ] || { echo "$prog: no migration files in $dir" >&2; exit 3; }
versions=()
files=()
for entry in "${sorted[@]}"; do
  versions+=("${entry%%$'\t'*}")
  files+=("${entry#*$'\t'}")
done

# --- scratch dir and cleanup ----------------------------------------------

tmp=
# shellcheck disable=SC2329 # invoked via trap
cleanup() {
  [ -n "$tmp" ] || return 0
  pg_ctl -D "$tmp/data" -m immediate -s stop >/dev/null 2>&1 || true
  rm -rf "$tmp"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP
trap 'exit 141' PIPE

# The unix socket path (<dir>/.s.PGSQL.5432) must stay under the ~104 byte
# sun_path limit on macOS, and TMPDIR there is long.
tmp_base=${TMPDIR:-/tmp}
tmp=$(mktemp -d "${tmp_base%/}/$prog.XXXXXX")
if [ $((${#tmp} + 20)) -ge 100 ]; then
  rmdir "$tmp"
  tmp=$(mktemp -d "/tmp/$prog.XXXXXX")
fi

# --- live side (drift): version, before any local postgres exists ----------

# Catalog query parameters; drift narrows them below.
excl_schemas='{}'
skip_tables='{schema_migrations,schema_version}'
only_ext=

live_psql() {
  PGOPTIONS='-c default_transaction_read_only=on -c statement_timeout=30000' PGAPPNAME=$prog \
    psql -d "$conninfo" -XAtq -v ON_ERROR_STOP=1 -F $'\t' "$@"
}

if [ "$MODE" = drift ]; then
  table=$table_opt
  if [ "$layout" = golang-migrate ]; then
    # golang-migrate URLs may carry x-migrations-table; libpq rejects any x-*
    # parameter, so pick the table out of it and strip the rest.
    if [[ $conninfo =~ [?\&]x-migrations-table=([^\&]+) ]]; then
      table=${table:-${BASH_REMATCH[1]}}
    fi
    conninfo=$(printf '%s' "$conninfo" | sed -E 's/[?&]x-[a-z-]+=[^&]*//g; s/^([^?]*)&/\1?/')
    table=${table:-schema_migrations}
  else
    table=${table:-schema_version}
  fi
  [[ $table =~ ^[A-Za-z0-9_.]+$ ]] || { echo "$prog: bad table name: $table" >&2; exit 3; }

  probe=$(live_psql -c "select current_database(), to_regclass('$table') is not null" 2>"$tmp/err") ||
    { cat "$tmp/err" >&2; exit 3; }
  live_db=${probe%%$'\t'*}
  has_table=${probe##*$'\t'}

  live_version=
  dirty=f
  if [ "$has_table" = t ]; then
    if [ "$layout" = golang-migrate ]; then
      rows=$(live_psql -c "select version, dirty from $table" 2>"$tmp/err") ||
        { cat "$tmp/err" >&2; exit 3; }
    else
      rows=$(live_psql -c "select version, false from $table" 2>"$tmp/err") ||
        { cat "$tmp/err" >&2; exit 3; }
    fi
    if [ "$(printf '%s' "$rows" | grep -c .)" -gt 1 ]; then
      echo "$prog: $table has more than one row:" >&2
      printf '%s\n' "$rows" >&2
      exit 2
    fi
    live_version=0
    if [ -n "$rows" ]; then
      IFS=$'\t' read -r live_version dirty <<<"$rows"
    fi
  fi

  excl_schemas="{$(IFS=,; echo "${excluded[*]:-}")}"
  skip_tables="{schema_migrations,schema_version,$table}"
fi

# --- throwaway cluster ----------------------------------------------------

initdb -D "$tmp/data" -A trust -U postgres --no-sync -E UTF8 --locale=C >"$tmp/initdb.log" 2>&1 ||
  { cat "$tmp/initdb.log" >&2; exit 3; }
pg_ctl -D "$tmp/data" -w -s -l "$tmp/server.log" \
  -o "-c listen_addresses='' -c unix_socket_directories=$tmp -c fsync=off -c full_page_writes=off -c synchronous_commit=off -c shared_buffers=16MB -c max_connections=10" \
  start || { cat "$tmp/server.log" >&2; exit 3; }

# Scoped to local commands: exporting PGHOST would redirect a partial live
# conninfo (e.g. "dbname=x") to the throwaway cluster.
local_pg() {
  PGHOST=$tmp PGUSER=postgres PGOPTIONS='-c client_min_messages=warning' "$@"
}

local_pg createdb mig
[ "$MODE" = drift ] || local_pg createdb ref

# --- apply ----------------------------------------------------------------

# Prints the sql to run for a migration file. tern keeps the down half below a
# marker, and its templating cannot be evaluated here.
sql_of() {
  if [ "$layout" = golang-migrate ]; then
    cat "$1"
    return
  fi
  if grep -q '{{' "$1"; then
    echo "$prog: tern template syntax not supported: $1" >&2
    return 1
  fi
  sed '/^---- create above \/ drop below ----/q' "$1"
}

# run_sql <db> <sql-file>; psql's stderr is left in $tmp/err.
run_sql() {
  local_pg psql -X -q -v ON_ERROR_STOP=1 -1 -d "$1" -f "$2" >/dev/null 2>"$tmp/err"
}

apply_migration() {
  sql_of "$2" >"$tmp/current.sql" 2>"$tmp/err" || return 1
  run_sql "$1" "$tmp/current.sql"
}

fail_apply() {
  echo "$prog: failed to apply $1:" >&2
  sed "s#$tmp/current.sql#$1#" "$tmp/err" >&2
  exit 2
}

# Fills catalog_args with the psql arguments that run the catalog query.
set_catalog_args() {
  catalog_args=(-v "excl_schemas=$excl_schemas" -v "skip_tables=$skip_tables" -v "only_ext=$only_ext" -f "$PARITY_SQL")
}

# catalog <db> <out-file>: catalog of a local database.
catalog() {
  set_catalog_args
  local_pg psql -X -Atq -v ON_ERROR_STOP=1 -d "$1" "${catalog_args[@]}" >"$2"
}

# --- drift: expected = migrations up to the live version, vs live ----------

if [ "$MODE" = drift ]; then
  applied=0
  pending=()
  for i in "${!files[@]}"; do
    if [ -n "$live_version" ] && [ "${versions[$i]}" -gt "$live_version" ]; then
      pending+=("${files[$i]##*/}")
      continue
    fi
    apply_migration mig "${files[$i]}" || fail_apply "${files[$i]}"
    applied=$((applied + 1))
  done
  expected_label=${live_version:-all}

  if [ "$has_table" != t ]; then
    live_desc="no $table table, so all migrations are applied for comparison"
  elif [ "$live_version" -eq 0 ]; then
    live_desc="version 0, nothing applied"
  else
    live_desc="version $live_version"
  fi
  [ "$dirty" != t ] || live_desc="$live_desc, DIRTY"

  echo "$prog: live db $live_db, $live_desc"
  echo "expected: migrations@$expected_label ($applied of ${#files[@]} files applied)"
  echo "pending:  ${#pending[@]}"
  for f in "${pending[@]}"; do echo "  $f"; done

  status=0
  if [ "$dirty" = t ]; then
    echo "WARNING: live db is DIRTY: migration $live_version failed partway. The diff below may be a half-applied migration, not drift."
    status=2
  fi
  if [ -n "$live_version" ] && [ "$live_version" -gt 0 ]; then
    known=0
    for v in "${versions[@]}"; do
      [ "$v" -ne "$live_version" ] || known=1
    done
    if [ $known -eq 0 ]; then
      echo "WARNING: live version $live_version matches no file in $dir; the expected side is approximate."
      status=2
    fi
  fi

  catalog mig "$tmp/exp.txt"
  # Extensions the live side has beyond the migrations belong to the platform.
  only_ext="{$(sed -n 's/^extension //p' "$tmp/exp.txt" | paste -sd, -)}"
  set_catalog_args
  live_psql "${catalog_args[@]}" >"$tmp/live.txt" 2>"$tmp/err" || { cat "$tmp/err" >&2; exit 3; }

  if diff -u --label "expected(migrations@$expected_label)" --label live "$tmp/exp.txt" "$tmp/live.txt"; then
    echo "$prog: no drift ($(wc -l <"$tmp/exp.txt") objects)"
  else
    [ $status -ne 0 ] || status=1
    echo "$prog: DRIFT ($({ diff "$tmp/exp.txt" "$tmp/live.txt" || true; } | grep -c '^[<>]') lines)"
  fi
  exit $status
fi

# --- parity: migrations from scratch vs schema.sql -------------------------

for f in "${files[@]}"; do
  apply_migration mig "$f" || fail_apply "$f"
done
run_sql ref "$schema" || fail_apply "$schema"

catalog mig "$tmp/mig.txt"
catalog ref "$tmp/ref.txt"

status=0
if diff -u --label migrations --label schema.sql "$tmp/mig.txt" "$tmp/ref.txt"; then
  summary="schemas match ($(wc -l <"$tmp/mig.txt") objects, ${#files[@]} migrations, $layout)"
else
  status=1
  summary="schemas DIFFER ($({ diff "$tmp/mig.txt" "$tmp/ref.txt" || true; } | grep -c '^[<>]') lines)"
fi

# --- rerunnability --------------------------------------------------------

if [ $twice -eq 1 ]; then
  bad=0
  # The lowest-numbered migration is the collapsed init and is never rerun.
  for f in "${files[@]:1}"; do
    if ! apply_migration mig "$f"; then
      echo "NOT RERUNNABLE: $f: $(grep -m1 -o 'ERROR:.*' "$tmp/err" || head -n1 "$tmp/err")"
      bad=$((bad + 1))
    fi
  done
  summary="$summary; $bad of $((${#files[@]} - 1)) reapplied migrations not rerunnable"
  [ $bad -eq 0 ] || status=1
fi

echo "$prog: $summary"
exit $status
