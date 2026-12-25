"""Iron Nations look kit: the leaf atlas (broadleaf spray, pine bough, grass tuft, wild flowers),
painted leaf by leaf in code. Writes assets/look/tex/foliage.png (2x2 cells, 1024 px, alpha)."""
import numpy as np, os
from PIL import Image, ImageDraw, ImageFilter
from mk import hx
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'assets', 'look', 'tex')
S = 4; C = 512; M = C * S
r = np.random.default_rng(12)
def col(c, k=1.0): return tuple(int(np.clip(v * k, 0, 1) * 255) for v in c) + (255,)
def leaf(d, x, y, a, L, W, c, vein=True):
    t = np.linspace(0, 1, 9); w = W * np.sin(np.pi * t ** .8) ** .9
    dx, dy = np.cos(a), np.sin(a); nx, ny = -dy, dx
    up = [(x + dx * L * u + nx * v, y + dy * L * u + ny * v) for u, v in zip(t, w)]; dn = [(x + dx * L * u - nx * v, y + dy * L * u - ny * v) for u, v in zip(t, w)]
    d.polygon(up + dn[::-1], fill=col(c, .86)); d.polygon(up + [(x + dx * L * u, y + dy * L * u) for u in t[::-1]], fill=col(c, 1.12))
    if vein: d.line([(x, y), (x + dx * L * .9, y + dy * L * .9)], fill=col(c, .72), width=S)
def cell(bg): im = Image.new('RGBA', (M, M), bg + (0,)); return im, ImageDraw.Draw(im)
def mixc(a, b, t): return hx(a) * (1 - t) + hx(b) * t

def broad():
    im, d = cell((96, 110, 30)); n = 230
    for i in range(n):
        z = i / n; rad = M * .40 * np.sqrt(r.uniform(0, 1)) * (1.08 - .35 * z); th = r.uniform(0, 6.283)
        x, y = M / 2 + np.cos(th) * rad, M / 2 + np.sin(th) * rad; a = th + r.normal(0, .8)
        c = mixc('#5a6b1c', '#c3bd45', np.clip(z * .85 + r.normal(0, .12), 0, 1)); L = M * r.uniform(.085, .125)
        leaf(d, x - np.cos(a) * L / 2, y - np.sin(a) * L / 2, a, L, L * .30, c)
    return im
def pine():
    im, d = cell((40, 62, 30))
    # bough: stem from left-centre to right, needles both sides, sub-boughs
    def bough(x, y, a, L, w0, z):
        n = int(L / (S * 2.6)); 
        d.line([(x, y), (x + np.cos(a) * L, y + np.sin(a) * L)], fill=col(hx('#4a3a22')), width=int(S * 3))
        for i in range(n):
            u = i / n; px, py = x + np.cos(a) * L * u, y + np.sin(a) * L * u; nl = w0 * (1 - u * .75) * r.uniform(.75, 1.1)
            for s in (-1, 1):
                b = a + s * r.uniform(.55, .95); c = mixc('#27401d', '#7d9440', np.clip(z + u * .35 + r.normal(0, .12), 0, 1))
                d.line([(px, py), (px + np.cos(b) * nl, py + np.sin(b) * nl)], fill=col(c), width=int(S * 2.6))
    for z, (dy, L) in enumerate([(-.0, .5)] ): pass
    for u in np.linspace(.12, .80, 9):
        for s in (-1, 1): bough(M * u, M * .5, s * r.uniform(.62, .80), M * .36 * (1.05 - u * .75), M * .055, .15)
    bough(M * .04, M * .5, 0, M * .92, M * .075, .35)
    return im
def tuft():
    im, d = cell((110, 126, 48))
    for i in range(95):
        z = i / 95; x = M * (.5 + r.normal(0, .17)); H = M * r.uniform(.45, .93) * (1 - abs(x / M - .5) * .9); lean = (x / M - .5) * 1.3 + r.normal(0, .22); w = S * r.uniform(4, 7.5)
        c = mixc('#55681f', '#c9bd62', np.clip(z * .8 + r.normal(0, .15), 0, 1)); pts = []
        for t in np.linspace(0, 1, 9): pts.append((x + lean * H * t * t * .8, M - H * t, w * (1 - t) ** .7))
        d.polygon([(p[0] - p[2], p[1]) for p in pts] + [(p[0] + p[2], p[1]) for p in pts[::-1]], fill=col(c))
    return im
def flowers():
    """A flowering clump seen from above (the camera always looks down on it)."""
    im, d = cell((110, 126, 48))
    for i in range(170):
        a = r.uniform(0, 6.283); q = M * .5 * r.uniform(0, .62); x, y = M * .5 + np.cos(a) * q, M * .5 + np.sin(a) * q
        leaf(d, x, y, a + r.normal(0, .5), M * r.uniform(.09, .17), M * .014, mixc('#3f5418', '#8d9a3c', r.uniform(0, 1)), False)
    for i in range(30):
        a = r.uniform(0, 6.283); q = M * .5 * .80 * r.uniform(0, 1) ** .6; fx, y = M * .5 + np.cos(a) * q, M * .5 + np.sin(a) * q
        a, b = [('#f6f2e4', '#dedacb'), ('#f6f2e4', '#dedacb'), ('#a992de', '#8872c4'), ('#f4cf55', '#d9a93a')][r.integers(0, 4)]
        t0 = r.uniform(0, 1); R = M * r.uniform(.020, .030)
        for k in range(5):
            t = k * 1.257 + t0; d.ellipse([fx + np.cos(t) * R - R * .8, y + np.sin(t) * R - R * .8, fx + np.cos(t) * R + R * .8, y + np.sin(t) * R + R * .8], fill=col(hx(a if k % 2 else b)))
        q = R * .55; d.ellipse([fx - q, y - q, fx + q, y + q], fill=(208, 150, 46, 255))
    return im
at = Image.new('RGBA', (C * 2, C * 2))
for i, f in enumerate((broad, pine, tuft, flowers)):
    im = f(); a = np.asarray(im).astype(float)
    # bleed colour under the transparent edge so mip levels stay clean
    im2 = im.resize((C, C), Image.LANCZOS); al = np.asarray(im2)[..., 3]; base = np.asarray(im2.convert('RGBA')).astype(float).copy()
    w = al[..., None] / 255.0; acc = base[..., :3] * w; ww = w.copy(); fill = base[..., :3].copy()
    for s in (2, 4, 8, 16, 32):
        g = lambda z: np.asarray(Image.fromarray(np.clip(z, 0, 255).astype('uint8')).filter(ImageFilter.GaussianBlur(s))).astype(float)
        num = np.stack([g(acc[..., k]) for k in range(3)], -1); den = g(w[..., 0] * 255)[..., None] / 255; m = (w < .35) & (den > .02)
        fill = np.where(m & (np.abs(fill - base[..., :3]).sum(-1, keepdims=True) < 1e-6), num / np.maximum(den, 1e-3), fill)
    o = np.concatenate([np.clip(fill, 0, 255), al[..., None]], -1).astype('uint8'); at.paste(Image.fromarray(o), ((i % 2) * C, (i // 2) * C))
at.save(OUT + '/foliage.png'); print('foliage')
