#!/usr/bin/env python3
"""Minimal FDT (device tree blob) reader - no external deps."""
import struct, sys

FDT_BEGIN_NODE, FDT_END_NODE, FDT_PROP, FDT_NOP, FDT_END = 1, 2, 3, 4, 9


def parse(path):
    with open(path, 'rb') as fh:
        data = fh.read()
    magic, total, off_struct, off_strings, off_rsv, ver, last, cpuid, size_str, size_struct = \
        struct.unpack('>10I', data[:40])
    if magic != 0xd00dfeed:
        raise ValueError(f'{path}: not a dtb (magic={magic:#x})')
    strings = data[off_strings:off_strings + size_str]
    s = off_struct
    end = off_struct + size_struct
    props = []   # (path, name, bytes)
    stack = []
    pathbuf = []
    while s < end:
        (tok,) = struct.unpack('>I', data[s:s + 4])
        s += 4
        if tok == FDT_BEGIN_NODE:
            nul = data.index(b'\0', s)
            name = data[s:nul].decode('utf-8', 'replace')
            s = (nul + 4) & ~3
            pathbuf.append(name)
        elif tok == FDT_END_NODE:
            pathbuf.pop()
        elif tok == FDT_PROP:
            plen, noff = struct.unpack('>II', data[s:s + 8])
            s += 8
            val = data[s:s + plen]
            s = (s + plen + 3) & ~3
            e = strings.index(b'\0', noff)
            pname = strings[noff:e].decode('utf-8', 'replace')
            full = '/' + '/'.join(p for p in pathbuf if p)
            props.append((full, pname, val))
        elif tok == FDT_NOP:
            continue
        elif tok == FDT_END:
            break
    return {'size': total, 'version': ver, 'props': props}


def s(v):
    if v and v[-1] == 0:
        v = v[:-1]
    return v.decode('utf-8', 'replace')


def show(path, keys=None, tree=False):
    d = parse(path)
    print(f'### {path}  (size={d["size"]} B, version={d["version"]}, props={len(d["props"])})')
    for p, n, v in d['props']:
        if keys and not any(k.lower() in p.lower() or k.lower() in n.lower() for k in keys):
            continue
        if n in ('compatible', 'model', 'status', 'device_type'):
            val = s(v)
        elif len(v) <= 32 and all(32 <= b < 127 or b == 0 for b in v):
            val = repr(s(v))
        elif n in ('reg', 'ranges', 'memory@0', 'size'):
            val = ' '.join(f'{x:#x}' for x in struct.unpack(f'>{len(v)//4}I', v))
        else:
            val = f'<{len(v)} bytes>'
        print(f'  {p:<52} {n:<16} = {val}')
    if tree:
        seen = set()
        for p, n, v in d['props']:
            for node in ('/'.join(p.split('/')[:i]) for i in range(1, len(p.split('/')) + 1)):
                if node and node not in seen:
                    seen.add(node)
                    print('   node:', node)


if __name__ == '__main__':
    keys = sys.argv[2:] if len(sys.argv) > 2 else None
    for f in sys.argv[1].split(','):
        show(f, keys)
