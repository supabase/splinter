create view lint."0037_sensitive_columns_public_read" as

-- Detects tables with RLS enabled whose permissive SELECT policy is always true for anon/public
-- and that contain columns with sensitive names readable by anon.
-- 0023 only covers tables without RLS, and 0024 skips SELECT policies with USING (true),
-- so this combination would otherwise go unreported.
with sensitive_patterns as (
    select unnest(array[
        -- Authentication & Credentials
        'password', 'passwd', 'pwd', 'passphrase',
        'secret', 'secret_key', 'private_key', 'api_key', 'apikey',
        'auth_key', 'token', 'jwt', 'access_token', 'refresh_token',
        'oauth_token', 'session_token', 'bearer_token', 'auth_code',
        'session_id', 'session_key', 'session_secret',
        'recovery_code', 'backup_code', 'verification_code',
        'otp', 'two_factor', '2fa_secret', '2fa_code',
        -- Personal Identifiers
        'ssn', 'social_security', 'social_security_number',
        'driver_license', 'drivers_license', 'license_number',
        'passport_number', 'passport_id', 'national_id', 'tax_id',
        -- Financial Information
        'credit_card', 'card_number', 'cvv', 'cvc', 'cvn',
        'bank_account', 'account_number', 'routing_number',
        'iban', 'swift_code', 'bic',
        -- Health & Medical
        'health_record', 'medical_record', 'patient_id',
        'insurance_number', 'health_insurance', 'medical_insurance',
        'treatment',
        -- Device Identifiers
        'mac_address', 'macaddr', 'imei', 'device_uuid',
        -- Digital Keys & Certificates
        'pgp_key', 'gpg_key', 'ssh_key', 'certificate',
        'license_key', 'activation_key',
        -- Biometric Data
        'facial_recognition'
    ]) as pattern
),
public_read_policies as (
    select
        n.nspname as schema_name,
        c.relname as table_name,
        c.oid as table_oid,
        pa.polname as policy_name,
        (
            select array_agg(
                case when r = 0 then 'public' else r::regrole::text end
                order by case when r = 0 then 'public' else r::regrole::text end
            )
            from unnest(pa.polroles) as x(r)
        ) as roles
    from
        pg_catalog.pg_policy pa
        join pg_catalog.pg_class c
            on pa.polrelid = c.oid
        join pg_catalog.pg_namespace n
            on c.relnamespace = n.oid
    where
        c.relkind = 'r' -- regular tables
        -- Only tables with RLS enabled (without RLS, see 0023)
        and c.relrowsecurity
        -- Only permissive policies; restrictive ones can only narrow access
        and pa.polpermissive
        -- SELECT only; always-true ALL policies are reported by 0024
        and pa.polcmd = 'r'
        -- Always-true USING expression, normalized as in 0024
        and replace(replace(replace(lower(coalesce(pg_catalog.pg_get_expr(pa.polqual, pa.polrelid), '')), ' ', ''), E'\n', ''), E'\t', '')
            in ('true', '(true)', '1=1', '(1=1)')
        -- Applies to anon: either public (all roles) or a role anon is a member of
        and (
            pa.polroles = array[0::oid]
            or exists (
                select 1
                from unnest(pa.polroles) as x(r)
                where r <> 0
                    and pg_catalog.pg_has_role('anon', r, 'member')
            )
        )
        and n.nspname = any(array(select trim(unnest(string_to_array(coalesce(current_setting('pgrst.db_schemas', 't'), 'public'), ',')))))
        and n.nspname not in (
            '_timescaledb_cache', '_timescaledb_catalog', '_timescaledb_config', '_timescaledb_internal', 'auth', 'cron', 'extensions', 'graphql', 'graphql_public', 'information_schema', 'net', 'pgmq', 'pgroonga', 'pgsodium', 'pgsodium_masks', 'pgtle', 'pgbouncer', 'pg_catalog', 'realtime', 'repack', 'storage', 'supabase_functions', 'supabase_migrations', 'tiger', 'topology', 'vault'
        )
),
policies_by_table as (
    select
        schema_name,
        table_name,
        table_oid,
        array_agg(policy_name order by policy_name) as policy_names,
        array(
            select distinct r
            from public_read_policies p2, unnest(p2.roles) as x(r)
            where p2.table_oid = p.table_oid
            order by r
        ) as roles
    from
        public_read_policies p
    group by
        schema_name,
        table_name,
        table_oid
),
sensitive_columns as (
    select
        pbt.schema_name,
        pbt.table_name,
        pbt.policy_names,
        pbt.roles,
        a.attname as column_name,
        sp.pattern as matched_pattern
    from
        policies_by_table pbt
        join pg_catalog.pg_attribute a
            on a.attrelid = pbt.table_oid
            and a.attnum > 0
            and not a.attisdropped
        cross join sensitive_patterns sp
    where
        -- Match column name against sensitive patterns (case insensitive), allowing '-'/'_' variants
        replace(lower(a.attname), '-', '_') = sp.pattern
        -- Revoked columns are not readable by anon, so they are not exposed
        and pg_catalog.has_column_privilege('anon', pbt.table_oid, a.attnum, 'SELECT')
)
select
    'sensitive_columns_public_read' as name,
    'Sensitive Columns Readable by Public Policy' as title,
    'WARN' as level,
    'EXTERNAL' as facing,
    array['SECURITY'] as categories,
    'Detects tables where an RLS policy lets anonymous users read every row and the table contains columns with potentially sensitive data (PII, credentials, financial info).' as description,
    format(
        'Table `%s.%s` has an always-true SELECT policy (`%s`) that lets anon read all rows, including potentially sensitive column(s): %s. Restrict the policy, move these columns to a private table, or revoke SELECT on them from anon.',
        schema_name,
        table_name,
        array_to_string(policy_names, '`, `'),
        string_agg(distinct column_name, ', ' order by column_name)
    ) as detail,
    'https://supabase.com/docs/guides/database/database-linter?lint=0037_sensitive_columns_public_read' as remediation,
    jsonb_build_object(
        'schema', schema_name,
        'name', table_name,
        'type', 'table',
        'sensitive_columns', array_agg(distinct column_name order by column_name),
        'matched_patterns', array_agg(distinct matched_pattern order by matched_pattern),
        'policy_names', policy_names,
        'roles', roles
    ) as metadata,
    format(
        'sensitive_columns_public_read_%s_%s',
        schema_name,
        table_name
    ) as cache_key
from
    sensitive_columns
group by
    schema_name,
    table_name,
    policy_names,
    roles
order by
    schema_name,
    table_name;
