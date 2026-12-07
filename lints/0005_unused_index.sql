create view lint."0005_unused_index" as

with fkey_cover as (
    -- Indexes that cover a foreign key: the leading index columns are the key
    -- columns in any order, and a partial index only requires key columns to be
    -- not null. Postgres uses such an index for the check it runs when a
    -- referenced row is deleted or its key is updated, so the index is needed
    -- even when idx_scan is 0.
    select
        ct.oid as fkey_oid,
        pi.indexrelid as index_oid
    from
        pg_catalog.pg_constraint ct
        join pg_catalog.pg_index pi
            on pi.indrelid = ct.conrelid
            and pi.indisvalid
    where
        ct.contype = 'f'
        and ct.conkey @> (string_to_array(pi.indkey::text, ' ')::smallint[])[1:array_length(ct.conkey, 1)]
        and ct.conkey <@ (string_to_array(pi.indkey::text, ' ')::smallint[])[1:array_length(ct.conkey, 1)]
        and case
            when pi.indpred is null then '{}'::smallint[]
            else (
                select
                    case
                        when bool_and(att.attnum is not null)
                        then array_agg(att.attnum order by att.attnum)
                    end
                from
                    pg_catalog.regexp_split_to_table(
                        pg_catalog.translate(pg_catalog.pg_get_expr(pi.indpred, pi.indrelid), '()', ''),
                        ' AND '
                    ) as term
                    left join pg_catalog.pg_attribute att
                        on att.attrelid = pi.indrelid
                        and term = pg_catalog.quote_ident(att.attname) || ' IS NOT NULL'
            )
        end <@ ct.conkey
)
select
    'unused_index' as name,
    'Unused Index' as title,
    'INFO' as level,
    'EXTERNAL' as facing,
    array['PERFORMANCE'] as categories,
    'Detects if an index has never been used and may be a candidate for removal.' as description,
    format(
        'Index \`%s\` on table \`%s.%s\` has not been used',
        psui.indexrelname,
        psui.schemaname,
        psui.relname
    ) as detail,
    'https://supabase.com/docs/guides/database/database-linter?lint=0005_unused_index' as remediation,
    jsonb_build_object(
        'schema', psui.schemaname,
        'name', psui.relname,
        'type', 'table'
    ) as metadata,
    format(
        'unused_index_%s_%s_%s',
        psui.schemaname,
        psui.relname,
        psui.indexrelname
    ) as cache_key

from
    pg_catalog.pg_stat_user_indexes psui
    join pg_catalog.pg_index pi
        on psui.indexrelid = pi.indexrelid
    left join pg_catalog.pg_depend dep
        on psui.relid = dep.objid
        and dep.deptype = 'e'
        and dep.classid = 'pg_catalog.pg_class'::regclass
where
    psui.idx_scan = 0
    and not pi.indisunique
    and not pi.indisprimary
    and not pi.indisexclusion -- backs an exclusion constraint, cannot be dropped on its own
    -- Skip the only index that covers a foreign key: dropping it would make the
    -- foreign key unindexed (lint 0001)
    and not exists (
        select
            1
        from
            fkey_cover fc
        where
            fc.index_oid = pi.indexrelid
            and not exists (
                select
                    1
                from
                    fkey_cover other
                where
                    other.fkey_oid = fc.fkey_oid
                    and other.index_oid <> fc.index_oid
            )
    )
    and dep.objid is null -- exclude tables owned by extensions
    and psui.schemaname not in (
        '_timescaledb_cache', '_timescaledb_catalog', '_timescaledb_config', '_timescaledb_internal', 'auth', 'cron', 'extensions', 'graphql', 'graphql_public', 'information_schema', 'net', 'pgmq', 'pgroonga', 'pgsodium', 'pgsodium_masks', 'pgtle', 'pgbouncer', 'pg_catalog', 'realtime', 'repack', 'storage', 'supabase_functions', 'supabase_migrations', 'tiger', 'topology', 'vault'
    )
order by
    psui.schemaname,
    psui.relname,
    psui.indexrelname;
