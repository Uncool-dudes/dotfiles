-- One line per catalog object, so a plain diff of two sorted dumps shows
-- exactly what differs. Run unchanged against both databases.
-- psql variables (always set by the caller):
--   excl_schemas  text[] literal, extra schemas to skip
--   skip_tables   text[] literal, version tables (relname or schema.relname)
--   only_ext      text[] literal restricting extension lines, '' for all
with
user_ns as (
  select oid, nspname from pg_namespace
  where nspname not in ('pg_catalog', 'information_schema')
    and nspname !~ '^pg_'
    and nspname <> all(:'excl_schemas'::text[])
),
-- Extension-owned objects (e.g. pgvector's types and functions) are not schema.
ext_owned as (
  select classid, objid from pg_depend where deptype = 'e'
),
tbl as (
  select c.oid, c.relkind, n.nspname || '.' || c.relname as qname
  from pg_class c join user_ns n on n.oid = c.relnamespace
  where not (c.relname = any(:'skip_tables'::text[]) or n.nspname || '.' || c.relname = any(:'skip_tables'::text[]))
    and not exists (select 1 from ext_owned e where e.classid = 'pg_class'::regclass and e.objid = c.oid)
)
select line from (
  select 'column ' || t.qname || '.' || a.attname || ' ' || format_type(a.atttypid, a.atttypmod)
         || case when a.attnotnull then ' NOT NULL' else '' end
         || coalesce(' DEFAULT ' || pg_get_expr(d.adbin, d.adrelid), '')
         || case when a.attidentity <> '' then ' IDENTITY ' || a.attidentity::text else '' end
         || case when a.attgenerated <> '' then ' GENERATED ' || a.attgenerated::text else '' end as line
  from tbl t
  join pg_attribute a on a.attrelid = t.oid and a.attnum > 0 and not a.attisdropped
  left join pg_attrdef d on d.adrelid = a.attrelid and d.adnum = a.attnum
  where t.relkind in ('r', 'p')

  union all
  select 'constraint ' || t.qname || ' ' || co.conname || ' ' || pg_get_constraintdef(co.oid)
  from tbl t join pg_constraint co on co.conrelid = t.oid

  union all
  select 'index ' || t.qname || ' ' || pg_get_indexdef(i.indexrelid)
  from tbl t join pg_index i on i.indrelid = t.oid

  union all
  select 'sequence ' || schemaname || '.' || sequencename || ' ' || data_type::text
         || ' start ' || start_value || ' min ' || min_value || ' max ' || max_value
         || ' inc ' || increment_by || ' cycle ' || cycle || ' cache ' || cache_size
  from pg_sequences s
  where schemaname in (select nspname from user_ns)
    and not exists (
      select 1 from pg_class c
      join pg_namespace n on n.oid = c.relnamespace
      join ext_owned e on e.classid = 'pg_class'::regclass and e.objid = c.oid
      where n.nspname = s.schemaname and c.relname = s.sequencename)

  union all
  select case t.relkind when 'm' then 'matview ' else 'view ' end || t.qname || ' '
         || regexp_replace(pg_get_viewdef(t.oid, true), '\s+', ' ', 'g')
  from tbl t where t.relkind in ('v', 'm')

  union all
  select 'enum ' || n.nspname || '.' || ty.typname || ' ('
         || (select string_agg(e.enumlabel, ', ' order by e.enumsortorder) from pg_enum e where e.enumtypid = ty.oid) || ')'
  from pg_type ty join user_ns n on n.oid = ty.typnamespace
  where ty.typtype = 'e'
    and not exists (select 1 from ext_owned e where e.classid = 'pg_type'::regclass and e.objid = ty.oid)

  union all
  select 'function ' || p.oid::regprocedure::text || ' md5 ' || md5(pg_get_functiondef(p.oid))
  from pg_proc p join user_ns n on n.oid = p.pronamespace
  where p.prokind in ('f', 'p')
    and not exists (select 1 from ext_owned e where e.classid = 'pg_proc'::regclass and e.objid = p.oid)

  union all
  select 'trigger ' || t.qname || ' ' || pg_get_triggerdef(tg.oid)
  from tbl t join pg_trigger tg on tg.tgrelid = t.oid and not tg.tgisinternal

  union all
  select 'extension ' || extname from pg_extension
  where :'only_ext' = '' or extname = any(nullif(:'only_ext', '')::text[])
) x
order by line;
