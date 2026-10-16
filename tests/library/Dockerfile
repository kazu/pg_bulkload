FROM ppbl-t3-baseline:debug
COPY vendor/pg_bulkload /opt/libpgbulkload
WORKDIR /opt/libpgbulkload
RUN ulimit -v 4194304; \
    make -j2 USE_PGXS=1 PG_CONFIG=/usr/lib/postgresql/18/bin/pg_config && \
    make USE_PGXS=1 install DESTDIR=/opt/library-install && \
    install -m 755 /opt/library-install/usr/lib/postgresql/18/lib/libpgbulkload.so /usr/lib/postgresql/18/lib/ && \
    install -m 755 /opt/library-install/usr/lib/postgresql/18/lib/pg_bulkload.so /usr/lib/postgresql/18/lib/pg_bulkload_t3.so && \
    cp -a /opt/library-install/usr/include/postgresql/18/server/extension/libpgbulkload /usr/include/postgresql/18/server/extension/ && \
    mv /usr/lib/postgresql/18/bin/pg_bulkload /usr/lib/postgresql/18/bin/pg_bulkload.baseline && \
    install -m 755 bin/pg_bulkload /usr/lib/postgresql/18/bin/pg_bulkload.candidate && \
    install -m 755 tests/library/loader.sh /usr/lib/postgresql/18/bin/pg_bulkload && \
    chmod +x tests/library/prepare-loader.sh && \
    ln -s pg_bulkload /usr/lib/postgresql/18/bin/pg_bulkload_t3 && \
    cc -fPIC -shared -I/usr/include/postgresql/18/server/extension/libpgbulkload \
       -I/usr/include/postgresql/18/server -I/usr/include/postgresql tests/library/consumer.c \
       -L/usr/lib/postgresql/18/lib -lpgbulkload \
       -Wl,-rpath,/usr/lib/postgresql/18/lib \
       -o /usr/lib/postgresql/18/lib/pg_bulkload_consumer.so && \
    chown -R postgres:postgres /opt/libpgbulkload
WORKDIR /bench
