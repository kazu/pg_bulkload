\set ON_ERROR_STOP on
CREATE EXTENSION IF NOT EXISTS pg_bulkload;
DROP SCHEMA IF EXISTS library_test CASCADE;
CREATE SCHEMA library_test;
CREATE TABLE library_test.sample (id bigint PRIMARY KEY, label text NOT NULL);
CREATE FUNCTION library_test.load(
    IN options text[], OUT skip bigint, OUT count bigint,
    OUT parse_errors bigint, OUT duplicate_new bigint, OUT duplicate_old bigint,
    OUT system_time float8, OUT user_time float8, OUT duration float8
) AS '$libdir/pg_bulkload_consumer', 'consume_bulkload' LANGUAGE C VOLATILE STRICT;
CREATE FUNCTION library_test.inspect(regclass, text, boolean) RETURNS integer
AS '$libdir/pg_bulkload_consumer', 'inspect_fields' LANGUAGE C STRICT;

COPY (VALUES (1::bigint, 'comma,quote"'), (2, E'line\nbreak'))
    TO '/parity-data/library.csv' WITH (FORMAT csv);
SELECT count FROM library_test.load(ARRAY[
    'INPUT=/parity-data/library.csv', 'OUTPUT=library_test.sample',
    'TYPE=CSV', 'WRITER=BUFFERED'
]);
DO $$
BEGIN
    IF library_test.inspect('library_test.sample', '/parity-data/library.csv', false) <> 2 THEN
        RAISE EXCEPTION 'CSV field count differs';
    END IF;
    IF EXISTS (
        (TABLE library_test.sample EXCEPT ALL
         VALUES (1::bigint, 'comma,quote"'), (2, E'line\nbreak'))
        UNION ALL
        (VALUES (1::bigint, 'comma,quote"'), (2, E'line\nbreak')
         EXCEPT ALL TABLE library_test.sample)
    ) THEN
        RAISE EXCEPTION 'CSV consumer contents differ';
    END IF;
END $$;

TRUNCATE library_test.sample;
COPY (VALUES ('0001alpha       '), ('0002beta        '))
    TO '/parity-data/library.fixed' WITH (FORMAT text);
SELECT count FROM library_test.load(ARRAY[
    'INPUT=/parity-data/library.fixed', 'OUTPUT=library_test.sample',
    'TYPE=BINARY', 'COL=CHAR(4)', 'COL=CHAR(12)', 'STRIDE=17',
    'WRITER=DIRECT'
]);
DO $$
BEGIN
    IF library_test.inspect('library_test.sample', '/parity-data/library.fixed', true) <> 2 THEN
        RAISE EXCEPTION 'fixed-width field count differs';
    END IF;
    IF EXISTS (
        (TABLE library_test.sample EXCEPT ALL
         VALUES (1::bigint, 'alpha'), (2, 'beta'))
        UNION ALL
        (VALUES (1::bigint, 'alpha'), (2, 'beta')
         EXCEPT ALL TABLE library_test.sample)
    ) THEN
        RAISE EXCEPTION 'fixed-width consumer contents differ';
    END IF;
END $$;
CREATE EXTENSION IF NOT EXISTS amcheck;
SELECT bt_index_parent_check('library_test.sample_pkey', true, true);
DROP SCHEMA library_test CASCADE;
