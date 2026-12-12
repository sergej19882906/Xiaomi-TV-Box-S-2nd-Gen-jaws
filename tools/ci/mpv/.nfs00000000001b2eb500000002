#!/usr/bin/env bash
#
# Собирает самодостаточный каталог /opt/mpv-hwaccel: рядом с mpv/ffmpeg
# копируются нужные системные библиотеки, чтобы в образе Armbian ничего
# доустанавливать не пришлось.
#
#   PREFIX  префикс установки (по умолчанию /opt/mpv-hwaccel), передан в env
#
set -euo pipefail

: "$PREFIX"
LIBDIR="$PREFIX/lib"
mkdir -p "$LIBDIR"

# эти библиотеки берём из системы образа: ядро/Mesa, загрузчик Vulkan, libc
KEEP='^(ld-linux-aarch64\.so\.1|libc\.so\.6|libm\.so\.6|libdl\.so\.2|libpthread\.so\.0|librt\.so\.1|libresolv\.so\.2|libgcc_s\.so\.1|libstdc\+\+\.so\.6|libvulkan\.so\.1|libGL\.so\.1|libGLX\.so\.0|libEGL\.so\.1|libgbm\.so\.1|libglapi\.so\.0)$'

copied=0
queue="$PREFIX/bin/mpv"

while [ -n "$queue" ]; do
    cur=$(echo "$queue" | cut -d' ' -f1)
    queue=$(echo "$queue" | cut -d' ' -f2-)
    while read -r line; do
        lib=$(echo "$line" | sed -n 's/.*=> \(\/[^ ]*\).*/\1/p')
        if [ -z "$lib" ]; then
            lib=$(echo "$line" | sed -n 's/^[[:space:]]*\(\/[^ ]*\) (0x.*/\1/p')
        fi
        [ -n "$lib" ] || continue
        [ -e "$lib" ] || continue
        base=$(basename "$lib")
        if echo "$base" | grep -Eq "$KEEP"; then
            continue
        fi
        dest="$LIBDIR/$base"
        if [ ! -e "$dest" ]; then
            cp -L "$lib" "$dest"
            chmod 0755 "$dest"
            copied=$((copied + 1))
            queue="$queue $dest"
        fi
    done <<< "$(ldd "$cur" 2>/dev/null || true)"
done

echo "скопировано библиотек: $copied"
missing=$(ldd "$PREFIX/bin/mpv" | grep 'not found' || true)
if [ -n "$missing" ]; then
    echo "ВНИМАНИЕ: не найдены библиотеки:"
    echo "$missing"
else
    echo "неразрешённых зависимостей нет"
fi
