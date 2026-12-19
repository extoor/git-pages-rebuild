# git-pages (codeberg.org/git-pages/git-pages) built from the upstream release in ./src (fetch-upstream.sh), so the
# image has no known HIGH / CRITICAL vulnerability. Differences from upstream (upstream/Dockerfile):
#   - only git-pages: no Caddy and no supervisord (TLS is the job of the ingress in front of it); the upstream image
#     runs git-pages alone by default as well;
#   - built with the current Go, pinned by digest (Dependabot proposes updates), static (CGO off), trimmed paths, the
#     version stamped in (`git-pages -version`);
#   - Go modules with known vulnerabilities raised to a fixed release (GO_MODULE_BUMPS below); drop a bump once
#     upstream's go.mod has it;
#   - runs on gcr.io/distroless/static-debian13:nonroot (CA certificates, no shell, no package manager) as 65532:65532,
#     so the root file system can be read-only: give it a writable /tmp (repositories are cloned there) and /app/data
#     (the fs storage of the default config) or S3 storage;
#   - same layout as upstream otherwise: working directory /app, /app/config.toml = upstream conf/config.docker.toml
#     (listens on :3000 pages, :3001 proxy, :3002 metrics), data in /app/data.
# The build context is the repository root; the upstream sources are in ./src.

FROM docker.io/library/golang:1.27.5-alpine3.25@sha256:8a75a689dd0c842764e6df05ff6d8a06fd2c2824f3668352f747bef28e6b39fa AS build
ARG GITPAGES_VERSION
# module@version pairs raised over upstream's go.mod (fixed vulnerabilities), space separated
ARG GO_MODULE_BUMPS="golang.org/x/net@v0.65.0"
WORKDIR /src
ENV CGO_ENABLED=0 GOTOOLCHAIN=local GOFLAGS="-trimpath -buildvcs=false"
COPY src/go.mod src/go.sum ./
# go get checks every new module against the Go checksum database (GONOSUMDB / GOFLAGS=-insecure are not set)
RUN go get $GO_MODULE_BUMPS && go mod download && go mod verify
COPY src/*.go ./
COPY src/src/ ./src/
RUN test -n "$GITPAGES_VERSION" \
    && go mod tidy && go mod verify \
    && go build -ldflags "-s -w -X main.versionOverride=v$GITPAGES_VERSION" -o /out/git-pages . \
    && mkdir -p /out/app/data

FROM gcr.io/distroless/static-debian13:nonroot@sha256:8ce6dd87e9823c5b48dcfb2c8604714ccb351ce59607327bcc4957448da279b5
COPY --from=build /out/git-pages /usr/bin/git-pages
COPY src/LICENSE.txt /usr/share/doc/git-pages/LICENSE.txt
COPY src/conf/config.docker.toml /app/config.toml
COPY --from=build --chown=65532:65532 /out/app/data /app/data
WORKDIR /app
USER 65532:65532
# pages, proxy, metrics
EXPOSE 3000/tcp 3001/tcp 3002/tcp
ENTRYPOINT ["/usr/bin/git-pages"]
