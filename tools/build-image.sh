#!/bin/bash
# Сборка образа Mi Box S 2 из подготовленных частей.
#
#   bash build-image.sh <каталог rootfs> <boot.part> <head.bin> <выходной .img.gz>
#
# head.bin   - первые 4 МиБ образа (MBR + padding), в MBR уже прописан
#              размер раздела 2 = 4 ГиБ (lba 1056768, 8388608 секторов)
# boot.part  - образ FAT-раздела (535 822 336 Б)
set -e
R="${1:?каталог rootfs}"
BOOT="${2:?boot.part}"
HEAD="${3:?head.bin}"
OUT="${4:?выходной файл}"
UUID=be31fc77-fe5e-44f9-a2ca-59c6391c8b74
ROOT_SIZE_BLOCKS=${ROOT_SIZE_BLOCKS:-1048576}   # блоков по 4096: 1048576 = 4 ГиБ (LXQt), 768000 = 3 ГиБ (server)
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

echo "== 1. ext4 с тем же UUID и меткой ROOTFS =="
rm -f "$WORK/rootfs.img"
mke2fs -t ext4 -U "$UUID" -b 4096 -m 0 -L ROOTFS \
  -O has_journal,ext_attr,resize_inode,dir_index,orphan_file,filetype,extent,64bit,flex_bg,metadata_csum_seed,sparse_super,large_file,huge_file,dir_nlink,extra_isize,metadata_csum \
  -d "$R" "$WORK/rootfs.img" "$ROOT_SIZE_BLOCKS"
e2fsck -fn "$WORK/rootfs.img"

echo "== 2. сборка образа: head + boot + gap 1 МиБ + rootfs =="
cat "$HEAD" "$BOOT" "$WORK/gap.bin" "$WORK/rootfs.img" > "$WORK/out.img" 2>/dev/null || {
    # gap заранее нулевой
    :
}
rm -f "$WORK/out.img"
{ cat "$HEAD"; cat "$BOOT"; dd if=/dev/zero bs=1M count=1 status=none; cat "$WORK/rootfs.img"; } > "$WORK/out.img"
ls -la "$WORK/out.img"

echo "== 3. упаковка =="
gzip -9 -c "$WORK/out.img" > "$OUT"
ls -la "$OUT"
sha256sum "$OUT"
