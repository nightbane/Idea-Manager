# --- Build -------------------------------------------------------------
# The builder and runtime must share an Alpine release: Erlang's crypto library
# links against its OpenSSL. This digest is Alpine 3.24; change both together.
FROM elixir:1.16-alpine@sha256:f238bb05616056bb8aad3da83699dda8b1f45436f1fe7817a773c1e87d8c2034 AS deps

# exqlite normally downloads a prebuilt SQLite binding; the toolchain is there
# for platforms that have none.
RUN apk add --no-cache build-base
RUN mix local.hex --force && mix local.rebar --force

WORKDIR /app
COPY mix.exs mix.lock ./
RUN mix deps.get

# --- Tests: docker build --target test -t tracker-test . && docker run --rm tracker-test
FROM deps AS test
ENV MIX_ENV=test
RUN mix deps.compile
COPY . .
CMD ["mix", "test"]

FROM deps AS builder
ENV MIX_ENV=prod
COPY config/config.exs config/prod.exs config/
RUN mix deps.compile
COPY config/runtime.exs config/
COPY lib lib
COPY priv priv
RUN mix compile --warnings-as-errors && mix release

# --- Runtime -----------------------------------------------------------
FROM alpine:3.24

# ncurses-libs is needed by the Erlang VM itself.
RUN apk add --no-cache sqlite-libs libstdc++ ncurses-libs \
    && adduser -D -H tracker \
    && install -d -o tracker -g tracker /data

WORKDIR /app
COPY --from=builder /app/_build/prod/rel/project_tracker ./

# No Erlang distribution, so port 4000 is the only one opened.
ENV RELEASE_DISTRIBUTION=none \
    RELEASE_TMP=/tmp \
    LANG=C.UTF-8 \
    BIND_IP=0.0.0.0 \
    DATABASE_PATH=/data/project_tracker.db

USER tracker
VOLUME /data
EXPOSE 4000

CMD ["sh", "-c", "bin/project_tracker eval 'ProjectTracker.Release.migrate()' && exec bin/project_tracker start"]
