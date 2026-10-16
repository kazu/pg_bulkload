#!/usr/bin/env bash
set -euo pipefail
ulimit -v 4194304
case "$1" in
    baseline) module='$libdir/pg_bulkload' ;;
    candidate) module='$libdir/pg_bulkload_t3' ;;
    *) exit 2 ;;
esac
psql -Xq -v ON_ERROR_STOP=1 -d postgres -v module="$module" \
    -c 'CREATE EXTENSION IF NOT EXISTS pg_bulkload' \
    -f /opt/libpgbulkload/tests/library/select.sql
