# Shared body of migrate-status (golang-migrate) and tern-status (tern).
# The nix wrapper prepends MIG_TOOL=go-migrate|tern; everything tool-specific
# is chosen in check_dir, the rest is common.

prog=${MIG_TOOL/go-migrate/migrate}-status

usage() {
  cat <<EOF
Usage: $prog [--table <name>] <migrations-dir> <pg-url>
       $prog [--table <name>] --all <root> <conninfo-template>

Read-only check of which migrations in <migrations-dir> the database at
<pg-url> has applied. <pg-url> is any libpq conninfo: postgres://... or
"service=foo dbname=bar".

--all checks every directory named "migrations" under <root> (hidden dirs,
node_modules, vendor and symlinks are skipped). The database name is the
migrations dir's parent directory name: <root>/svc/orders/migrations is
database "orders". <conninfo-template> is a conninfo containing {db}, replaced
per database, e.g. "service=staging-ro dbname={db}" or postgres://u@h/{db}.
Prints one row per database (applied and latest version, pending count, state),
sorted by name, then details for every row that is not ok. States: ok pending
DIRTY AHEAD UNKNOWN ERROR no-table no-db. no-db (database missing or refusing
connections) counts as 1 in the exit code unless every database is no-db.

Exit codes:
  0  up to date
  1  pending migrations
  2  inconsistent: dirty, db version not in dir, bad numbering
  3  usage or connection error
With --all: the highest code of any database.
EOF
}

table_opt=
all=
while [ $# -gt 0 ]; do
  case "$1" in
  --table) table_opt=${2:?--table needs a value}; shift 2 ;;
  --all) all=1; shift ;;
  -h | --help) usage; exit 0 ;;
  -*) usage >&2; exit 3 ;;
  *) break ;;
  esac
done
[ $# -eq 2 ] || { usage >&2; exit 3; }

case "$MIG_TOOL" in
go-migrate) file_re='^([0-9]+)_.*\.up\.sql$' ;;
tern) file_re='^([0-9]+)_.*\.sql$' ;;
*)
  echo "$prog: MIG_TOOL must be go-migrate or tern" >&2
  exit 3
  ;;
esac

export PGOPTIONS='-c default_transaction_read_only=on -c statement_timeout=10000'
export PGAPPNAME=$prog
errfile=$(mktemp)
trap 'rm -f "$errfile"' EXIT

# --- one migrations dir against one database ------------------------------

