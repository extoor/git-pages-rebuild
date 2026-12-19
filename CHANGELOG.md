# Changelog

One entry per image release tag (`<git-pages-version>-sec[-r<n>]`, see upstream.env); the top one must match
upstream.env (checked by the checks workflow).

## 0.10.2-sec

2026-12-20

- First build: git-pages 0.10.2 (codeberg.org/git-pages/git-pages, commit 7dadc47) with Go 1.27.5 (Alpine 3.25,
  pinned by digest), `golang.org/x/net` raised from v0.62.0 to v0.65.0, static, on
  `gcr.io/distroless/static-debian13:nonroot` (pinned by digest), runs as 65532:65532. Upstream image 0.10.2: 46 HIGH
  by trivy (34 Caddy, 7 git-pages, 5 supervisord).
- git-pages only, without Caddy and supervisord; same `/app` layout and default config as upstream.
