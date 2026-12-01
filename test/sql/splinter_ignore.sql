begin;
    set local search_path = '';

    -- Two tables without a primary key and without RLS: each one is reported
    -- by no_primary_key and by rls_disabled_in_public.
    create table public.reported (
        id int
    );

    create table public.accepted (
        id int
    );

    -- splinter.sql is run with its output discarded, and psql's ROW_COUNT
    -- shows how many findings it returned.
    \set ECHO none
    \o /dev/null
    \i splinter.sql
    \o
    \set ECHO all
    -- Without splinter.ignore, all four findings are returned
    select :ROW_COUNT as findings;

    -- Exact cache_key values are left out, surrounding whitespace is ignored,
    -- and an unknown cache_key has no effect
    set local splinter.ignore = 'no_primary_key_public_accepted ,  rls_disabled_in_public_public_accepted,no_primary_key_public_missing';
    \set ECHO none
    \o /dev/null
    \i splinter.sql
    \o
    \set ECHO all
    select :ROW_COUNT as findings;

    -- Listing every finding leaves none
    set local splinter.ignore = 'no_primary_key_public_accepted,rls_disabled_in_public_public_accepted,no_primary_key_public_reported,rls_disabled_in_public_public_reported';
    \set ECHO none
    \o /dev/null
    \i splinter.sql
    \o
    \set ECHO all
    select :ROW_COUNT as findings;

    -- A prefix of a cache_key does not match
    set local splinter.ignore = 'no_primary_key_public';
    \set ECHO none
    \o /dev/null
    \i splinter.sql
    \o
    \set ECHO all
    select :ROW_COUNT as findings;

    -- An empty setting returns every finding
    set local splinter.ignore = '';
    \set ECHO none
    \o /dev/null
    \i splinter.sql
    \o
    \set ECHO all
    select :ROW_COUNT as findings;

rollback;
