#!/usr/bin/env python3
"""Чтение и правка MBR образа Mi Box S 2 (jaws).

Команды:
  parts <образ>                 - P1_START P1_SECTORS P2_START P2_SECTORS
  info <образ>                  - человекочитаемая таблица разделов
  set-part2-size <src> <out> <N> - первые 4 МиБ src с размером раздела 2 = N секторов

Сигнатура диска (0x88d27280) и прочие поля MBR сохраняются как есть.
"""
import struct
import sys

MBR_SIZE = 512
PART_TABLE_OFF = 446


def read_mbr(path):
    with open(path, 'rb') as fh:
        return fh.read(MBR_SIZE)


def partitions(mbr):
    out = []
    for i in range(4):
        off = PART_TABLE_OFF + 16 * i
        entry = mbr[off:off + 16]
        start, size = struct.unpack('<II', entry[8:16])
        out.append({'n': i + 1, 'boot': entry[0], 'type': entry[4],
                    'start': start, 'sectors': size})
    return out


def cmd_parts(path):
    parts = partitions(read_mbr(path))
    p1, p2 = parts[0], parts[1]
    print(p1['start'], p1['sectors'], p2['start'], p2['sectors'])


def cmd_info(path):
    mbr = read_mbr(path)
    sig = struct.unpack('<I', mbr[440:444])[0]
    print(f'сигнатура диска: 0x{sig:08x}')
    for p in partitions(mbr):
        kind = {0x0c: 'FAT32 LBA', 0x83: 'Linux ext4'}.get(p['type'], f'0x{p["type"]:02x}')
        print(f"раздел {p['n']}: {kind:10} lba={p['start']:<10} секторов={p['sectors']:<10} "
              f"смещение={p['start'] * 512} размер={p['sectors'] * 512}")


def cmd_set_part2(src, out, sectors):
    head = bytearray(open(src, 'rb').read(4 * 1024 * 1024))
    off = PART_TABLE_OFF + 16  # запись раздела 2
    struct.pack_into('<I', head, off + 12, int(sectors))
    with open(out, 'wb') as fh:
        fh.write(head)
    print(f'раздел 2: {sectors} секторов ({int(sectors) * 512} байт) -> {out}')


def main():
    if len(sys.argv) < 3:
        print(__doc__)
        return 1
    cmd = sys.argv[1]
    if cmd == 'parts':
        cmd_parts(sys.argv[2])
    elif cmd == 'info':
        cmd_info(sys.argv[2])
    elif cmd == 'set-part2-size':
        cmd_set_part2(sys.argv[2], sys.argv[3], sys.argv[4])
    else:
        print(__doc__)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
