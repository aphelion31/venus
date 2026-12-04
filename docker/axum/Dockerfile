# Multi-stage production build for Venus (Rust binary)

FROM rust:1.98.1-bookworm AS builder
WORKDIR /app
COPY Cargo.toml Cargo.lock ./
RUN mkdir src && echo 'fn main() {}' > src/main.rs && cargo build --release --locked --bin venus && rm -rf src
COPY src src
COPY assets assets
COPY migrations migrations
RUN touch src/main.rs && cargo build --release --locked --bin venus

FROM debian:bookworm-slim AS runtime
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd --gid 1001 venus \
    && useradd --uid 1001 --gid venus --create-home venus
WORKDIR /srv/venus
COPY --from=builder /app/target/release/venus /usr/local/bin/venus
RUN chown -R venus:venus /srv/venus
ENV BIND=0.0.0.0:3000 \
    RUST_LOG=info,tower_http=warn \
    HOME=/home/venus
USER venus
EXPOSE 3000
HEALTHCHECK --interval=15s --timeout=5s --start-period=10s --retries=3 \
    CMD curl -sf http://127.0.0.1:3000/ready >/dev/null || exit 1
ENTRYPOINT ["/usr/local/bin/venus"]
