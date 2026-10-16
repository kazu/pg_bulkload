/*
 * Copyright (c) 2026, pg_parallel_bulkload contributors
 * SPDX-License-Identifier: BSD-3-Clause
 */
#ifndef LIBPGBULKLOAD_H_INCLUDED
#define LIBPGBULKLOAD_H_INCLUDED

#include "reader.h"
#include "binary.h"
#include "writer.h"
#include "pg_btree.h"
#include "pg_loadstatus.h"

/* Backend-only API; see libpgbulkload.md for ownership and error contracts. */
extern PGDLLEXPORT Datum RunBulkLoad(PG_FUNCTION_ARGS);
extern PGDLLEXPORT char **ReadCSVFields(Parser *parser);
extern PGDLLEXPORT HeapTuple ConvertCSVFields(Parser *parser, Checker *checker);
extern PGDLLEXPORT char *ReadBinaryRecord(Parser *parser);
extern PGDLLEXPORT const Field *GetBinaryFields(Parser *parser, int *count);
extern PGDLLEXPORT HeapTuple ConvertBinaryRecord(Parser *parser, Checker *checker,
												  char *record);

#endif
