begin;
  set local search_path = '';
  set local pgrst.db_schemas = 'public';

  -- BASELINE: 0 issues, no tables yet
  select * from lint."0037_sensitive_columns_public_read";

  -- NEGATIVE: public read policy, but no sensitive columns
  savepoint a;
  create table public.posts(
    id int primary key,
    title text
  );
  alter table public.posts enable row level security;
  create policy "public_read" on public.posts for select using (true);
  select * from lint."0037_sensitive_columns_public_read";
  rollback to savepoint a;

  -- NEGATIVE: sensitive column, but the policy is scoped to the owner
  savepoint a;
  create table public.apps(
    id int primary key,
    user_id uuid,
    secret text
  );
  alter table public.apps enable row level security;
  create policy "owner_read" on public.apps for select using (user_id = auth.uid());
  select * from lint."0037_sensitive_columns_public_read";
  rollback to savepoint a;

  -- NEGATIVE: always-true policy that only applies to authenticated, not anon
  savepoint a;
  create table public.apps(
    id int primary key,
    secret text
  );
  alter table public.apps enable row level security;
  create policy "authenticated_read" on public.apps for select to authenticated using (true);
  select * from lint."0037_sensitive_columns_public_read";
  rollback to savepoint a;

  -- NEGATIVE: restrictive policies can only narrow access
  savepoint a;
  create table public.apps(
    id int primary key,
    secret text
  );
  alter table public.apps enable row level security;
  create policy "restrictive_read" on public.apps as restrictive for select using (true);
  select * from lint."0037_sensitive_columns_public_read";
  rollback to savepoint a;

  -- NEGATIVE: RLS disabled is covered by 0023, not by this lint
  savepoint a;
  create table public.apps(
    id int primary key,
    secret text
  );
  create policy "public_read" on public.apps for select using (true);
  select * from lint."0037_sensitive_columns_public_read";
  rollback to savepoint a;

  -- NEGATIVE: always-true ALL policy is covered by 0024, not by this lint
  savepoint a;
  create table public.apps(
    id int primary key,
    secret text
  );
  alter table public.apps enable row level security;
  create policy "all_access" on public.apps for all using (true) with check (true);
  select * from lint."0037_sensitive_columns_public_read";
  rollback to savepoint a;

  -- NEGATIVE: anon can read the table, but SELECT on the sensitive column is not granted
  savepoint a;
  create table public.apps(
    id int primary key,
    name text,
    secret text
  );
  alter table public.apps enable row level security;
  create policy "public_read" on public.apps for select using (true);
  revoke all on table public.apps from public, anon, authenticated;
  grant select (id, name) on public.apps to anon;
  select * from lint."0037_sensitive_columns_public_read";
  rollback to savepoint a;

  -- NEGATIVE: anon has no privileges on the table at all
  savepoint a;
  create table public.apps(
    id int primary key,
    secret text
  );
  alter table public.apps enable row level security;
  create policy "public_read" on public.apps for select using (true);
  revoke all on table public.apps from public, anon, authenticated;
  select * from lint."0037_sensitive_columns_public_read";
  rollback to savepoint a;

  -- NEGATIVE: only tables in schemas exposed via pgrst.db_schemas are checked
  savepoint a;
  create schema private_schema;
  create table private_schema.apps(
    id int primary key,
    secret text
  );
  alter table private_schema.apps enable row level security;
  create policy "public_read" on private_schema.apps for select using (true);
  select * from lint."0037_sensitive_columns_public_read";
  rollback to savepoint a;

  -- POSITIVE: policy explicitly targets anon
  savepoint a;
  create table public.apps(
    id int primary key,
    secret text
  );
  alter table public.apps enable row level security;
  create policy "anon_read" on public.apps for select to anon using (true);
  select name, level, detail, remediation, metadata, cache_key from lint."0037_sensitive_columns_public_read";
  rollback to savepoint a;

  -- POSITIVE: no TO clause means the policy applies to public, which includes anon
  savepoint a;
  create table public.apps(
    id int primary key,
    secret text
  );
  alter table public.apps enable row level security;
  create policy "public_read" on public.apps for select using (true);
  select detail, metadata, cache_key from lint."0037_sensitive_columns_public_read";
  rollback to savepoint a;

  -- POSITIVE: explicit TO public, with the 1=1 variant of an always-true expression
  savepoint a;
  create table public.apps(
    id int primary key,
    secret text
  );
  alter table public.apps enable row level security;
  create policy "public_read" on public.apps for select to public using (1 = 1);
  select detail, metadata, cache_key from lint."0037_sensitive_columns_public_read";
  rollback to savepoint a;

  -- POSITIVE: a policy for both anon and authenticated still exposes the table to anon
  savepoint a;
  create table public.apps(
    id int primary key,
    secret text
  );
  alter table public.apps enable row level security;
  create policy "everyone_read" on public.apps for select to anon, authenticated using (true);
  select detail, metadata, cache_key from lint."0037_sensitive_columns_public_read";
  rollback to savepoint a;

  -- POSITIVE: multiple sensitive columns and multiple policies produce a single finding for the table
  savepoint a;
  create table public.accounts(
    id int primary key,
    email text,
    "API-Key" text,
    password text,
    ssn text
  );
  alter table public.accounts enable row level security;
  create policy "anon_read" on public.accounts for select to anon using (true);
  create policy "public_read" on public.accounts for select using (true);
  select detail, metadata, cache_key from lint."0037_sensitive_columns_public_read";
  rollback to savepoint a;

  -- POSITIVE: only the sensitive columns anon can still read are reported
  savepoint a;
  create table public.accounts(
    id int primary key,
    password text,
    ssn text
  );
  alter table public.accounts enable row level security;
  create policy "public_read" on public.accounts for select using (true);
  revoke all on table public.accounts from public, anon, authenticated;
  grant select (id, ssn) on public.accounts to anon;
  select detail, metadata, cache_key from lint."0037_sensitive_columns_public_read";
  rollback to savepoint a;

  -- RESOLUTION: restricting the policy to the owner clears the finding
  savepoint a;
  create table public.apps(
    id int primary key,
    user_id uuid,
    secret text
  );
  alter table public.apps enable row level security;
  create policy "public_read" on public.apps for select using (true);
  select cache_key from lint."0037_sensitive_columns_public_read";
  drop policy "public_read" on public.apps;
  create policy "owner_read" on public.apps for select to authenticated using (user_id = auth.uid());
  select * from lint."0037_sensitive_columns_public_read";
  rollback to savepoint a;

rollback;
