# Blood with what it needs to build programs.
FROM debian:13-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl git clang lld libc6-dev xz-utils zstd && rm -rf /var/lib/apt/lists/*
COPY install_blood.sh /tmp/install_blood.sh
RUN sh /tmp/install_blood.sh
ENV PATH=/root/.blood/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
