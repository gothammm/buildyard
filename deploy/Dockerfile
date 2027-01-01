# The server of Buildyard, without runners, for a machine in the cloud:
#   docker build --build-arg VERSION=0.6.0 -t buildyard deploy
FROM debian:trixie-slim AS get
RUN apt-get update -q && apt-get install -y -q --no-install-recommends ca-certificates curl
ARG VERSION
COPY . /here
# A program that lies here is used instead of a release.
RUN set -eu; mkdir /out; \
    if [ -f /here/buildyard ]; then install -m 755 /here/buildyard /out/buildyard; else \
      from="https://github.com/gothammm/buildyard/releases/download/v$VERSION"; \
      curl -fsSL "$from/install.sh" -o /tmp/install.sh; \
      BUILDYARD_FROM="$from" BUILDYARD_BIN=/out sh /tmp/install.sh; \
    fi

FROM debian:trixie-slim
RUN useradd --system --no-create-home app && mkdir /data
COPY --from=get /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/ca-certificates.crt
COPY --from=get /out/buildyard /usr/local/bin/buildyard
ENV BUILDYARD_LISTEN=0.0.0.0 BUILDYARD_PORT=8080 BUILDYARD_DATA=/data/server BUILDYARD_ENV_FILE=none
EXPOSE 8080
# A new disk belongs to root. The server gets its folder, and then runs without any right beyond that.
CMD ["sh", "-c", "umask 077 && mkdir -p /data/server && chown app /data/server && exec setpriv --reuid=app --regid=app --clear-groups --bounding-set=-all --no-new-privs buildyard serve"]
