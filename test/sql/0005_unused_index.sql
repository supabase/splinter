begin;
    set local search_path = '';

  -- No issues
  select * from lint."0005_unused_index";

  create table public.foo (
    id int primary key,
    foo text unique,
    bar text
  );

  create index some_unused_index on public.foo (bar);

  -- Only the "bar" table is listed
  select * from lint."0005_unused_index";

  drop index public.some_unused_index;

  -- An index that backs an exclusion constraint is not listed
  create table public.booking (
    id int primary key,
    during tsrange,
    exclude using gist (during with &&)
  );
  select * from lint."0005_unused_index";

  -- The only index that covers a foreign key is not listed, because dropping it
  -- leaves the foreign key unindexed
  create table public.child (
    id int primary key,
    foo_id int references public.foo (id),
    deleted_at timestamptz
  );
  create index child_foo_id on public.child (foo_id);
  select * from lint."0005_unused_index";

  -- A partial index that excludes other rows does not cover the foreign key,
  -- so it is listed
  create index child_live_foo_id on public.child (foo_id) where deleted_at is null;
  select * from lint."0005_unused_index";

  -- With a second covering index, each of the two can be dropped, so both are listed
  create index child_foo_id_not_null on public.child (foo_id) where foo_id is not null;
  select * from lint."0005_unused_index";

rollback;
