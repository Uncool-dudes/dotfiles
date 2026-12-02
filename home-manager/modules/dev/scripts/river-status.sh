# Read-only River job health report. Written against River's main migration
# line (river_job through migration 008, river_leader, river_queue); it only
# touches columns present since the initial schema plus the 'pending' state,
# which is compared as text so older enums work too.

prog=river-status

usage() {
  cat <<USAGE
Usage: $prog [--schema <name>] [--since <dur>] [--stuck <dur>] [--limit <n>]
                    [--kind <kind>] <conninfo>

Read-only report on River job health. <conninfo> is any libpq conninfo:
postgres://... or "service=foo dbname=bar". Durations are <n>s|m|h|d.

  --schema  schema holding the river tables (default public)
  --since   window for completed/cancelled/discarded counts and failures (24h)
  --stuck   running jobs attempted longer ago than this are stuck (30m)
  --limit   recent failures to list (10)
  --kind    restrict every job section to one job kind

Sections: counts by state and kind, backlog (available for over 5m),
stuck jobs, recent failures (last error only, args are never printed),
leader and paused queues.

Exit codes:
  0  healthy
  1  warnings: backlog, stuck jobs, or discarded jobs in the window
  3  usage or connection error, or no river_job table
USAGE
}

schema=public since=24h stuck=30m limit=10 kind=
while [ $# -gt 0 ]; do
  case "$1" in
  --schema) schema=${2:?--schema needs a value}; shift 2 ;;
  --since) since=${2:?--since needs a value}; shift 2 ;;
  --stuck) stuck=${2:?--stuck needs a value}; shift 2 ;;
  --limit) limit=${2:?--limit needs a value}; shift 2 ;;
  --kind) kind=${2:?--kind needs a value}; shift 2 ;;
  -h | --help) usage; exit 0 ;;
  -*) usage >&2; exit 3 ;;
  *) break ;;
  esac
done
[ $# -eq 1 ] || { usage >&2; exit 3; }
conninfo=$1

[[ $schema =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || { echo "$prog: bad schema name: $schema" >&2; exit 3; }
[[ $limit =~ ^[0-9]+$ ]] || { echo "$prog: bad --limit: $limit" >&2; exit 3; }

# Postgres interval syntax differs from the shorthand, so translate once.
interval() {
  local re='^([0-9]+)([smhd])$'
  [[ $1 =~ $re ]] || { echo "$prog: bad duration (want e.g. 30m, 24h): $1" >&2; exit 3; }
  local unit
  case ${BASH_REMATCH[2]} in
  s) unit=seconds ;; m) unit=minutes ;; h) unit=hours ;; d) unit=days ;;
  esac
  echo "${BASH_REMATCH[1]} $unit"
}
since_iv=$(interval "$since")
stuck_iv=$(interval "$stuck")

export PGOPTIONS='-c default_transaction_read_only=on -c statement_timeout=15000'
export PGAPPNAME=$prog

# SQL goes via stdin because psql only interpolates :'var' there, not in -c;
# that keeps user values out of the SQL text.
pg() {
  psql "$conninfo" -X -q -v ON_ERROR_STOP=1 \
    -v schema="$schema" -v since_iv="$since_iv" -v stuck_iv="$stuck_iv" \
    -v limit="$limit" -v kind="$kind" -v job="\"$schema\".river_job" \
    "$@" -f -
}
scalar() { pg -At; }
table() { pg -P footer=off -P null=-; }
# An aligned table with no rows is still header plus rule; treat that as empty.
has_rows() { [ "$(printf '%s\n' "$1" | wc -l)" -gt 2 ]; }

# Everything below is filtered by :'kind' when it is non-empty.
kind_filter="(:'kind' = '' or kind = :'kind')"

has_table() {
  scalar <<SQL
select to_regclass(format('%I.%I', :'schema', '$1')) is not null
SQL
}

job_table=$(has_table river_job) || exit 3
if [ "$job_table" != t ]; then
  echo "$prog: no river_job table in schema $schema" >&2
  exit 3
fi
leader_table=$(has_table river_leader) || exit 3
queue_table=$(has_table river_queue) || exit 3

