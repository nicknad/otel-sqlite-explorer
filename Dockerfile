# ------------------------------------------------------------
# Log Explorer image: read-only web UI over the otel-sqlite sink
# database on the shared /data volume.
#
#   docker build -t log-explorer:latest .
#
# Used by otel-sqlite's docker/compose.stack-e2e.yml as the
# `explorer` service; runs as uid 10001 to match the sink's
# file ownership on the shared volume.
# ------------------------------------------------------------

FROM golang:1.27-trixie AS builder
WORKDIR /src

COPY go.mod go.sum ./
RUN go mod download

COPY . .
ARG REVISION="unknown"
RUN CGO_ENABLED=0 GOOS=linux go build \
    -trimpath \
    -ldflags="-s -w -X main.revision=${REVISION}" \
    -o /out/log-explorer ./cmd/server

# ------------------------------------------------------------
# Runtime image
# ------------------------------------------------------------

FROM debian:trixie-slim AS runtime

ARG REVISION="unknown"

# debian:trixie-slim already carries the zlib1g fix but still ships the
# pre-fix libzstd1 (CVE-2026-124851, fixed in 1.5.7+dfsg-1+deb13u1 from
# trixie-security). Install the current package so the release CVE gate stays
# green without a reviewed exception. Drop this once the base tag catches up.
RUN apt-get update \
    && apt-get install -y --no-install-recommends libzstd1 \
    && rm -rf /var/lib/apt/lists/*

LABEL org.opencontainers.image.title="log-explorer" \
      org.opencontainers.image.description="Read-only web UI for OTel logs stored in SQLite" \
      org.opencontainers.image.revision="${REVISION}" \
      org.opencontainers.image.licenses="MIT"

RUN useradd \
        --system \
        --uid 10001 \
        --create-home \
        --shell /usr/sbin/nologin \
        log-explorer \
    && mkdir -p /data \
    && chown -R log-explorer:log-explorer /data

COPY --from=builder /out/log-explorer /usr/local/bin/log-explorer

USER log-explorer

EXPOSE 8080

# Default: point at the sink database mounted at /data.
ENTRYPOINT ["/usr/local/bin/log-explorer"]
CMD ["-db", "/data/otel-logs.db", "-addr", ":8080"]
