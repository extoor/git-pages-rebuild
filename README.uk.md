[English](README.md) | **Українська** | [Русский](README.ru.md)

# git-pages-rebuild

[![image](https://github.com/extoor/git-pages-rebuild/actions/workflows/image.yml/badge.svg)](https://github.com/extoor/git-pages-rebuild/actions/workflows/image.yml)
[![image scan](https://github.com/extoor/git-pages-rebuild/actions/workflows/scan.yml/badge.svg)](https://github.com/extoor/git-pages-rebuild/actions/workflows/scan.yml)
[![checks](https://github.com/extoor/git-pages-rebuild/actions/workflows/checks.yml/badge.svg)](https://github.com/extoor/git-pages-rebuild/actions/workflows/checks.yml)
[![upstream](https://github.com/extoor/git-pages-rebuild/actions/workflows/upstream.yml/badge.svg)](https://github.com/extoor/git-pages-rebuild/actions/workflows/upstream.yml)
[![license](https://img.shields.io/github/license/extoor/git-pages-rebuild)](LICENSE)

[git-pages](https://codeberg.org/git-pages/git-pages) (сервер статичних сайтів для Forgejo / Gitea / Codeberg Pages:
сайти публікуються з git-репозиторію або архіву й віддаються за іменем хоста), зібраний з upstream-релізу без відомих
вразливостей HIGH / CRITICAL, без оболонки, від користувача без root.

Образ: `ghcr.io/extoor/git-pages-rebuild`, linux/amd64 і linux/arm64.

## Навіщо

Upstream-образ 0.10.2 має 46 знахідок HIGH (trivy): 34 у вбудованому Caddy, 7 у самому git-pages (стандартна
бібліотека Go 1.26.10 і `golang.org/x/net` v0.62.0), 5 у supervisord. Він працює від root і містить busybox.

## Чим відрізняється від upstream

| | upstream | цей образ |
|---|---|---|
| Вміст | git-pages, Caddy (ACME, TLS), supervisord, busybox | лише git-pages: TLS — справа ingress / reverse proxy перед ним |
| Збірка | Go 1.26.10 | актуальний Go і `distroless/static-debian13:nonroot`, обидва закріплені digest (Dependabot) |
| Модулі Go | як у upstream `go.mod` | модулі з відомими вразливостями підняті до виправленого релізу (`GO_MODULE_BUMPS` у [Dockerfile](Dockerfile)) |
| Користувач | root | 65532:65532, працює з read-only кореневою файловою системою |
| Оболонка, пакетний менеджер | busybox | немає |
| Точка входу | `CMD ["git-pages"]` (`/bin/git-pages`) | `ENTRYPOINT ["/usr/bin/git-pages"]`: передавайте лише прапорці (`-config …`) |
| Розкладка | `/app`, `/app/config.toml`, `/app/data` | та сама (`/app/data` належить 65532) |

Типовий `/app/config.toml` — це upstream `conf/config.docker.toml`: сторінки на `:3000`, proxy на `:3001`, метрики
на `:3002`, дані й секрети в `/app/data`. Кожне налаштування можна задати й змінною оточення
(`git-pages -print-config-env-vars` виводить їх список, напр. `PAGES_STORAGE_TYPE`).

Шляхи для запису при read-only кореневій файловій системі: `/tmp` (туди клонуються репозиторії, розмір — більший за
`limits.max-site-size`) і `/app/data` (якщо сховище не S3).

`HEALTHCHECK` немає: `/.git-pages/health` відповідає лише для опублікованого сайту, тож перевіряйте listener метрик
(`GET :3002/metrics`) або TCP-порт.

## Теги

- `<version>-sec` (напр. `0.10.2-sec`), `<version>-sec-r<n>` — перезбірка тієї ж upstream-версії зі змінами тут
  (див. [CHANGELOG.md](CHANGELOG.md)); закріплюйте разом із digest;
- `latest` і `sha-<commit>` з `main`; `weekly-<date>` з щотижневої перезбірки (актуальні базові образи).

## Використання (docker compose)

```yaml
services:
  git-pages:
    image: ghcr.io/extoor/git-pages-rebuild:0.10.2-sec@sha256:<digest>
    volumes:
      - ./config.toml:/app/config.toml:ro   # [[wildcard]] для вашого forge, див. upstream conf/config.example.toml
      - pages-data:/app/data                # належить 65532:65532
    read_only: true
    tmpfs:
      - /tmp:size=256m,uid=65532,gid=65532,mode=0700
    cap_drop: [ALL]
    security_opt: [no-new-privileges:true]
    mem_limit: 512m
    pids_limit: 256
    ports:
      - 127.0.0.1:3000:3000                 # за reverse proxy, що завершує TLS
volumes:
  pages-data:
```

Мінімальний `[[wildcard]]` для Forgejo на `git.example.org`, що віддає `<user>.pages.example.org`:

```toml
[[wildcard]]
domain = "pages.example.org"
clone-url = "https://git.example.org/<user>/<project>.git"
index-repo = "pages"
index-repo-branch = "pages"
authorization = "forgejo"
```

## Як збирається й перевіряється

- `upstream.env` закріплює реліз і його коміт; `fetch-upstream.sh` клонує його в `./src`, перевіряє коміт і
  зупиняється, якщо змінилися upstream Dockerfile, ліцензія або docker-конфіг (копії в `upstream/`).
- `test.yml` (кожен pull request і push): збірка, trivy (будь-яка HIGH / CRITICAL — провал), не root, без оболонки,
  `-version`, потім запуск read-only без capabilities: завантаження без авторизації відхиляється (401), архів,
  завантажений у тестовому insecure-режимі, віддається назад байт у байт, невідомий хост отримує 404, метрики
  відповідають.
- `image.yml`: на `main` публікує образ з атестацією походження і SBOM, створює git-тег нового релізу; щотижнева
  перезбірка; pull request-и Dependabot зливаються, коли зелені (major-оновлення лишаються людині).
- `scan.yml`: щоденне сканування trivy образу `latest` (вкладка Security, червоний бейдж при новій CVE);
  `upstream.yml`: щоденна перевірка нового релізу git-pages (червоний бейдж, далі оновлення вручну).

Новий upstream-реліз: прочитайте його нотатки, задайте `GITPAGES_VERSION`, `GITPAGES_COMMIT` і `REVISION=1` в
`upstream.env`, перевірте `GO_MODULE_BUMPS` у Dockerfile (приберіть те, що вже є в upstream `go.mod`), запустіть
`./fetch-upstream.sh`, додайте запис у CHANGELOG, push.

## Ліцензія

Файли цього репозиторію: MIT ([LICENSE](LICENSE)). Сам git-pages: 0BSD
([upstream/LICENSE.txt](upstream/LICENSE.txt)); вона є в образі в `/usr/share/doc/git-pages/`.
