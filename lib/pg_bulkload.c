/*
 * pg_bulkload: lib/pg_bulkload.c
 *
 * Copyright (c) 2007-2026, NTT, Inc.
 */
#include "libpgbulkload.h"

PG_MODULE_MAGIC;
PG_FUNCTION_INFO_V1(pg_bulkload);

Datum PGDLLEXPORT pg_bulkload(PG_FUNCTION_ARGS);

Datum
pg_bulkload(PG_FUNCTION_ARGS)
{
	return RunBulkLoad(fcinfo);
}
