#!/usr/bin/env bash
set -euo pipefail
ulimit -v 4194304
name=${0##*/}
module='$libdir/pg_bulkload'
binary=/usr/lib/postgresql/18/bin/pg_bulkload.baseline
if [[ $name == pg_bulkload_t3 ]]; then
    module='$libdir/pg_bulkload_t3'
    binary=/usr/lib/postgresql/18/bin/pg_bulkload.candidate
fi
arguments=("$@")
connection=()
while (( $# )); do
    case "$1" in
        -d|--dbname|-h|--host|-p|--port|-U|--username)
            connection+=("$1" "$2")
            shift 2 ;;
        --dbname=*|--host=*|--port=*|--username=*)
            connection+=("$1")
            shift ;;
        -V|--version|--help|'-?'|-r|--recovery)
            exec "$binary" "${arguments[@]}" ;;
        *) shift ;;
    esac
done
# Each harness operation is sequential; its child backends use this same SQL entry.
if [[ ${PPBL_LIBRARY_PREPARED:-0} != 1 ]]; then
    psql -Xq -v ON_ERROR_STOP=1 "${connection[@]}" -v module="$module" \
        -f /opt/libpgbulkload/tests/library/select.sql
fi
exec "$binary" "${arguments[@]}"
