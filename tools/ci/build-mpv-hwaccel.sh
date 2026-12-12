#!/usr/bin/env bash
#
# Сборка mpv + FFmpeg с аппаратным декодированием через V4L2 Request API
# (hwaccel v4l2request) для arm64.
#
# Запускается на arm64-раннере GitHub Actions. Сборка идёт в Docker-контейнере
# debian:trixie-slim: нативный arm64 без эмуляции, ровно та же дистрибуция,
# что и собираемый образ Armbian, - поэтому бинарники совместимы по ABI.
#
#   WORKDIR   рабочий каталог (по умолчанию $RUNNER_TEMP/mpv-hwaccel)
#   OUT_DIR   куда положить tarball (по умолчанию $WORKDIR/out)
#
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
if [ -n "$RUNNER_TEMP" ]; then
    WORKDIR="$RUNNER_TEMP/mpv-hwaccel"
else
    WORKDIR=/tmp/mpv-hwaccel
fi
OUT_DIR="$WORKDIR/out"
PREFIX=/opt/mpv-hwaccel
TARBALL_NAME=mpv-hwaccel-aarch64.tar.gz

log() { printf '\n\033[1;36m== %s\033[0m\n' "$*"; }
die() { printf '\033[1;31mОШИБКА: %s\033[0m\n' "$*" >&2; exit 1; }

command -v docker >/dev/null || die "нет docker"
docker info >/dev/null 2>&1 || die "docker не отвечает"

mkdir -p "$OUT_DIR"
if [ -n "$GITHUB_ENV" ]; then
    echo "MPV_OUT_DIR=$OUT_DIR" >> "$GITHUB_ENV"
fi

log "Сборка контейнера (debian:trixie-slim, arm64)"
docker build -t mibox-mpv-hwaccel:local \
    -f "$REPO_ROOT/tools/ci/mpv/Dockerfile" \
    "$REPO_ROOT/tools/ci/mpv"

log "Проверка: mpv --hwdec=help и ffmpeg -hwaccels"
docker run --rm mibox-mpv-hwaccel:local sh -c \
    "$PREFIX/bin/mpv --hwdec=help | grep -i v4l2request; $PREFIX/bin/ffmpeg -hide_banner -hwaccels | grep -i v4l2request" \
    || die "собранные mpv/ffmpeg не содержат v4l2request"

log "Экспорт архива"
rm -f "$OUT_DIR/$TARBALL_NAME"
docker run --rm -v "$OUT_DIR:/out" mibox-mpv-hwaccel:local sh -c \
    "cd / && tar czf /out/$TARBALL_NAME $PREFIX && cd /out && sha256sum $TARBALL_NAME > $TARBALL_NAME.sha256"

ls -lh "$OUT_DIR"
cat "$OUT_DIR/$TARBALL_NAME.sha256"
