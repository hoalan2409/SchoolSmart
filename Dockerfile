FROM rust:1.101-slim-trixie AS build
WORKDIR /src
COPY Cargo.toml Cargo.lock ./
COPY .sqlx .sqlx
COPY crates crates
ENV SQLX_OFFLINE=true
RUN --mount=type=cache,target=/usr/local/cargo/registry \
    --mount=type=cache,target=/src/target \
    cargo build --release --locked -p schoolsmart-api \
    && cp target/release/schoolsmart-api /schoolsmart-api

FROM gcr.io/distroless/cc-debian13:nonroot
COPY --from=build /schoolsmart-api /schoolsmart-api
EXPOSE 8000
ENTRYPOINT ["/schoolsmart-api"]
