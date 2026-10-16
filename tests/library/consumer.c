/*
 * Copyright (c) 2026, pg_parallel_bulkload contributors
 * SPDX-License-Identifier: BSD-3-Clause
 */
#include "libpgbulkload.h"
#include "access/table.h"
#include "utils/builtins.h"

PG_MODULE_MAGIC;
PG_FUNCTION_INFO_V1(consume_bulkload);
PG_FUNCTION_INFO_V1(inspect_fields);

Datum PGDLLEXPORT consume_bulkload(PG_FUNCTION_ARGS);
Datum PGDLLEXPORT inspect_fields(PG_FUNCTION_ARGS);

Datum
consume_bulkload(PG_FUNCTION_ARGS)
{
	return RunBulkLoad(fcinfo);
}

Datum
inspect_fields(PG_FUNCTION_ARGS)
{
	Relation rel = table_open(PG_GETARG_OID(0), AccessShareLock);
	char *path = text_to_cstring(PG_GETARG_TEXT_PP(1));
	bool binary = PG_GETARG_BOOL(2);
	Parser *parser = binary ? CreateBinaryParser() : CreateCSVParser();
	Checker checker = {0};
	int rows = 0;

	checker.encoding = -1;
	CheckerInit(&checker, rel, NULL);
	if (binary)
	{
		ParserParam(parser, "COL", pstrdup("CHAR(4)"));
		ParserParam(parser, "COL", pstrdup("CHAR(12)"));
		ParserParam(parser, "STRIDE", pstrdup("17"));
	}
	ParserInit(parser, &checker, path, RelationGetDescr(rel), false, PG_GET_COLLATION());
	for (;;)
	{
		HeapTuple tuple;

		if (binary)
		{
			char *record = ReadBinaryRecord(parser);
			const Field *fields;
			int count;

			if (record == NULL)
				break;
			fields = GetBinaryFields(parser, &count);
			if (count != 2 || fields[0].offset != 0 || fields[0].len != 4 ||
				fields[1].offset != 4 || fields[1].len != 12 ||
				memcmp(record, rows == 0 ? "0001alpha       " : "0002beta        ", 16) != 0)
				elog(ERROR, "fixed-width borrowed fields differ");
			tuple = ConvertBinaryRecord(parser, &checker, record);
		}
		else
		{
			char **fields = ReadCSVFields(parser);

			if (fields == NULL)
				break;
			if (parser->parsing_field != 2 || fields[0] == NULL || fields[1] == NULL ||
				strcmp(fields[0], rows == 0 ? "1" : "2") != 0 ||
				strcmp(fields[1], rows == 0 ? "comma,quote\"" : "line\nbreak") != 0)
				elog(ERROR, "CSV borrowed fields differ");
			tuple = ConvertCSVFields(parser, &checker);
		}
		if (tuple == NULL)
			elog(ERROR, "field conversion returned no tuple");
		rows++;
	}
	ParserTerm(parser);
	CheckerTerm(&checker);
	table_close(rel, AccessShareLock);
	PG_RETURN_INT32(rows);
}
