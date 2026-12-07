#!/usr/bin/env python3
"""
Точечная бинарная правка DTB (без dtc-раундтрипа).

Зачем: dtc-раундтрип (dtc -I dtb -O dts -> правка -> dtc -I dts -O dtb)
переписывает escape-последовательности и молча портит строковые свойства
(в нашем случае "audio-routing": NUL+"10" превращается в 0x08).

Здесь исходный DTB разбирается на токены, меняются ТОЛЬКО перечисленные
свойства, остальные байты пересобираются как есть.

Использование:
    python3 patch_dtb.py in.dtb out.dtb "/путь:имя:значение" ...
Значение вида "a\0b" -> байты a, NUL, b.
"""
import struct
import sys

FDT_BEGIN_NODE = 1
FDT_END_NODE = 2
FDT_PROP = 3
FDT_NOP = 4
FDT_END = 9
FDT_MAGIC = 0xD00DFEED


def align4(n):
    return (n + 3) & ~3


def parse(path):
    b = open(path, "rb").read()
    (magic, totalsize, off_struct, off_strings, off_rsv,
     ver, last, boot, size_strings, size_struct) = struct.unpack(">10I", b[:40])
    if magic != FDT_MAGIC:
        raise SystemExit("не DTB: %s" % path)
    return b, {"totalsize": totalsize, "off_struct": off_struct,
               "off_strings": off_strings, "off_rsv": off_rsv,
               "size_strings": size_strings, "size_struct": size_struct,
               "ver": ver, "last": last, "boot": boot}


def parse_struct(b, off, size):
    """Имена узлов читаем по NUL (как делает libfdt), длины - как в libfdt."""
    toks = []
    p = off
    end = off + size
    while p < end:
        (tok,) = struct.unpack(">I", b[p:p + 4])
        p += 4
        if tok == FDT_BEGIN_NODE:
            ln = struct.unpack(">I", b[p:p + 4])[0]
            p += 4
            nul = b.index(b"\x00", p)
            name = b[p:nul]
            raw = b[p:align4(nul + 1)]
            p = align4(nul + 1)
            toks.append(["BEGIN", name, raw, ln])
        elif tok == FDT_END_NODE:
            toks.append(["END"])
        elif tok == FDT_PROP:
            plen, noff = struct.unpack(">II", b[p:p + 8])
            p += 8
            data = b[p:p + plen]
            p = align4(p + plen)
            toks.append(["PROP", noff, data])
        elif tok == FDT_NOP:
            toks.append(["NOP"])
        elif tok == FDT_END:
            toks.append(["ENDSTRUCT"])
        else:
            raise SystemExit("неизвестный токен %d @ %d" % (tok, p - 4))
    return toks


def prop_name(b, off_strings, noff):
    start = off_strings + noff
    return b[start:b.index(b"\x00", start)].decode()


def path_of(stack):
    parts = [x for x in stack if x]
    return "/" + "/".join(parts) if parts else "/"


def build(toks):
    out = bytearray()
    for t in toks:
        if t[0] == "BEGIN":
            out += struct.pack(">II", FDT_BEGIN_NODE, t[3]) + t[2]
        elif t[0] == "PROP":
            data = t[2]
            out += struct.pack(">III", FDT_PROP, len(data), t[1]) + data
            out += b"\x00" * (align4(len(data)) - len(data))
        elif t[0] == "END":
            out += struct.pack(">II", FDT_END_NODE, 0)
        elif t[0] == "NOP":
            out += struct.pack(">II", FDT_NOP, 0)
        elif t[0] == "ENDSTRUCT":
            out += struct.pack(">II", FDT_END, 0)
    return bytes(out)


def main():
    if len(sys.argv) < 4:
        raise SystemExit(__doc__)
    src, dst = sys.argv[1], sys.argv[2]
    b, h = parse(src)
    toks = parse_struct(b, h["off_struct"], h["size_struct"])

    stack = []
    index = []
    for t in toks:
        if t[0] == "BEGIN":
            stack.append(t[1].decode())
            index.append(path_of(stack))
        elif t[0] == "END":
            if stack:
                stack.pop()
            index.append(None)
        else:
            index.append(path_of(stack))

    for spec in sys.argv[3:]:
        path, name, value = spec.split(":", 2)
        path = path.rstrip("/") or "/"
        newval = value.encode().decode("unicode_escape").encode("latin1")
        hit = False
        for i, t in enumerate(toks):
            if t[0] != "PROP" or index[i] != path:
                continue
            if prop_name(b, h["off_strings"], t[1]) != name:
                continue
            t[2] = newval
            hit = True
        if not hit:
            raise SystemExit("не найдено свойство %s:%s" % (path, name))

    rsv_block = b[h["off_rsv"]:h["off_struct"]]
    strings_block = b[h["off_strings"]:h["off_strings"] + h["size_strings"]]
    struct_block = build(toks)

    off_rsv = 40
    off_struct = off_rsv + len(rsv_block)
    off_strings = off_struct + len(struct_block)
    totalsize = off_strings + len(strings_block)

    hdr = struct.pack(">10I", FDT_MAGIC, totalsize, off_struct, off_strings,
                      off_rsv, h["ver"], h["last"], h["boot"],
                      len(strings_block), len(struct_block))
    out = hdr + rsv_block + struct_block + strings_block
    open(dst, "wb").write(out)
    print("OK %s -> %s: было %d байт, стало %d байт"
          % (src, dst, h["totalsize"], totalsize))


if __name__ == "__main__":
    main()
