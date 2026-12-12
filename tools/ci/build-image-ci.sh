#!/usr/bin/env bash
#
# Сборка кастомного образа Armbian для Xiaomi Mi TV Box S 2nd Gen (MiTV-AFKR0 / jaws)
# в CI. Скрипт самодостаточен: базовый образ берётся из официального релиза ophub,
# ядро и DTB — из этого репозитория, десктопные пакеты — из deb.debian.org
# (версии зафиксированы в tools/ci/desktop-packages.txt).
#
#   VARIANT=server|lxqt bash tools/ci/build-image-ci.sh
#
# Переменные окружения:
#   VARIANT          server (по умолчанию) или lxqt
#   WORKDIR          рабочий каталог (по умолчанию $RUNNER_TEMP/mibox-build)
#   BASE_IMAGE_URL   готовый URL базового образа (по умолчанию - ищется самый свежий)
#   BASE_IMAGE_FILE  локальный файл базового образа .img (для локальных тестов)
#   KVER             версия ядра (по умолчанию 6.18.67-s905x4-ophub)
#   OUT_DIR          куда положить готовый .img.gz
#   SKIP_DESKTOP=1   не ставить десктопные пакеты (для варианта server)
#
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
VARIANT="${VARIANT:-server}"
KVER="${KVER:-6.18.67-s905x4-ophub}"
KERNEL_DIR="${KERNEL_DIR:-$REPO_ROOT/kernel}"
WORKDIR="${WORKDIR:-${RUNNER_TEMP:-/tmp}/mibox-build}"
OUT_DIR="${OUT_DIR:-$WORKDIR/out}"
ROOT_UUID="be31fc77-fe5e-44f9-a2ca-59c6391c8b74"
UPSTREAM_REPO="ophub/amlogic-s9xxx-armbian"
BASE_MODEL="x96-max-plus-ultra"

case "$VARIANT" in
  lxqt)   ROOT_SIZE_BLOCKS=1048576 ;;   # 4 ГиБ
  server) ROOT_SIZE_BLOCKS=768000 ;;    # 3 ГиБ
  *) echo "VARIANT должен быть server или lxqt" >&2; exit 1 ;;
esac

log()  { printf '\n\033[1;36m== %s\033[0m\n' "$*"; }
info() { printf '   %s\n' "$*"; }
die()  { printf '\033[1;31mОШИБКА: %s\033[0m\n' "$*" >&2; exit 1; }

command -v mke2fs >/dev/null || die "нет mke2fs (e2fsprogs)"
command -v mdir   >/dev/null || die "нет mdir (mtools)"
command -v debugfs >/dev/null || die "нет debugfs (e2fsprogs)"
command -v python3 >/dev/null || die "нет python3"

mkdir -p "$WORKDIR" "$OUT_DIR"
cd "$WORKDIR"

# ------------------------------------------------------------------ 1. база
log "1. Базовый образ Armbian ($BASE_MODEL)"