# check_dir <dir> <url> fills r_*: r_status (exit code), r_state, r_err (why
# r_state is ERROR/no-db), r_notes (problem lines), r_nver/r_latest_file/
# r_latest, r_applied/r_applied_desc, r_pending (file names).
check_dir() {
  local dir=$1 url=$2 table=$table_opt
  r_status=0 r_state=ok r_err='' r_notes='' r_nver=0 r_latest=0 r_latest_file=''
  r_applied=0 r_applied_desc='' r_pending=()

  case "$MIG_TOOL" in
  go-migrate)
    # golang-migrate URLs may carry x-migrations-table; libpq rejects any x-*
    # parameter, so pick the table out of it and strip the rest.
    if [[ $url =~ [?\&]x-migrations-table=([^\&]+) ]]; then
      table=${table:-${BASH_REMATCH[1]}}
    fi
    url=$(printf '%s' "$url" | sed -E 's/[?&]x-[a-z-]+=[^&]*//g; s/^([^?]*)&/\1?/')
    table=${table:-schema_migrations}
    ;;
  tern) table=${table:-schema_version} ;;
  esac

  if ! [[ $table =~ ^[A-Za-z0-9_.]+$ ]]; then
    r_status=3 r_state=ERROR r_err="$prog: bad table name: $table"
    return
  fi

  # files
  local -A file_of=()
  local versions=() path f v i
  for path in "$dir"/*; do
    f=${path##*/}
    [[ $f =~ $file_re ]] || continue
    v=$((10#${BASH_REMATCH[1]}))
    if [ -n "${file_of[$v]:-}" ]; then
      r_status=2 r_state=ERROR r_err="$prog: duplicate version $v: ${file_of[$v]} and $f"
      return
    fi
    file_of[$v]=$f
    versions+=("$v")
  done
  if [ ${#versions[@]} -eq 0 ]; then
    r_status=3 r_state=ERROR r_err="$prog: no migration files in $dir"
    return
  fi
  mapfile -t versions < <(printf '%s\n' "${versions[@]}" | sort -n)
  r_nver=${#versions[@]}
  r_latest=${versions[-1]}
  r_latest_file=${file_of[$r_latest]}

  # tern applies by position, so numbering must run 1..N with no holes.
  if [ "$MIG_TOOL" = tern ]; then
    for i in "${!versions[@]}"; do
      if [ "${versions[$i]}" -ne $((i + 1)) ]; then
        r_status=2 r_state=ERROR
        r_err="$prog: numbering gap: expected $((i + 1)), found ${versions[$i]} (${file_of[${versions[$i]}]})"
        return
      fi
    done
  fi

  # database
  local exists rows='' dirty=f
  q() { psql "$url" -XAtq -v ON_ERROR_STOP=1 -F $'\t' -c "$1" 2>"$errfile"; }
  # A missing database is reported per row in --all, not as a failure.
  db_failed() {
    r_status=3 r_state=ERROR r_err=$(<"$errfile")
    if [[ $r_err =~ (database\ \".*\"\ does\ not\ exist|[Cc]onnection\ refused|No\ such\ file\ or\ directory) ]]; then
      r_state=no-db
    fi
  }

  exists=$(q "select to_regclass('$table') is not null") || { db_failed; return; }
  if [ "$exists" = t ]; then
    case "$MIG_TOOL" in
    go-migrate) rows=$(q "select version, dirty from $table") || { db_failed; return; } ;;
    tern) rows=$(q "select version, false from $table") || { db_failed; return; } ;;
    esac
    if [ "$(printf '%s' "$rows" | grep -c .)" -gt 1 ]; then
      r_status=2 r_state=ERROR
      r_err="$prog: $table has more than one row:"$'\n'"$rows"
      return
    fi
    if [ -n "$rows" ]; then
      IFS=$'\t' read -r r_applied dirty <<<"$rows"
    fi
  fi

  if [ "$exists" != t ]; then
    r_applied_desc="no $table table, nothing applied"
  elif [ "$r_applied" -eq 0 ]; then
    r_applied_desc="version 0, nothing applied"
  else
    r_applied_desc="version $r_applied (${file_of[$r_applied]:-not in dir})"
  fi

  if [ "$dirty" = t ]; then
    r_notes+="DIRTY:   migration $r_applied failed partway; fix the schema by hand, then 'migrate force'"$'\n'
    r_status=2 r_state=DIRTY
  fi
  if [ "$r_applied" -ne 0 ] && [ -z "${file_of[$r_applied]:-}" ]; then
    if [ "$r_applied" -gt "$r_latest" ]; then
      r_notes+="AHEAD:   db is past the newest file; dir is stale or a migration file is missing"$'\n'
      if [ "$r_state" = ok ]; then r_state=AHEAD; fi
    else
      r_notes+="UNKNOWN: db version $r_applied matches no file in dir"$'\n'
      if [ "$r_state" = ok ]; then r_state=UNKNOWN; fi
    fi
    r_status=2
  fi

  for v in "${versions[@]}"; do
    if [ "$v" -gt "$r_applied" ]; then r_pending+=("${file_of[$v]}"); fi
  done
  if [ ${#r_pending[@]} -gt 0 ] && [ $r_status -eq 0 ]; then
    r_status=1
    r_state=pending
    if [ "$exists" != t ]; then r_state=no-table; fi
  fi
}

# --- single dir ----------------------------------------------------------

if [ -z "$all" ]; then
  dir=$1
  [ -d "$dir" ] || { echo "$prog: not a directory: $dir" >&2; exit 3; }
  check_dir "$dir" "$2"
  if [ -n "$r_err" ]; then
    printf '%s\n' "$r_err" >&2
    exit "$r_status"
  fi

  echo "dir:     $dir ($r_nver migrations, latest $r_latest_file)"
  echo "db:      $r_applied_desc"
  printf '%s' "$r_notes"
  echo "pending: ${#r_pending[@]}"
  for f in "${r_pending[@]}"; do echo "  $f"; done
  exit "$r_status"
fi

# --- all dirs under a root -----------------------------------------------

root=$1
template=$2
[ -d "$root" ] || { echo "$prog: not a directory: $root" >&2; exit 3; }
[[ $template == *'{db}'* ]] || { echo "$prog: conninfo template has no {db}: $template" >&2; exit 3; }
root=$(cd "$root" && pwd)

# Plain glob walk (no find); globs skip hidden entries, so .git is covered.
find_migrations() {
  local d
  for d in "$1"/*/; do
    d=${d%/}
    if [ -L "$d" ]; then continue; fi
    case ${d##*/} in
    node_modules | vendor) ;;
    migrations) dirs+=("$d") ;;
    *) find_migrations "$d" ;;
    esac
  done
}
shopt -s nullglob
dirs=()
find_migrations "$root"
[ ${#dirs[@]} -gt 0 ] || { echo "$prog: no migrations directories under $root" >&2; exit 3; }

# A repo can mix tools. tern's pattern also matches golang-migrate's
# .up.sql/.down.sql files, so golang-migrate files win when classifying.
dir_kind() {
  local f
  for f in "$1"/*; do
    f=${f##*/}
    if [[ $f =~ ^[0-9]+_.*\.(up|down)\.sql$ ]]; then echo go-migrate; return; fi
  done
  for f in "$1"/*; do
    f=${f##*/}
    if [[ $f =~ ^[0-9]+_.*\.sql$ ]]; then echo tern; return; fi
  done
}

declare -A dir_of
skipped=()
for d in "${dirs[@]}"; do
  name=${d%/migrations}
  name=${name##*/}
  kind=$(dir_kind "$d")
  if [ -n "$kind" ] && [ "$kind" != "$MIG_TOOL" ]; then
    skipped+=("$name ($kind files; use ${kind/go-migrate/migrate}-status)")
    continue
  fi
  if [ -n "${dir_of[$name]:-}" ]; then
    echo "$prog: database $name has two migrations dirs: ${dir_of[$name]} and $d" >&2
    exit 3
  fi
  dir_of[$name]=$d
done
print_skipped() {
  if [ ${#skipped[@]} -eq 0 ]; then return; fi
  printf '\nskipped:\n'
  printf '  %s\n' "${skipped[@]}"
}
if [ ${#dir_of[@]} -eq 0 ]; then
  echo "$prog: nothing to check under $root" >&2
  print_skipped >&2
  exit 3
fi
mapfile -t names < <(printf '%s\n' "${!dir_of[@]}" | sort)

declare -A res_applied res_latest res_pending res_state res_detail
worst=0
nodb=0
for name in "${names[@]}"; do
  check_dir "${dir_of[$name]}" "${template//'{db}'/$name}"
  res_state[$name]=$r_state
  res_applied[$name]=$r_applied
  res_latest[$name]=$r_latest
  res_pending[$name]=${#r_pending[@]}
  detail=$r_notes
  if [ -n "$r_err" ]; then detail+="$r_err"$'\n'; fi
  if [ "$r_state" = no-db ]; then
    res_applied[$name]=- res_latest[$name]=- res_pending[$name]=-
    nodb=$((nodb + 1))
  elif [ "$r_status" -gt "$worst" ]; then
    worst=$r_status
  fi
  if [ ${#r_pending[@]} -gt 0 ]; then
    detail+="pending: ${#r_pending[@]}"$'\n'
    for f in "${r_pending[@]}"; do detail+="  $f"$'\n'; done
  fi
  res_detail[$name]=$detail
done

w=2
for name in "${names[@]}"; do
  if [ ${#name} -gt "$w" ]; then w=${#name}; fi
done
row() { printf '%-*s  %7s  %6s  %7s  %s\n' "$w" "$@"; }
row db applied latest pending state
for name in "${names[@]}"; do
  row "$name" "${res_applied[$name]}" "${res_latest[$name]}" "${res_pending[$name]}" "${res_state[$name]}"
done

for name in "${names[@]}"; do
  if [ "${res_state[$name]}" = ok ]; then continue; fi
  printf '\n%s (%s)\n' "$name" "${res_state[$name]}"
  printf '%s' "${res_detail[$name]}" | sed 's/^/  /'
done

print_skipped
if [ "$nodb" -eq ${#names[@]} ]; then exit 3; fi
if [ "$nodb" -gt 0 ] && [ "$worst" -lt 1 ]; then worst=1; fi
exit "$worst"
