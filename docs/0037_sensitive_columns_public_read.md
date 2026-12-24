**Level:** WARN

**Summary:** Sensitive data readable by anonymous users through a public read policy

**Ramification:** A table with columns that likely contain sensitive data (like secrets or personal identifiers) has RLS enabled, but a `SELECT` policy that is always true for `anon` lets anyone with the project URL and the publishable key read every row.

---

### Rationale

[Row Level Security](https://supabase.com/docs/guides/database/postgres/row-level-security) (RLS) is enabled on the table, so it can look protected. But a permissive `SELECT` policy such as `using (true)` that applies to `anon` (or to all roles) returns every row, including the values of sensitive columns, to unauthenticated API users.

This lint complements two related lints:
- [0023_sensitive_columns_exposed](0023_sensitive_columns_exposed.md) only checks tables **without** RLS.
- [0024_permissive_rls_policy](0024_permissive_rls_policy.md) intentionally skips `SELECT` policies with `using (true)`, because public read access is often deliberate, and reports always-true `ALL` policies.

This lint covers the remaining gap. It flags tables that:
1. Are in a schema exposed through the Data API (for example `public`)
2. Have RLS enabled
3. Have at least one permissive policy for `SELECT` only whose `USING` expression is always true (`true`, `1=1`) and that applies to `anon`, to `public`, or to a role `anon` is a member of
4. Contain columns whose names match the sensitive patterns listed in [0023_sensitive_columns_exposed](0023_sensitive_columns_exposed.md) and that `anon` can `SELECT`

Public read tables without sensitive column names are not flagged. Columns on which `SELECT` has been revoked from `anon` are not flagged either.

Policies that only apply to `authenticated` are not flagged by this lint.

### How to Resolve

**Option 1: Restrict the policy (Recommended)**

Limit the policy to signed-in users and check ownership:

```sql
drop policy "Public read" on <schema>.<table>;

create policy "Users can read their own rows"
on <schema>.<table>
for select
to authenticated
using ((select auth.uid()) = user_id);
```

**Option 2: Move the sensitive columns to a private table**

Store sensitive values in a table that is not publicly readable, and keep only public data in the exposed table:

```sql
create table <schema>.<table>_private (
    id uuid primary key references <schema>.<table>(id),
    <sensitive_column> text
);

alter table <schema>.<table>_private enable row level security;

alter table <schema>.<table> drop column <sensitive_column>;
```

**Option 3: Revoke column access from `anon`**

If the rest of the table should stay publicly readable, grant `anon` access to the non-sensitive columns only:

```sql
revoke select on <schema>.<table> from anon;
grant select (id, title, created_at) on <schema>.<table> to anon;
```

Note that if `SELECT` is also granted to `public`, revoke it from `public` as well, since `anon` inherits it.

### Example

Given this configuration:

```sql
create table public.apps(
    id uuid primary key,
    name text not null,
    secret text not null
);

alter table public.apps enable row level security;

create policy "Public read"
on public.apps
for select
using (true);
```

The `secret` column is readable by anyone, because the policy applies to all roles including `anon`.

Fix by restricting the policy to the owner:

```sql
alter table public.apps add column user_id uuid references auth.users(id);

drop policy "Public read" on public.apps;

create policy "Owners can read their apps"
on public.apps
for select
to authenticated
using ((select auth.uid()) = user_id);
```

### False Positives

A column name can match a sensitive pattern without holding sensitive data (for example, a `token` column that stores a public identifier, or a `certificate` column holding a public certificate). If the data is intentionally public, you can ignore this lint for that table, or rename the column.
