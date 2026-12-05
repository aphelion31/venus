# Multi-stage production build for Venus (static React Router SPA + Rust binary)

FROM oven/bun:1.4.4-slim AS web-builder
WORKDIR /app/web
COPY web/package.json web/bun.lock ./
RUN bun install --frozen-lockfile
COPY web ./
RUN bun run build

FROM rust:1-bookworm AS builder
WORKDIR /app
ARG CARGO_BUILD_JOBS
COPY Cargo.toml Cargo.lock ./
RUN mkdir src && echo 'fn main() {}' > src/main.rs && \
    sh -c 'if [ -n "$CARGO_BUILD_JOBS" ]; then CARGO_BUILD_JOBS="$CARGO_BUILD_JOBS" cargo build --release --locked --bin venus; else cargo build --release --locked --bin venus; fi' && \
    rm -rf src
COPY src src
COPY assets assets
COPY migrations migrations
RUN touch src/main.rs && \
    sh -c 'if [ -n "$CARGO_BUILD_JOBS" ]; then CARGO_BUILD_JOBS="$CARGO_BUILD_JOBS" cargo build --release --locked --bin venus; else cargo build --release --locked --bin venus; fi'

FROM debian:bookworm-slim AS runtime
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd --gid 1001 venus \
    && useradd --uid 1001 --gid venus --create-home venus
WORKDIR /srv/venus
COPY --from=builder /app/target/release/venus /usr/local/bin/venus
COPY --from=web-builder --chown=venus:venus /app/web/build/client /srv/venus/web/build/client
RUN chown -R venus:venus /srv/venus
ENV BIND=0.0.0.0:3000 \
    WEB_DIR=/srv/venus/web/build/client \
    RUST_LOG=info,tower_http=warn \
    HOME=/home/venus
USER venus
EXPOSE 3000
HEALTHCHECK --interval=15s --timeout=5s --start-period=10s --retries=3 \
    CMD curl -sf http://127.0.0.1:3000/ready >/dev/null || exit 1
ENTRYPOINT ["/usr/local/bin/venus"]