echo "== counts by state and kind (final states within $since) =="
counts=$(table <<SQL

select kind,
  count(*) filter (where state::text = 'available') as available,
  count(*) filter (where state::text = 'scheduled') as scheduled,
  count(*) filter (where state::text = 'pending') as pending,
  count(*) filter (where state::text = 'running') as running,
  count(*) filter (where state::text = 'retryable') as retryable,
  count(*) filter (where state::text = 'completed') as completed,
  count(*) filter (where state::text = 'cancelled') as cancelled,
  count(*) filter (where state::text = 'discarded') as discarded
from :job
where $kind_filter
  and (finalized_at is null or finalized_at > now() - :'since_iv'::interval)
group by kind
order by kind
SQL
) || exit 3
if has_rows "$counts"; then printf '%s\n' "$counts"; else echo "no jobs"; fi

status=0

echo
echo "== backlog: available and scheduled over 5m ago =="
backlog=$(table <<SQL
select queue, count(*) as jobs,
  to_char(now() - min(scheduled_at), 'DD "d" HH24:MI:SS') as oldest_wait
from :job
where state::text = 'available' and scheduled_at < now() - interval '5 minutes'
  and $kind_filter
group by queue
order by min(scheduled_at)
SQL
) || exit 3
if has_rows "$backlog"; then
  printf '%s\n' "$backlog"
  status=1
else
  echo "none"
fi

echo
echo "== stuck: running for over $stuck =="
stuck_jobs=$(table <<SQL
select id, kind, queue, attempt,
  to_char(now() - attempted_at, 'DD "d" HH24:MI:SS') as running_for
from :job
where state::text = 'running' and attempted_at < now() - :'stuck_iv'::interval
  and $kind_filter
order by attempted_at
SQL
) || exit 3
if has_rows "$stuck_jobs"; then
  printf '%s\n' "$stuck_jobs"
  status=1
else
  echo "none"
fi

echo
echo "== recent failures: discarded and retryable within $since (last error, newest $limit) =="
# Error entries are River AttemptError objects ({at, attempt, error, trace});
# only .error is shown, flattened to one line.
failures=$(table <<SQL
select id, kind, state::text as state, attempt || '/' || max_attempts as attempts,
  to_char(coalesce(finalized_at, scheduled_at), 'YYYY-MM-DD HH24:MI:SS') as finalized_or_next_run,
  left(regexp_replace(coalesce(errors[cardinality(errors)]->>'error', ''), '\s+', ' ', 'g'), 200) as last_error
from :job
where state::text in ('discarded', 'retryable')
  and coalesce(finalized_at, attempted_at) > now() - :'since_iv'::interval
  and $kind_filter
order by coalesce(finalized_at, attempted_at) desc, id desc
limit :limit
SQL
) || exit 3
if has_rows "$failures"; then printf '%s\n' "$failures"; else echo "none"; fi
discarded=$(scalar <<SQL
select count(*) from :job
where state::text = 'discarded' and finalized_at > now() - :'since_iv'::interval
  and $kind_filter
SQL
) || exit 3
if [ "$discarded" -gt 0 ]; then
  echo "discarded in window: $discarded"
  status=1
fi

echo
echo "== leader and queues =="
if [ "$leader_table" = t ]; then
  leader=$(scalar <<'SQL'
select leader_id || ' elected ' || to_char(elected_at, 'YYYY-MM-DD HH24:MI:SS')
  || ' expires ' || to_char(expires_at, 'YYYY-MM-DD HH24:MI:SS')
  || case when expires_at < now() then ' (EXPIRED)' else '' end
from :"schema".river_leader limit 1
SQL
  ) || exit 3
  echo "leader: ${leader:-none}"
else
  echo "leader: no river_leader table"
fi
if [ "$queue_table" = t ]; then
  paused=$(scalar <<'SQL'
select string_agg(name || ' (since ' || to_char(paused_at, 'YYYY-MM-DD HH24:MI:SS') || ')', ', ' order by name)
from :"schema".river_queue where paused_at is not null
SQL
  ) || exit 3
  echo "paused queues: ${paused:-none}"
else
  echo "paused queues: no river_queue table"
fi

exit $status
