#!/usr/bin/env bash
set -euo pipefail
ulimit -v 4194304
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
source=/review/vendor/pg_bulkload
cp -a /opt/libpgbulkload "$work/pg_bulkload-3.1.24"
cp "$source/SPECS/pg_bulkload-pg18.spec" "$work/pg_bulkload-3.1.24/SPECS/"
mkdir -p "$work/rpmbuild/SOURCES" "$work/payload"
tar -czf "$work/rpmbuild/SOURCES/pg_bulkload-3.1.24.tar.gz" \
    -C "$work" pg_bulkload-3.1.24
rpmspec --parse "$source/SPECS/pg_bulkload-pg18.spec" > "$work/expanded.spec"
# The Debian build image has PG headers at a different path from PGDG RPMs.
export MAKEFLAGS='includedir_server=/usr/pgsql-18/include/server'
rpmbuild -bb --nodeps --define "_topdir $work/rpmbuild" \
    "$source/SPECS/pg_bulkload-pg18.spec"
packages=("$work"/rpmbuild/RPMS/*/pg_bulkload-3.1.24-1.*.rpm)
[[ ${#packages[@]} == 1 ]]
rpm -qpl "${packages[0]}"
rpm2cpio "${packages[0]}" | (cd "$work/payload" && cpio -idm --quiet)
headers=$work/payload/usr/pgsql-18/include/server/extension/libpgbulkload
if [[ ! -f $headers/libpgbulkload.h ]]; then
    printf 'RPM missing public header: libpgbulkload.h\n' >&2
    exit 1
fi
cc -fPIC -shared -I"$headers" -I"$(pg_config --includedir-server)" \
    -I"$(pg_config --includedir)" /opt/libpgbulkload/tests/library/consumer.c \
    -L"$work/payload/usr/pgsql-18/lib" -lpgbulkload \
    -Wl,-rpath,"$work/payload/usr/pgsql-18/lib" -o "$work/consumer.so"
printf 'RPM public headers and external C consumer: PASS\n'
