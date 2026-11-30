"""Generate procedural particle textures into game/assets/textures. python3 art/textures/gen_textures.py"""
import os, zlib, struct
import numpy as np

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "game", "assets", "textures")
rng = np.random.default_rng(3)


def png(path, rgba):
    h, w, _ = rgba.shape
    raw = b"".join(b"\x00" + rgba[y].tobytes() for y in range(h))
    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    data = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    open(path, "wb").write(data)


def value_noise(n, octaves=5):
    out = np.zeros((n, n))
    amp = 1.0
    for o in range(octaves):
        cells = 4 * 2 ** o
        g = rng.random((cells + 1, cells + 1))
        g[-1, :] = g[0, :]; g[:, -1] = g[:, 0]
        xs = np.linspace(0, cells, n, endpoint=False)
        i = xs.astype(int); f = xs - i; f = f * f * (3 - 2 * f)
        a = g[i][:, i]; b = g[i][:, i + 1]; c = g[i + 1][:, i]; d = g[i + 1][:, i + 1]
        fx = f[None, :]; fy = f[:, None]
        out += amp * ((a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy)
        amp *= 0.5
    return out / out.max()


n = 128
y, x = np.mgrid[0:n, 0:n] / (n - 1) * 2 - 1
r = np.sqrt(x * x + y * y)
noise = value_noise(n)
alpha = np.clip(1 - r, 0, 1) ** 1.4 * (0.45 + 0.75 * noise)
alpha = np.clip(alpha * 1.3, 0, 1)
shade = 0.75 + 0.25 * noise
img = np.dstack([shade, shade, shade, alpha])
png(os.path.join(OUT, "smoke.png"), (img * 255).astype(np.uint8))
print("ok")
