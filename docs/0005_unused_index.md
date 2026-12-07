
**Level:** INFO

**Summary:** Unused index found

**Ramification:** This index is never used by any query but still slows down every insert, update, and delete on the table.

---

### Rationale

Unused indexes in a database are a silent performance issue. While indexes are important for speeding up search queries, every index also adds overhead to the database. This overhead occurs because the database must update each index whenever data in the indexed table are inserted, updated, or deleted. If an index is never used by your queries, it burdens the database with unnecessary work, which can slow down write operations and consume additional storage space.

### What is an Index?

An index in a database is similar to an index in a book. It allows the database to find data without scanning the entire table. An index is created on a column or a set of columns in a table. Queries that search or sort data based on these columns can find data more quickly and efficiently by referring the index instead of each row in the table.

### What are Unused Indexes

Unused indexes are indexes that have not been accessed by any query execution plans. This might occur if indexes were created proactively to support potential future query patterns or if application usage patterns change after a schema migration.

The lint does not list unique and primary key indexes, indexes that back an exclusion constraint, or the only index that covers a foreign key. Postgres uses a foreign key's index when a referenced row is deleted or its key is updated, and an index can show zero scans simply because that has not happened yet. Dropping it would make every such delete scan the referencing table, and lint 0001 would then report the foreign key as unindexed.

The scan counts come from the cumulative statistics system. They start at zero after `pg_stat_reset()`, after a crash, and in a database restored from a dump, so give the workload time to run before acting on this lint.

### How to Resolve

Before deleting an index, it's important to confirm that the index is genuinely unused and was unintentionally created:

- Consider future usage patterns. An index might be unused now but could be critical for upcoming features or during specific times of the year.
- Test the impact of removing the index in a development or staging environment to ensure that performance or query plans are not adversely affected.

To remove an unused index, use the `drop index` statement:

```sql
drop index <schema_name>.<index_name>;
```

Replacing `schema_name` and `index_name` with the actual names from your database.