resolve_base_url() {
    local asset
    # 1) GitHub API (когда доступен токен) - надёжнее, чем разбор HTML
    if [ -n "${GITHUB_TOKEN:-}" ]; then
        asset=$(curl -fsSL --max-time 60 -H "Authorization: Bearer $GITHUB_TOKEN" \
                "https://api.github.com/repos/$UPSTREAM_REPO/releases?per_page=20" \
            | python3 -c '
import json, sys
model = sys.argv[1]
try:
    rels = json.load(sys.stdin)
except Exception:
    rels = []
for rel in rels:
    for asset in rel.get("assets", []):
        name = asset.get("name", "")
        if ("amlogic_" + model + "_trixie") in name and "_server_" in name and name.endswith(".img.gz"):
            print(asset.get("browser_download_url", ""))
            sys.exit(0)
' "$BASE_MODEL" 2>/dev/null || true)
        [ -n "$asset" ] && { echo "$asset"; return 0; }
    fi
    # 2) разбор страницы релизов (без токена)
    local tag
    tag=$(curl -fsSL --max-time 60 "https://github.com/$UPSTREAM_REPO/releases" \
          | grep -o 'releases/tag/Armbian_trixie_arm64_server_[0-9.]*' | head -1 | sed 's|releases/tag/||') || true
    [ -n "$tag" ] || return 1
    asset=$(curl -fsSL --max-time 60 "https://github.com/$UPSTREAM_REPO/releases/expanded_assets/$tag" \
          | tr '"' '\n' \
          | grep -E ".*releases/download/.*amlogic_${BASE_MODEL}_trixie.*_server_.*\\.img\\.gz$" \
          | head -1 | sed 's|.*releases/download/[^/]*/||') || true
    [ -n "$asset" ] || return 1
    echo "https://github.com/$UPSTREAM_REPO/releases/download/$tag/$asset"
}

# Закреплённый в репозитории базовый образ (tools/ci/base-image.txt)
PIN_FILE="$REPO_ROOT/tools/ci/base-image.txt"
PIN_URL=""; PIN_SHA=""
if [ -f "$PIN_FILE" ]; then
    PIN_URL="$(awk '/^url:/ {print $2; exit}' "$PIN_FILE")"
    PIN_SHA="$(awk '/^sha256:/ {print $2; exit}' "$PIN_FILE")"
fi

# download_base <url> [ожидаемая sha256]
download_base() {
    local url="$1" expect="${2:-}" got
    curl -fL --retry 5 --retry-delay 5 -o base.img.gz "$url" || return 1
    gzip -t base.img.gz || return 1
    if [ -n "$expect" ]; then
        got="$(sha256sum base.img.gz | cut -d' ' -f1)"
        if [ "$got" != "$expect" ]; then
            info "не совпала сумма базового образа: $got"
            return 1
        fi
        info "сумма базового образа совпала"
    fi
    gunzip -c base.img.gz > base.img
    rm -f base.img.gz
    return 0
}

if [ -n "${BASE_IMAGE_FILE:-}" ]; then
    info "используем локальный базовый образ: $BASE_IMAGE_FILE"
    cp -f "$BASE_IMAGE_FILE" base.img
elif [ -n "${BASE_IMAGE_URL:-}" ]; then
    info "базовый образ (задан вручную): $BASE_IMAGE_URL"
    download_base "$BASE_IMAGE_URL" || die "не удалось скачать базовый образ"
else
    if [ -n "$PIN_URL" ]; then
        info "базовый образ (закреплён в репозитории): $PIN_URL"
        download_base "$PIN_URL" "$PIN_SHA" || info "закреплённый образ недоступен, ищем самый свежий"
    fi
    if [ ! -f base.img ]; then
        BASE_URL="$(resolve_base_url || true)"
        [ -n "$BASE_URL" ] || die "не удалось найти базовый образ в релизах $UPSTREAM_REPO"
        info "базовый образ (из релизов $UPSTREAM_REPO): $BASE_URL"
        download_base "$BASE_URL" || die "не удалось скачать базовый образ"
    fi
fi
ls -lh base.img

# ------------------------------------------------------- 2. геометрия разделов
log "2. Геометрия разделов"
read -r P1_START P1_SECTORS P2_START P2_SECTORS <<<"$(python3 "$REPO_ROOT/tools/ci/mbr.py" parts base.img)"
info "boot: lba=$P1_START секторов=$P1_SECTORS; rootfs: lba=$P2_START секторов=$P2_SECTORS"
BOOT_OFFSET=$((P1_START * 512))
BOOT_PART="$WORKDIR/boot.part"
log "2a. Вырезаем boot-раздел (FAT, ${P1_SECTORS} секторов)"
dd if=base.img of="$BOOT_PART" bs=512 skip="$P1_START" count="$P1_SECTORS" status=none
ls -lh "$BOOT_PART"

# ------------------------------------------------------------- 3. распаковка ФС
log "3. Распаковка корневой ФС"
ROOTFS_DIR="$WORKDIR/rootfs"
rm -rf "$ROOTFS_DIR" rootfs.part
mkdir -p "$ROOTFS_DIR"
dd if=base.img of=rootfs.part bs=512 skip="$P2_START" count="$P2_SECTORS" status=none
debugfs -R "rdump / $ROOTFS_DIR" rootfs.part >/dev/null 2>&1 || true
[ -d "$ROOTFS_DIR/etc" ] || die "не распаковалась корневая ФС"
rm -f rootfs.part
info "распаковано: $(du -sh "$ROOTFS_DIR" | cut -f1)"

# ------------------------------------------------------------------ 4. ядро
log "4. Установка ядра $KVER"
MOD_TAR="$KERNEL_DIR/modules-$KVER.tar.gz"
[ -f "$MOD_TAR" ] || die "нет $MOD_TAR"
for f in vmlinuz initrd.img uInitrd System.map config; do
    [ -f "$KERNEL_DIR/$f-$KVER" ] || die "нет $KERNEL_DIR/$f-$KVER"
done

rm -rf "$WORKDIR/kboot"
mkdir -p "$WORKDIR/kboot" "$ROOTFS_DIR/lib/modules"
cp -a "$KERNEL_DIR"/vmlinuz-$KVER "$KERNEL_DIR"/initrd.img-$KVER \
      "$KERNEL_DIR"/uInitrd-$KVER "$KERNEL_DIR"/System.map-$KVER \
      "$KERNEL_DIR"/config-$KVER "$WORKDIR/kboot/"
tar -xzf "$MOD_TAR" -C "$ROOTFS_DIR/lib/modules/"

mkdir -p "$ROOTFS_DIR/boot"
cp -a "$WORKDIR/kboot/." "$ROOTFS_DIR/boot/"

# вычищаем ядро базового образа
for f in "$ROOTFS_DIR"/boot/vmlinuz-* "$ROOTFS_DIR"/boot/initrd.img-* "$ROOTFS_DIR"/boot/uInitrd-* \
         "$ROOTFS_DIR"/boot/config-* "$ROOTFS_DIR"/boot/System.map-*; do
    case "$(basename "$f")" in
        "vmlinuz-$KVER"|"initrd.img-$KVER"|"config-$KVER"|"System.map-$KVER") continue ;;
    esac
    rm -rf "$f"
