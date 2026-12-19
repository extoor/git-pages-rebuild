[English](README.md) | [Українська](README.uk.md) | **Русский**

# git-pages-rebuild

[![image](https://github.com/extoor/git-pages-rebuild/actions/workflows/image.yml/badge.svg)](https://github.com/extoor/git-pages-rebuild/actions/workflows/image.yml)
[![image scan](https://github.com/extoor/git-pages-rebuild/actions/workflows/scan.yml/badge.svg)](https://github.com/extoor/git-pages-rebuild/actions/workflows/scan.yml)
[![checks](https://github.com/extoor/git-pages-rebuild/actions/workflows/checks.yml/badge.svg)](https://github.com/extoor/git-pages-rebuild/actions/workflows/checks.yml)
[![upstream](https://github.com/extoor/git-pages-rebuild/actions/workflows/upstream.yml/badge.svg)](https://github.com/extoor/git-pages-rebuild/actions/workflows/upstream.yml)
[![license](https://img.shields.io/github/license/extoor/git-pages-rebuild)](LICENSE)

[git-pages](https://codeberg.org/git-pages/git-pages) (сервер статических сайтов для Forgejo / Gitea / Codeberg
Pages: сайты публикуются из git-репозитория или архива и отдаются по имени хоста), собранный из upstream-релиза без
известных уязвимостей HIGH / CRITICAL, без оболочки, от пользователя без root.

Образ: `ghcr.io/extoor/git-pages-rebuild`, linux/amd64 и linux/arm64.

## Зачем

У upstream-образа 0.10.2 46 находок HIGH (trivy): 34 во встроенном Caddy, 7 в самом git-pages (стандартная
библиотека Go 1.26.10 и `golang.org/x/net` v0.62.0), 5 в supervisord. Он работает от root и содержит busybox.

## Чем отличается от upstream

| | upstream | этот образ |
|---|---|---|
| Содержимое | git-pages, Caddy (ACME, TLS), supervisord, busybox | только git-pages: TLS — дело ingress / reverse proxy перед ним |
| Сборка | Go 1.26.10 | текущий Go и `distroless/static-debian13:nonroot`, оба закреплены digest (Dependabot) |
| Модули Go | как в upstream `go.mod` | модули с известными уязвимостями подняты до исправленного релиза (`GO_MODULE_BUMPS` в [Dockerfile](Dockerfile)) |
| Пользователь | root | 65532:65532, работает с read-only корневой файловой системой |
| Оболочка, пакетный менеджер | busybox | нет |
| Точка входа | `CMD ["git-pages"]` (`/bin/git-pages`) | `ENTRYPOINT ["/usr/bin/git-pages"]`: передавайте только флаги (`-config …`) |
| Раскладка | `/app`, `/app/config.toml`, `/app/data` | та же (`/app/data` принадлежит 65532) |

`/app/config.toml` по умолчанию — это upstream `conf/config.docker.toml`: страницы на `:3000`, proxy на `:3001`,
метрики на `:3002`, данные и секреты в `/app/data`. Любую настройку можно задать и переменной окружения
(`git-pages -print-config-env-vars` выводит их список, напр. `PAGES_STORAGE_TYPE`).

Пути для записи при read-only корневой файловой системе: `/tmp` (туда клонируются репозитории, размер — больше
`limits.max-site-size`) и `/app/data` (если хранилище не S3).

`HEALTHCHECK` нет: `/.git-pages/health` отвечает только для опубликованного сайта, поэтому проверяйте listener
метрик (`GET :3002/metrics`) или TCP-порт.

## Теги

- `<version>-sec` (напр. `0.10.2-sec`), `<version>-sec-r<n>` — пересборка той же upstream-версии с изменениями здесь
  (см. [CHANGELOG.md](CHANGELOG.md)); закрепляйте вместе с digest;
- `latest` и `sha-<commit>` из `main`; `weekly-<date>` из еженедельной пересборки (текущие базовые образы).

## Использование (docker compose)

```yaml
services:
  git-pages:
    image: ghcr.io/extoor/git-pages-rebuild:0.10.2-sec@sha256:<digest>
    volumes:
      - ./config.toml:/app/config.toml:ro   # [[wildcard]] для вашего forge, см. upstream conf/config.example.toml
      - pages-data:/app/data                # принадлежит 65532:65532
    read_only: true
    tmpfs:
      - /tmp:size=256m,uid=65532,gid=65532,mode=0700
    cap_drop: [ALL]
    security_opt: [no-new-privileges:true]
    mem_limit: 512m
    pids_limit: 256
    ports:
      - 127.0.0.1:3000:3000                 # за reverse proxy, который завершает TLS
volumes:
  pages-data:
```

Минимальный `[[wildcard]]` для Forgejo на `git.example.org`, отдающий `<user>.pages.example.org`:

```toml
[[wildcard]]
domain = "pages.example.org"
clone-url = "https://git.example.org/<user>/<project>.git"
index-repo = "pages"
index-repo-branch = "pages"
authorization = "forgejo"
```

## Как собирается и проверяется

- `upstream.env` закрепляет релиз и его коммит; `fetch-upstream.sh` клонирует его в `./src`, проверяет коммит и
  останавливается, если изменились upstream Dockerfile, лицензия или docker-конфиг (копии в `upstream/`).
- `test.yml` (каждый pull request и push): сборка, trivy (любая HIGH / CRITICAL — провал), не root, без оболочки,
  `-version`, затем запуск read-only без capabilities: загрузка без авторизации отклоняется (401), архив,
  загруженный в тестовом insecure-режиме, отдаётся обратно байт в байт, неизвестный хост получает 404, метрики
  отвечают.
- `image.yml`: на `main` публикует образ с аттестацией происхождения и SBOM, создаёт git-тег нового релиза;
  еженедельная пересборка; pull request-ы Dependabot сливаются, когда зелёные (major-обновления остаются человеку).
- `scan.yml`: ежедневное сканирование trivy образа `latest` (вкладка Security, красный бейдж при новой CVE);
  `upstream.yml`: ежедневная проверка нового релиза git-pages (красный бейдж, дальше обновление вручную).

Новый upstream-релиз: прочитайте его заметки, задайте `GITPAGES_VERSION`, `GITPAGES_COMMIT` и `REVISION=1` в
`upstream.env`, проверьте `GO_MODULE_BUMPS` в Dockerfile (уберите то, что уже есть в upstream `go.mod`), запустите
`./fetch-upstream.sh`, добавьте запись в CHANGELOG, push.

## Лицензия

Файлы этого репозитория: MIT ([LICENSE](LICENSE)). Сам git-pages: 0BSD
([upstream/LICENSE.txt](upstream/LICENSE.txt)); она есть в образе в `/usr/share/doc/git-pages/`.
