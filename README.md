**English** | [Українська](README.uk.md) | [Русский](README.ru.md)

# git-pages-rebuild

[![image](https://github.com/extoor/git-pages-rebuild/actions/workflows/image.yml/badge.svg)](https://github.com/extoor/git-pages-rebuild/actions/workflows/image.yml)
[![image scan](https://github.com/extoor/git-pages-rebuild/actions/workflows/scan.yml/badge.svg)](https://github.com/extoor/git-pages-rebuild/actions/workflows/scan.yml)
[![checks](https://github.com/extoor/git-pages-rebuild/actions/workflows/checks.yml/badge.svg)](https://github.com/extoor/git-pages-rebuild/actions/workflows/checks.yml)
[![upstream](https://github.com/extoor/git-pages-rebuild/actions/workflows/upstream.yml/badge.svg)](https://github.com/extoor/git-pages-rebuild/actions/workflows/upstream.yml)
[![license](https://img.shields.io/github/license/extoor/git-pages-rebuild)](LICENSE)

[git-pages](https://codeberg.org/git-pages/git-pages) (a static site server for Forgejo / Gitea / Codeberg Pages:
sites are published from a git repository or an archive and served by host name), built from the upstream release
without known HIGH / CRITICAL vulnerabilities, without a shell, as a non-root user.

Image: `ghcr.io/extoor/git-pages-rebuild`, linux/amd64 and linux/arm64.

## Why

The upstream image 0.10.2 has 46 HIGH findings (trivy): 34 in the bundled Caddy, 7 in git-pages itself (Go standard
library 1.26.10 and `golang.org/x/net` v0.62.0), 5 in supervisord. It runs as root and ships busybox.

## What differs from upstream

| | upstream | this image |
|---|---|---|
| Contents | git-pages, Caddy (ACME, TLS), supervisord, busybox | git-pages only: TLS belongs to the ingress / reverse proxy in front |
| Build | Go 1.26.10 | current Go and `distroless/static-debian13:nonroot`, both pinned by digest (Dependabot) |
| Go modules | as in upstream `go.mod` | modules with known vulnerabilities raised to a fixed release (`GO_MODULE_BUMPS` in the [Dockerfile](Dockerfile)) |
| User | root | 65532:65532, read-only root file system works |
| Shell, package manager | busybox | no |
| Entry point | `CMD ["git-pages"]` (`/bin/git-pages`) | `ENTRYPOINT ["/usr/bin/git-pages"]`: pass only the flags (`-config …`) |
| Layout | `/app`, `/app/config.toml`, `/app/data` | the same (`/app/data` owned by 65532) |

The default `/app/config.toml` is upstream's `conf/config.docker.toml`: pages on `:3000`, proxy on `:3001`, metrics
on `:3002`, data and secrets in `/app/data`. Every setting can also be given as an environment variable
(`git-pages -print-config-env-vars` lists them, e.g. `PAGES_STORAGE_TYPE`).

Writable paths with a read-only root file system: `/tmp` (repositories are cloned there, size it above
`limits.max-site-size`) and `/app/data` (unless the storage is S3).

There is no `HEALTHCHECK`: `/.git-pages/health` answers only for a published site, so probe the metrics listener
(`GET :3002/metrics`) or the TCP port.

## Tags

- `<version>-sec` (e.g. `0.10.2-sec`), `<version>-sec-r<n>` for a rebuild of the same upstream version with changes
  here (see [CHANGELOG.md](CHANGELOG.md)); pin it with its digest;
- `latest` and `sha-<commit>` from `main`; `weekly-<date>` from the weekly rebuild (current base images).

## Usage (docker compose)

```yaml
services:
  git-pages:
    image: ghcr.io/extoor/git-pages-rebuild:0.10.2-sec@sha256:<digest>
    volumes:
      - ./config.toml:/app/config.toml:ro   # [[wildcard]] for your forge, see upstream conf/config.example.toml
      - pages-data:/app/data                # owned by 65532:65532
    read_only: true
    tmpfs:
      - /tmp:size=256m,uid=65532,gid=65532,mode=0700
    cap_drop: [ALL]
    security_opt: [no-new-privileges:true]
    mem_limit: 512m
    pids_limit: 256
    ports:
      - 127.0.0.1:3000:3000                 # behind a reverse proxy that terminates TLS
volumes:
  pages-data:
```

A minimal `[[wildcard]]` for a Forgejo at `git.example.org` serving `<user>.pages.example.org`:

```toml
[[wildcard]]
domain = "pages.example.org"
clone-url = "https://git.example.org/<user>/<project>.git"
index-repo = "pages"
index-repo-branch = "pages"
authorization = "forgejo"
```

## How it is built and checked

- `upstream.env` pins the release and its commit; `fetch-upstream.sh` clones it into `./src`, checks the commit and
  stops when upstream's Dockerfile, license or docker config changed (copies in `upstream/`).
- `test.yml` (every pull request and push): build, trivy (any HIGH / CRITICAL fails), not root, no shell, `-version`,
  then a read-only run without capabilities: an upload without authorization is refused (401), an archive uploaded
  in the test-only insecure mode is served back byte for byte, an unknown host gets 404, metrics answer.
- `image.yml`: on `main` publishes the image with provenance attestation and SBOM, creates the git tag of a new
  release; weekly rebuild; Dependabot pull requests are merged when green (major updates are left for a person).
- `scan.yml`: daily trivy scan of `latest` (Security tab, red badge on a new CVE); `upstream.yml`: daily check for a
  new git-pages release (red badge, then the bump is done by hand).

New upstream release: read its notes, set `GITPAGES_VERSION`, `GITPAGES_COMMIT` and `REVISION=1` in `upstream.env`,
check `GO_MODULE_BUMPS` in the Dockerfile (drop what upstream's `go.mod` already has), run `./fetch-upstream.sh`, add
a CHANGELOG entry, push.

## License

The files of this repository: MIT ([LICENSE](LICENSE)). git-pages itself: 0BSD
([upstream/LICENSE.txt](upstream/LICENSE.txt)); it is in the image under `/usr/share/doc/git-pages/`.
