#!/bin/sh
# Fetches the upstream sources of upstream.env into ./src (git-ignored), checks the pinned commit and that upstream's
# docker files are still the ones this build replaces (upstream/).
# Usage: ./fetch-upstream.sh
set -eu
cd "$(dirname "$0")"
# shellcheck source=upstream.env
. ./upstream.env
case "$GITPAGES_VERSION" in *[!0-9.]* | '') echo "bad GITPAGES_VERSION '$GITPAGES_VERSION'" >&2; exit 1 ;; esac
case "$GITPAGES_COMMIT" in *[!0-9a-f]* | '') echo "bad GITPAGES_COMMIT '$GITPAGES_COMMIT'" >&2; exit 1 ;; esac
rm -rf src
git -c advice.detachedHead=false clone --quiet --depth 1 --branch "v$GITPAGES_VERSION" \
  https://codeberg.org/git-pages/git-pages.git src
got=$(git -C src rev-parse HEAD)
if [ "$got" != "$GITPAGES_COMMIT" ]; then
  echo "tag v$GITPAGES_VERSION is commit $got, expected $GITPAGES_COMMIT (upstream.env)" >&2
  exit 1
fi
rc=0
for f in Dockerfile LICENSE.txt conf/config.docker.toml; do
  if ! cmp -s "src/$f" "upstream/$(basename "$f")"; then
    echo "upstream $f of $GITPAGES_VERSION differs from upstream/$(basename "$f"): compare, port the change into" >&2
    echo "the Dockerfile / README, then copy it: cp src/$f upstream/" >&2
    diff -u "upstream/$(basename "$f")" "src/$f" >&2 || true
    rc=1
  fi
done
[ "$rc" = 0 ] || exit 1
echo "upstream git-pages $GITPAGES_VERSION ($GITPAGES_COMMIT) in ./src"
