begin;

    savepoint a;

    set local search_path = '';

    -- Simple Case
    -- No index on bbb.aaa_id produces an error
    create table public.aaa(
        id int primary key
    );

    create table public.bbb(
        id int primary key,
        aaa_id int references public.aaa(id) -- no index
    );

    select * from lint."0001_unindexed_foreign_keys";


    -- When a covering index is created, the error goes away
    create index on public.bbb(aaa_id);
    select * from lint."0001_unindexed_foreign_keys";


    rollback to savepoint a;

    -- Multi-column Case
    -- No index on bbb(foo, bar)
    create table public.aaa(
        foo int,
        bar int,
        primary key (foo, bar)
    );

    create table public.bbb(
        id int primary key,
        foo int,
        bar int,
        foreign key (foo, bar) references public.aaa(foo, bar)
    );

    select * from lint."0001_unindexed_foreign_keys";

    -- An index that leads with only one of the key columns does not resolve the issue
    create index on public.bbb(bar);
    select * from lint."0001_unindexed_foreign_keys";

    -- An index on the key columns in another order resolves the issue, because the
    -- foreign key check compares every key column with equality (issue 87)
    create index on public.bbb(bar, foo);
    select * from lint."0001_unindexed_foreign_keys";

    rollback to savepoint a;

    -- Partial indexes
    create table public.aaa(
        id int primary key
    );

    create table public.bbb(
        id int primary key,
        aaa_id int references public.aaa(id),
        deleted_at timestamptz
    );

    -- A partial index with any other predicate cannot serve the foreign key check,
    -- so the issue remains
    create index on public.bbb(aaa_id) where deleted_at is null;
    select * from lint."0001_unindexed_foreign_keys";

    -- A partial index that only excludes null keys serves the foreign key check
    create index on public.bbb(aaa_id) where aaa_id is not null;
    select * from lint."0001_unindexed_foreign_keys";

    rollback to savepoint a;

    -- Issue 90: If a fkey is a subset of an existing index (in the same order) then
    -- it is indexed and should not raise an error
    create table public.tenant(
        id uuid primary key,
        name text not null
    );
    create table public.account(
        tenant_id uuid not null references public.tenant(id),
        user_id uuid not null,
        primary key (tenant_id, user_id)
    );

    select * from lint."0001_unindexed_foreign_keys";

rollback;
