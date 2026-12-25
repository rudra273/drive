"""Shared helpers for the offline world generator (runs in Blender's Python, numpy only)."""
import numpy as np, zlib, struct, os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
RAW = os.path.join(HERE, "raw")
WORLD = os.path.dirname(HERE)
SRC = os.path.join(os.path.dirname(WORLD), "assets_src", "ph")
os.makedirs(RAW, exist_ok=True)

def write_png(path, a):
    a = np.asarray(a)
    if a.dtype != np.uint8:
        a = (np.clip(a, 0, 1) * 255 + .5).astype(np.uint8)
    if a.ndim == 2: a = a[..., None]
    h, w, c = a.shape
    ct = {1: 0, 2: 4, 3: 2, 4: 6}[c]
    raw = np.zeros((h, w * c + 1), np.uint8); raw[:, 0] = 1
    f = a.reshape(h, -1).astype(np.int16); d = f.copy(); d[:, c:] -= f[:, :-c]
    raw[:, 1:] = (d & 255).astype(np.uint8)
    def ch(t, b): return struct.pack(">I", len(b)) + t + b + struct.pack(">I", zlib.crc32(t + b))
    open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + ch(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, ct, 0, 0, 0))
        + ch(b"IDAT", zlib.compress(raw.tobytes(), 6)) + ch(b"IEND", b""))

def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)

def gauss_closed(a, sigma_samples):
    """Periodic gaussian filter along axis 0."""
    n = a.shape[0]; f = np.fft.rfftfreq(n)
    g = np.exp(-2 * (np.pi * f * sigma_samples) ** 2)
    A = np.fft.rfft(a, axis=0)
    return np.fft.irfft(A * (g if a.ndim == 1 else g[:, None]), n, axis=0)

def blur2(a, s):
    """Gaussian blur of a 2D (or HxWxC) array, edge clamped."""
    r = max(1, int(s * 3)); k = np.exp(-.5 * (np.arange(-r, r + 1) / s) ** 2); k /= k.sum()
    pad = [(r, r), (0, 0)] + [(0, 0)] * (a.ndim - 2)
    b = np.pad(a, pad, mode="edge"); o = np.zeros_like(a, dtype=np.float32)
    for i, w in enumerate(k): o += w * b[i:i + a.shape[0]]
    pad = [(0, 0), (r, r)] + [(0, 0)] * (a.ndim - 2)
    b = np.pad(o, pad, mode="edge"); o2 = np.zeros_like(o)
    for i, w in enumerate(k): o2 += w * b[:, i:i + a.shape[1]]
    return o2

_perm = np.random.RandomState(7).permutation(4096)
def _h(ix, iz, seed):
    return _perm[(_perm[(ix + seed * 131) & 4095] + iz) & 4095]
def noise(x, z, seed=0):
    """2D gradient noise, about -1..1."""
    x = np.asarray(x, np.float64); z = np.asarray(z, np.float64)
    ix = np.floor(x).astype(np.int64); iz = np.floor(z).astype(np.int64)
    fx = x - ix; fz = z - iz
    u = fx ** 3 * (fx * (fx * 6 - 15) + 10); v = fz ** 3 * (fz * (fz * 6 - 15) + 10)
    def g(i, j):
        a = _h(ix + i, iz + j, seed) * (2 * np.pi / 4096)
        return np.cos(a) * (fx - i) + np.sin(a) * (fz - j)
    return ((g(0, 0) * (1 - u) + g(1, 0) * u) * (1 - v) + (g(0, 1) * (1 - u) + g(1, 1) * u) * v) * 1.5
def fbm(x, z, octs=5, seed=0, gain=.5, lac=2.03):
    s = 0; a = 1; t = 0
    for o in range(octs):
        s = s + a * noise(x, z, seed + o * 17); t += a; a *= gain; x = x * lac + 13.7; z = z * lac - 7.3
    return s / t
def ridged(x, z, octs=5, seed=0, gain=.5, lac=2.07):
    s = 0; a = 1; t = 0; w = 1
    for o in range(octs):
        n = (1 - np.abs(noise(x, z, seed + o * 19))) ** 2 * w
        s = s + a * n; t += a; a *= gain; w = np.clip(n * 1.6, 0, 1); x = x * lac + 5.1; z = z * lac + 9.2
    return s / t
