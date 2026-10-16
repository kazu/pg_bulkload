\set ON_ERROR_STOP on
DO $$
BEGIN
    IF (SELECT extversion FROM pg_extension WHERE extname = 'pg_bulkload')
        IS DISTINCT FROM '3.1.23' THEN
        RAISE EXCEPTION 'upgrade test requires an existing 3.1.23 installation';
    END IF;
END $$;
CREATE TEMP TABLE upgrade_before AS
SELECT oid, pg_get_functiondef(oid) AS definition
FROM pg_proc WHERE oid = 'pgbulkload.pg_bulkload(text[])'::regprocedure;
CREATE SCHEMA library_upgrade;
CREATE TABLE library_upgrade.sample (id bigint PRIMARY KEY, label text);
INSERT INTO library_upgrade.sample VALUES (1, 'alpha'), (2, NULL);
ALTER EXTENSION pg_bulkload UPDATE TO '3.1.24';
DO $$
BEGIN
    IF (SELECT extversion FROM pg_extension WHERE extname = 'pg_bulkload') <> '3.1.24' THEN
        RAISE EXCEPTION 'extension version was not updated';
    END IF;
    IF EXISTS (
        SELECT oid, pg_get_functiondef(oid) FROM pg_proc
        WHERE oid = 'pgbulkload.pg_bulkload(text[])'::regprocedure
        EXCEPT ALL TABLE upgrade_before
    ) OR (SELECT count(*) FROM upgrade_before) <> 1 THEN
        RAISE EXCEPTION 'SQL function identity or definition changed';
    END IF;
    IF EXISTS (TABLE library_upgrade.sample
               EXCEPT ALL VALUES (1::bigint, 'alpha'), (2, NULL::text))
       OR (SELECT count(*) FROM library_upgrade.sample) <> 2 THEN
        RAISE EXCEPTION 'existing contents changed';
    END IF;
END $$;
DROP SCHEMA library_upgrade CASCADE;
