# Historical mortality warehouse

[![PostgreSQL checks](https://github.com/Jesster58/warehouse-lab/actions/workflows/check.yml/badge.svg)](https://github.com/Jesster58/warehouse-lab/actions/workflows/check.yml)

**How do you load three monthly cause counts without counting the same population three times?** This PostgreSQL 18 warehouse keeps cause-level deaths and monthly strength at separate grains. A Rust validator gates every load. Replaying a file leaves unchanged facts untouched.

The input is a small historical dataset from Florence Nightingale's Crimean War tables, April 1854 through March 1856. The 24 months contain **17,982 recorded deaths** across 72 month–cause combinations. All records are aggregate counts. [Provenance and limits](data/README.md)

## Quick start

Use Bash, Git, stable Rust with Cargo, and Docker Compose v2 or later on Linux. Rootless Podman with the Docker Compose plugin also works. The first run downloads PostgreSQL and compiles a [pinned validator](https://github.com/Jesster58/rust-data-quality/tree/82c0ed97c633d3c9dd38be3f823025189a73e623).

```bash
git clone https://github.com/Jesster58/warehouse-lab.git
cd warehouse-lab
./load
./db -c 'SELECT * FROM monthly ORDER BY deaths DESC LIMIT 3'
./load
./tests/run
```

January 1855 should show strength 32,393, deaths 3,168 and 97.80 deaths per 1,000 for that month. The second load reports zero inserts or updates. The tests use their own disposable database. Stop your interactive database with `./compose down`. Its named volume persists. Only use `./compose down -v` to discard it.

## Data flow

```mermaid
flowchart LR
    A[Monthly CSV] --> B[Rust validation]
    B -->|Bad records| C[rejects.csv]
    B -->|Clean batch| D[PostgreSQL COPY]
    D --> E[Temporary staging]
    E --> F[Monthly strength]
    E --> G[Deaths by month and cause]
    H[Month dimension] --> F
    H --> G
    I[Versioned cause dimension] --> G
    G --> J[Sum deaths by month]
    J --> K[Monthly report]
    F --> K
```

## How a load works

1. [load](load) validates the entire file before starting a transaction. Any rejection stops the batch. The latest quarantine file is local and overwritten on the next attempt.
2. [Staging](sql/stage.sql) uses COPY into a transaction-scoped table. An advisory lock serializes writers. A missing month means no change. Deletes are never inferred.
3. [The merge](sql/merge.sql) expands three columns into three facts, resolves the cause key as of the observation month and updates only changed measures. A totals mismatch aborts the transaction.
4. [The schema](sql/schema.sql) derives half-open validity windows with LEAD. A late Type 2 label change splits a period and rekeys only affected facts. Strength corrections overwrite the prior number. This is dimension history, not an audit trail of every file.

### Try a historical label change

This demonstration uses a synthetic label and rolls it back.

```sql
BEGIN;
SELECT change_label('other', 'Other causes', DATE '1855-01-01');
SELECT label, count(*) AS months
FROM fact_deaths JOIN dim_cause USING (cause_id)
WHERE code = 'other' GROUP BY label ORDER BY label;
ROLLBACK;
```

Run it inside `./db`. Nine months keep the original label and fifteen use the new one. The [integration tests](tests/run) also insert a backdated version, replay it, change one count and reject a duplicate batch.

## Operating boundaries

The database has no network interface beyond loopback and listens only on its Unix socket. Local trust authentication is for this isolated lab. Use one loader per working directory because the quarantine file is shared. PostgreSQL serializes the merges, but the latest successful correction wins. A production feed would need source revision IDs, access controls and durable batch logs.

[Validator](https://github.com/Jesster58/rust-data-quality) · [Query performance](https://github.com/Jesster58/sql-performance-lab) · [Planner regression tests](https://github.com/Jesster58/postgres-regression-lab)
