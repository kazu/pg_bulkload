#
# pg_bulkload: lib/Makefile
#
#    Copyright (c) 2007-2026, NTT, Inc.
#
SRCS = \
	binary.c \
	logger.c \
	parser_binary.c \
	parser_csv.c \
	parser_function.c \
	parser_tuple.c \
	pg_btree.c \
	bulkload.c \
	pg_strutil.c \
	reader.c \
	source.c \
	writer.c \
	writer_binary.c \
	writer_buffered.c \
	writer_direct.c \
	writer_parallel.c \
	pgut/pgut-be.c \
	pgut/pgut-ipc.c
OBJS = $(SRCS:.c=.o)
MODULE_big = libpgbulkload
MODULES = pg_bulkload

EXTENSION = pg_bulkload

# set pg_bulkload version
BULKLOAD_VERSION = $(shell grep "PG_BULKLOAD_VERSION" ../include/common.h | cut -d " " -f 3 | tr -d '"')

#supports EXTENSION (for >=9.1)
DATA_built = pg_bulkload--$(BULKLOAD_VERSION).sql \
	pg_bulkload.control
DATA = pg_bulkload--3.1.23--3.1.24.sql

PG_CPPFLAGS = -I../include -I$(libpq_srcdir)
PG_CFLAGS = -fno-semantic-interposition
SHLIB_LINK = $(libpq) -lpthread

# handle to which function to be published from this shared library
# see src/Makefile.shlib in PostgreSQL
SHLIB_EXPORTS = libpgbulkload_exports.txt
# MODULES must not hide the component symbols selected by SHLIB_EXPORTS.
override CFLAGS_SL_MODULE =

ifdef USE_PROFILE
PG_CPPFLAGS += -DENABLE_BULKLOAD_PROFILE
endif

ifndef USE_PGXS
top_builddir = ../../..
makefile_global = $(top_builddir)/src/Makefile.global
ifeq "$(wildcard $(makefile_global))" ""
USE_PGXS = 1	# use pgxs if not in contrib directory
endif
endif

ifdef USE_PGXS
PG_CONFIG = pg_config
PGXS := $(shell $(PG_CONFIG) --pgxs)
include $(PGXS)
else
subdir = contrib/pg_bulkload
include $(makefile_global)
include $(top_srcdir)/contrib/contrib-global.mk
endif

# remove dependency to libxml2 and libxslt
LIBS := $(filter-out -lxml2, $(LIBS))
LIBS := $(filter-out -lxslt, $(LIBS))

.PHONY: subclean
clean: subclean

subclean:
	rm -f nbtsort.c

LDFLAGS+=-Wl,--build-id

pg_bulkload$(DLSUFFIX): pg_bulkload.o libpgbulkload$(DLSUFFIX)
	$(CC) $(CFLAGS) $(LDFLAGS) $(LDFLAGS_SL) -shared -o $@ pg_bulkload.o \
		-L. -lpgbulkload -Wl,-rpath,'$$ORIGIN'

pg_bulkload--$(BULKLOAD_VERSION).sql: pg_bulkload.sql.in
	sed 's,MODULE_PATHNAME,$$libdir/pg_bulkload,g' $< \
	| sed 's,BULKLOAD_VERSION,$(BULKLOAD_VERSION),g' > $@

pg_bulkload.control: pg_bulkload.control.in
	sed 's,BULKLOAD_VERSION,$(BULKLOAD_VERSION),g' $< > $@

.PHONY: install-library-headers uninstall-library-headers
install: install-library-headers
install-library-headers:
	$(MKDIR_P) '$(DESTDIR)$(includedir_server)/extension/libpgbulkload/pgut'
	$(INSTALL_DATA) ../include/*.h '$(DESTDIR)$(includedir_server)/extension/libpgbulkload/'
	$(INSTALL_DATA) pgut/*.h '$(DESTDIR)$(includedir_server)/extension/libpgbulkload/pgut/'

uninstall: uninstall-library-headers
uninstall-library-headers:
	rm -f $(addprefix '$(DESTDIR)$(includedir_server)/extension/libpgbulkload/',$(notdir $(wildcard ../include/*.h)))
	rm -f $(addprefix '$(DESTDIR)$(includedir_server)/extension/libpgbulkload/pgut/',$(notdir $(wildcard pgut/*.h)))
