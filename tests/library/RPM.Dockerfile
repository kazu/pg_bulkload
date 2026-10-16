FROM ppbl-t3-combined:0
RUN ulimit -v 4194304 && apt-get update && \
    apt-get install -y --no-install-recommends rpm cpio && \
    rm -rf /var/lib/apt/lists/*
