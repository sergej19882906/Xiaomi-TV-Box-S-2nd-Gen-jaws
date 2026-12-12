#!/usr/bin/env bash
#
# Установка mpv с аппаратным декодированием (V4L2 Request API) в rootfs образа.
#
#   $1 - каталог rootfs
#   $2 - путь к tarball mpv-hwaccel-aarch64.tar.gz
#
set -euo pipefail

ROOTFS="$1"
TARBALL="$2"
PREFIX=/opt/mpv-hwaccel

log() { printf '   %s\n' "$*"; }
die() { printf 'ОШИБКА: %s\n' "$*" >&2; exit 1; }

[ -d "$ROOTFS" ] || die "нет каталога rootfs: $ROOTFS"
[ -f "$TARBALL" ] || die "нет архива: $TARBALL"

log "распаковка $(basename "$TARBALL")"
tar -xzf "$TARBALL" -C "$ROOTFS"
[ -x "$ROOTFS$PREFIX/bin/mpv" ] || die "в архиве нет $PREFIX/bin/mpv"

log "обёртка /usr/local/bin/mpv"
mkdir -p "$ROOTFS/usr/local/bin"
cat > "$ROOTFS/usr/local/bin/mpv" <<'EOS'
#!/bin/sh
# mpv с аппаратным декодированием через V4L2 Request API (meson-vdec).
# Собран из FFmpeg 8.1.1 с патчем v4l2-request и mpv 0.41.0 (hwdec v4l2request).
exec /opt/mpv-hwaccel/bin/mpv "$@"
EOS
chmod 0755 "$ROOTFS/usr/local/bin/mpv"

log "конфиг /etc/mpv/mpv.conf"
mkdir -p "$ROOTFS/etc/mpv"
cat > "$ROOTFS/etc/mpv/mpv.conf" <<'EOS'
# Аппаратное декодирование видео через V4L2 Request API (драйвер meson-vdec).
# v4l2request-copy: декодирование в железе, кадр копируется в память -
# подходит для обычной сессии LXQt/X11.
# Для сессии на DRM без X11 можно указать hwdec=v4l2request и запускать
# mpv --gpu-context=drm: тогда кадр не копируется (нулевое копирование).
hwdec=v4l2request-copy
EOS

log "пункт меню"
mkdir -p "$ROOTFS/usr/share/applications"
cat > "$ROOTFS/usr/share/applications/mpv-hwaccel.desktop" <<'EOS'
[Desktop Entry]
Type=Application
Name=mpv (аппаратное декодирование)
Comment=mpv с аппаратным декодированием через V4L2 Request API (meson-vdec)
Exec=mpv %F
Icon=multimedia-player
Terminal=false
Categories=AudioVideo;Video;Player;
MimeType=video/mp4;video/x-matroska;video/webm;video/mpeg;video/x-msvideo;
EOS

log "готово: $PREFIX/bin/mpv, /usr/local/bin/mpv"