done
for d in "$ROOTFS_DIR"/lib/modules/*; do
    [ "$(basename "$d")" = "$KVER" ] && continue
    rm -rf "$d"
done
ln -sf "vmlinuz-$KVER"      "$ROOTFS_DIR/boot/vmlinuz"
ln -sf "initrd.img-$KVER"   "$ROOTFS_DIR/boot/initrd.img"
ln -sf "config-$KVER"       "$ROOTFS_DIR/boot/config"
ln -sf "System.map-$KVER"   "$ROOTFS_DIR/boot/System.map"
ln -sf "Image"              "$ROOTFS_DIR/boot/Image" 2>/dev/null || true
ln -sf "boot/vmlinuz-$KVER"    "$ROOTFS_DIR/vmlinuz"
ln -sf "boot/initrd.img-$KVER" "$ROOTFS_DIR/initrd.img"
info "модули: $(du -sh "$ROOTFS_DIR/lib/modules/$KVER" | cut -f1)"

# --------------------------------------------------- 5. DTB и конфигурация boot
log "5. DTB и файлы загрузчика"
DTB_SRC="$WORKDIR/meson-sc2-mibox-s2.dtb"
base64 -d "$REPO_ROOT/dtb/meson-sc2-mibox-s2.dtb.b64" > "$DTB_SRC"

MTI="$BOOT_PART"
# удаляем старое ядро из FAT-раздела
mdel -i "$MTI" ::/zImage ::/uInitrd ::/vmlinuz ::/initrd.img ::/config ::/System.map 2>/dev/null || true
mdel -i "$MTI" "::/vmlinuz-*" "::/uInitrd-*" "::/initrd.img-*" "::/config-*" "::/System.map-*" 2>/dev/null || true
# новое ядро
mcopy -o -i "$MTI" "$WORKDIR/kboot/vmlinuz-$KVER"      ::/zImage
mcopy -o -i "$MTI" "$WORKDIR/kboot/uInitrd-$KVER"      ::/uInitrd
mcopy -o -i "$MTI" "$WORKDIR/kboot/vmlinuz-$KVER"      "::/vmlinuz-$KVER"
mcopy -o -i "$MTI" "$WORKDIR/kboot/uInitrd-$KVER"      "::/uInitrd-$KVER"
mcopy -o -i "$MTI" "$WORKDIR/kboot/initrd.img-$KVER"   "::/initrd.img-$KVER"
mcopy -o -i "$MTI" "$WORKDIR/kboot/config-$KVER"       "::/config-$KVER"
mcopy -o -i "$MTI" "$WORKDIR/kboot/System.map-$KVER"   "::/System.map-$KVER"
# DTB и описание коробки
mcopy -o -i "$MTI" "$DTB_SRC" ::/dtb/amlogic/meson-sc2-mibox-s2.dtb
mcopy -o -i "$MTI" "$REPO_ROOT/boot/uEnv.txt"            ::/uEnv.txt 2>/dev/null || \
mcopy -o -i "$MTI" "$REPO_ROOT/boot/boot.config"         ::/uEnv.txt
mcopy -o -i "$MTI" "$REPO_ROOT/boot/boot.config"         ::/boot.config
mcopy -o -i "$MTI" "$REPO_ROOT/boot/box-miboxs2.config"  ::/box-config/box-miboxs2.config
mdir -i "$MTI" ::/ | sed 's/^/   FAT: /'
for f in zImage uInitrd uEnv.txt boot.config box-config/box-miboxs2.config dtb/amlogic/meson-sc2-mibox-s2.dtb "vmlinuz-$KVER" "uInitrd-$KVER"; do
    mdir -i "$MTI" "::$f" >/dev/null 2>&1 || die "в boot-разделе нет $f"
done
info "boot-раздел: обязательные файлы на месте"

# ------------------------------------------------------------- 6. метаданные
log "6. Метаданные образа"
REL_FILE="$ROOTFS_DIR/etc/ophub-release"
[ -f "$REL_FILE" ] || die "нет $REL_FILE"
sed -i "s|^KERNEL_VERSION=.*|KERNEL_VERSION='${KVER%%-*}'|; s|^KERNEL_SIGNATURE=.*|KERNEL_SIGNATURE='${KVER#*-}'|" "$REL_FILE"
MODEL_DB="$ROOTFS_DIR/etc/model_database.conf"
if [ -f "$MODEL_DB" ] && ! grep -q 'Xiaomi-MiBox-S-2nd-Gen' "$MODEL_DB"; then
    grep 'Xiaomi-MiBox-S-2nd-Gen' "$REPO_ROOT/boot/model_database.conf" >> "$MODEL_DB"
    info "в таблицу моделей добавлена строка Xiaomi Mi Box S 2nd Gen"
fi
sed -i "s|^MODEL_ID=.*|MODEL_ID='602'|; s|^MODEL_NAME=.*|MODEL_NAME='Xiaomi-MiBox-S-2nd-Gen(MiTV-AFKR0)'|; \
        s|^FDTFILE=.*|FDTFILE='meson-sc2-mibox-s2.dtb'|" "$REL_FILE"
grep -E '^(KERNEL_VERSION|KERNEL_SIGNATURE|MODEL_ID|FDTFILE)=' "$REL_FILE" | sed 's/^/   /'

# ------------------------------------------ 7. пакеты: ИК/BT (обе) + десктоп (lxqt)
install_packages() {
    # $1 - файл манифеста относительно корня репозитория, $2 - подпись
    local manifest="$1" label="$2"
    local DEB_DIR="$WORKDIR/debs"
    rm -rf "$DEB_DIR"; mkdir -p "$DEB_DIR"
    grep -v '^#' "$REPO_ROOT/$manifest" | awk 'NF{print $1" "$2" "$3}' > "$WORKDIR/pkg.list"
    info "$label: пакетов: $(wc -l < "$WORKDIR/pkg.list")"
    ( cd "$DEB_DIR" && awk '{print $1}' "$WORKDIR/pkg.list" | \
        xargs -P 8 -n 1 curl -fsSL --retry 5 --retry-delay 3 -O ) || die "ошибка загрузки пакетов"
    ( cd "$DEB_DIR" && awk '{print $2"  "$3}' "$WORKDIR/pkg.list" | sha256sum -c --quiet ) || die "не совпали суммы пакетов"
    info "суммы пакетов проверены"

    mkdir -p "$ROOTFS_DIR/tmp/debs"
    cp -f "$DEB_DIR"/*.deb "$ROOTFS_DIR/tmp/debs/"
    log "7a. dpkg в chroot (qemu): $label"
    mount --bind /proc  "$ROOTFS_DIR/proc" 2>/dev/null || true
    mount --bind /sys  "$ROOTFS_DIR/sys"  2>/dev/null || true
    mount --bind /dev  "$ROOTFS_DIR/dev" 2>/dev/null || true
    set +e
    chroot "$ROOTFS_DIR" /bin/bash -c "dpkg -i --force-confnew /tmp/debs/*.deb >/tmp/dpkg.log 2>&1; dpkg --configure -a >>/tmp/dpkg.log 2>&1; ldconfig; depmod -a $KVER >>/tmp/dpkg.log 2>&1"
    set -e
    tail -5 "$ROOTFS_DIR/tmp/dpkg.log" 2>/dev/null | sed 's/^/   /' || true
    rm -rf "$ROOTFS_DIR/tmp/debs" "$ROOTFS_DIR/tmp/dpkg.log"
    umount "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys" "$ROOTFS_DIR/dev" 2>/dev/null || true
}

if [ "${SKIP_CHROOT:-0}" != "1" ]; then
    if [ "$VARIANT" = "lxqt" ]; then
        if [ "${SKIP_DESKTOP:-0}" != "1" ]; then
            log "7. Установка десктопных пакетов (LXQt, Kodi, bluez, ИК)"
            install_packages "tools/ci/desktop-packages.txt" "десктоп"
        else
            info "SKIP_DESKTOP=1 - десктопные пакеты пропущены"
        fi
    else
        log "7. Установка пакетов ИК/Bluetooth (bluez, bluez-tools, ir-keytable)"
        install_packages "tools/ci/hardware-packages.txt" "ИК/BT"
    fi
fi

# ------------------------------------------------------- 8. чистка dpkg-базы
log "8. Чистка dpkg-базы и метапакетов старого ядра"
if [ "${SKIP_CHROOT:-0}" = "1" ]; then
    info "SKIP_CHROOT=1 - chroot пропущен"
else
    set +e
    chroot "$ROOTFS_DIR" /bin/bash -c "dpkg --purge --force-depends linux-image-current-meson64 linux-dtb-current-meson64 linux-image-current linux-dtb-current >/tmp/purge.log 2>&1; depmod -a $KVER >>/tmp/purge.log 2>&1; dpkg --audit > /tmp/audit.log 2>&1"
    set -e
    if [ -s "$ROOTFS_DIR/tmp/audit.log" ]; then
        info "dpkg --audit:"
        sed 's/^/   /' "$ROOTFS_DIR/tmp/audit.log"
    else
        info "dpkg --audit: пусто (база чистая)"
    fi
    rm -f "$ROOTFS_DIR/tmp/purge.log" "$ROOTFS_DIR/tmp/audit.log"
fi

# --------------------------------------- 9. настройки железа (обе) и десктопа (lxqt)
log "9. Настройки железа: ИК-приёмник и Bluetooth (hardware-setup.sh)"
bash "$REPO_ROOT/tools/hardware-setup.sh" "$ROOTFS_DIR" | sed 's/^/   /'

if [ "$VARIANT" = "lxqt" ]; then
    log "9a. Настройка десктопа LXQt (desktop-setup.sh)"
    bash "$REPO_ROOT/tools/desktop-setup.sh" "$ROOTFS_DIR" | sed 's/^/   /'

    log "9b. mpv с аппаратным декодированием (V4L2 Request API)"
    MPV_TARBALL="${MPV_HWACCEL_TARBALL:-}"
    [ -n "$MPV_TARBALL" ] && [ -f "$MPV_TARBALL" ] || \
        die "не найден архив с mpv-hwaccel (MPV_HWACCEL_TARBALL=$MPV_TARBALL)"
    bash "$REPO_ROOT/tools/mpv-setup.sh" "$ROOTFS_DIR" "$MPV_TARBALL" | sed 's/^/   /'
    verify_mpv_hwaccel "$ROOTFS_DIR"
fi

# Проверка собранного mpv/ffmpeg прямо в chroot (через qemu-user-static)
verify_mpv_hwaccel() {
    local root="$1" out_mpv out_ff rc
    mount --bind /proc "$root/proc" 2>/dev/null || true
    mount --bind /sys  "$root/sys"  2>/dev/null || true
    mount --bind /dev  "$root/dev"  2>/dev/null || true
    set +e
    out_mpv=$(chroot "$root" /opt/mpv-hwaccel/bin/mpv --hwdec=help 2>&1)
    rc=$?
    out_ff=$(chroot "$root" /opt/mpv-hwaccel/bin/ffmpeg -hide_banner -hwaccels 2>&1)
    set -e
    umount "$root/proc" "$root/sys" "$root/dev" 2>/dev/null || true
    [ "$rc" -eq 0 ] || die "mpv --hwdec=help не отработал (rc=$rc): $out_mpv"
    echo "$out_mpv" | grep -q 'v4l2request' || die "в mpv нет hwdec v4l2request"
    echo "$out_ff" | grep -q 'v4l2request' || die "в ffmpeg нет hwaccel v4l2request"
    info "mpv --hwdec=help: v4l2request на месте"
    info "ffmpeg -hwaccels: v4l2request на месте"
}

# ------------------------------------------------------------- 10. сборка образа
log "10. Сборка образа"
ROOTFS_IMG="$WORKDIR/rootfs.img"
rm -f "$ROOTFS_IMG"
mke2fs -t ext4 -U "$ROOT_UUID" -b 4096 -m 0 -L ROOTFS \
    -O has_journal,ext_attr,resize_inode,dir_index,orphan_file,filetype,extent,64bit,flex_bg,metadata_csum_seed,sparse_super,large_file,huge_file,dir_nlink,extra_isize,metadata_csum \
    -d "$ROOTFS_DIR" "$ROOTFS_IMG" "$ROOT_SIZE_BLOCKS" >/dev/null
rm -rf "$ROOTFS_DIR"

HEAD_IMG="$WORKDIR/head.bin"
python3 "$REPO_ROOT/tools/ci/mbr.py" set-part2-size base.img "$HEAD_IMG" $((ROOT_SIZE_BLOCKS * 8))
rm -f base.img

GAP_BYTES=$((P2_START * 512 - 4 * 1024 * 1024 - P1_SECTORS * 512))
info "разрыв между разделами: $GAP_BYTES байт"
DATE_TAG="$(date +%Y.%m.%d)"
OUT_NAME="Armbian_26.11.0_amlogic_s905x4-mibox-s2_trixie_${KVER%%-*}_${VARIANT}_${DATE_TAG}.img.gz"
OUT_FILE="$OUT_DIR/$OUT_NAME"
rm -f "$OUT_FILE"
{ cat "$HEAD_IMG"; cat "$BOOT_PART"; dd if=/dev/zero bs="$GAP_BYTES" count=1 status=none; cat "$ROOTFS_IMG"; } | gzip -9 > "$OUT_FILE"
rm -f "$ROOTFS_IMG" "$BOOT_PART" "$HEAD_IMG"
ls -lh "$OUT_FILE"
sha256sum "$OUT_FILE" | tee "$OUT_DIR/$OUT_NAME.sha256"

# ------------------------------------------------------------------ 11. проверки
log "11. Проверки готового образа"
uncompressed="$WORKDIR/check.img"
gunzip -c "$OUT_FILE" > "$uncompressed"
python3 "$REPO_ROOT/tools/ci/mbr.py" info "$uncompressed" | sed 's/^/   /'
mdir -i "$uncompressed@@$BOOT_OFFSET" ::/ | sed 's/^/   FAT: /'
rm -f "$uncompressed"
echo "$OUT_NAME"
