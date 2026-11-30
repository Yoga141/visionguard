"""Membuat logo VisionGuard (PNG RGBA) hanya dengan pustaka standar Python.

Pemakaian (dari root repo):
    python tool/make_logo.py assets/branding/visionguard_logo.png 512 store/assets/icon_1024.png 1024

Desain sama dengan assets/branding/visionguard_logo.svg (kanvas 512).
"""
import math, struct, sys, zlib

def png(path, w, h, px):
    raw = b''.join(b'\x00' + bytes(px[y*w*4:(y+1)*w*4]) for y in range(h))
    def chunk(t, d):
        c = struct.pack('>I', len(d)) + t + d
        return c + struct.pack('>I', zlib.crc32(t + d) & 0xffffffff)
    data = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 6, 0, 0, 0)) \
        + chunk(b'IDAT', zlib.compress(raw, 9)) + chunk(b'IEND', b'')
    open(path, 'wb').write(data)

def render(size):
    s = size / 512.0
    cx = cy = 256 * s
    R, c = 174.85 * s, 89.85 * s          # lensa mata: 300 x 170 (desain 512)
    out = bytearray(size * size * 4)
    def cov(sd): return max(0.0, min(1.0, 0.5 - sd))
    def rrect(x, y, half, rad):
        qx, qy = abs(x - cx) - (half - rad), abs(y - cy) - (half - rad)
        return math.hypot(max(qx, 0), max(qy, 0)) + min(max(qx, qy), 0) - rad
    top, bot = (0x2A, 0xA8, 0x94), (0x13, 0x55, 0x4C)
    for y in range(size):
        t = y / (size - 1)
        bg = tuple(round(top[i] + (bot[i] - top[i]) * t) for i in range(3))
        for x in range(size):
            px, py = x + 0.5, y + 0.5
            a = cov(rrect(px, py, 256 * s, 112 * s))
            col = list(bg)
            lens = max(math.hypot(px-cx, py-(cy+c)) - R, math.hypot(px-cx, py-(cy-c)) - R)
            for color, sd in (
                ((0xFF, 0xFF, 0xFF), lens),
                ((0x1F, 0x7A, 0x6D), max(math.hypot(px-cx, py-cy) - 72*s, lens)),
                ((0x0B, 0x2E, 0x29), max(math.hypot(px-cx, py-cy) - 32*s, lens)),
                ((0xFF, 0xFF, 0xFF), math.hypot(px-(cx+24*s), py-(cy-24*s)) - 12*s),
            ):
                k = cov(sd)
                if k:
                    col = [col[i] * (1 - k) + color[i] * k for i in range(3)]
            o = (y * size + x) * 4
            out[o:o+4] = bytes([round(col[0]), round(col[1]), round(col[2]), round(a * 255)])
    return out

for path, size in zip(sys.argv[1::2], map(int, sys.argv[2::2])):
    png(path, size, size, render(size))
    print('ditulis', path, size)
