"""Iron Nations look kit: tiling ground and building textures, painted by code.
No photos, no AI images: every pixel comes from the height fields below.
  python tools/look/textures.py            writes assets/look/tex/<name>_a.png (albedo) and _n.png
_n = normal xy + roughness (b) + cavity (a stored in albedo already)."""
import numpy as np, os, sys
from PIL import Image, ImageDraw
OUT = os.path.join(os.path.dirname(__file__), '..', '..', 'assets', 'look', 'tex')
N = 1024
rng = np.random.default_rng(7)

def fbm(beta=2.0, lo=1, hi=200, seed=0, n=N, stretch=(1, 1)):
    r = np.random.default_rng(seed)
    f = np.fft.fft2(r.normal(size=(n, n)))
    ky = np.fft.fftfreq(n)[:, None] * n * stretch[1]
    kx = np.fft.fftfreq(n)[None, :] * n * stretch[0]
    k = np.sqrt(kx * kx + ky * ky)
    a = np.where((k >= lo) & (k <= hi), 1.0 / np.maximum(k, 1) ** (beta / 2 + .5), 0)
    x = np.fft.ifft2(f * a).real
    x -= x.mean(); x /= x.std()
    return x

def blur(x, s):
    n = x.shape[0]
    k = np.fft.fftfreq(n)
    g = np.exp(-2 * (np.pi * s) ** 2 * (k[:, None] ** 2 + k[None, :] ** 2))
    if x.ndim == 3:
        return np.stack([blur(x[..., i], s) for i in range(x.shape[2])], -1)
    return np.fft.ifft2(np.fft.fft2(x) * g).real

def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)

def hexc(h):
    h = h.lstrip('#'); return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)])

def save(name, alb, h, rough, strength=6.0, cav=0.55):
    """h in pixels of height."""
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * .5
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * .5
    s = strength / 6.0
    nx, ny, nz = -dx * s, dy * s, np.ones_like(h)
    l = np.sqrt(nx * nx + ny * ny + 1)
    c = np.zeros_like(h)
    for r in (3, 10, 28):
        c += np.clip((blur(h, r) - h) / (r * .55), 0, 1)
    ao = 1 - cav * np.clip(c / 1.6, 0, 1)
    edge = np.clip((h - blur(h, 4)) / 3.0, 0, 1)
    a = np.clip(alb * ao[..., None] * (1 + .22 * edge[..., None]), 0, 1)
    Image.fromarray((a * 255).astype('uint8')).save(f'{OUT}/{name}_a.png')
    n = np.stack([nx / l * .5 + .5, ny / l * .5 + .5, np.clip(rough * np.ones_like(h), 0, 1)], -1)
    Image.fromarray((np.clip(n, 0, 1) * 255).astype('uint8')).save(f'{OUT}/{name}_n.png')
    print(name, a.mean((0, 1)).round(3))

yy, xx = np.mgrid[0:N, 0:N].astype(float)

def blocks(rows, wmin, wmax, joint, seed, jitter=0.0):
    """Coursed masonry: returns signed distance to the stone edge (px, >0 inside), stone id."""
    r = np.random.default_rng(seed)
    wob = fbm(2.2, 2, 40, seed + 5) * 2.2; wob2 = fbm(2.2, 2, 40, seed + 6) * 2.2
    X = (xx + wob) % N; Y = (yy + wob2) % N
    edges = np.linspace(0, N, rows + 1); edges[1:-1] += r.uniform(-jitter, jitter, rows - 1) * N / rows
    d = np.full((N, N), -9.0); sid = np.zeros((N, N), int); u = np.zeros((N, N)); v = np.zeros((N, N))
    k = 0
    for i in range(rows):
        y0, y1 = edges[i], edges[i + 1]
        xs = [0.0]
        while xs[-1] < N: xs.append(xs[-1] + r.uniform(wmin, wmax) * N)
        xs = np.array(xs) * N / xs[-1]
        off = r.uniform(0, N)
        inrow = (Y >= y0) & (Y < y1)
        XX = (X + off) % N
        for j in range(len(xs) - 1):
            m = inrow & (XX >= xs[j]) & (XX < xs[j + 1])
            cx, cy = (xs[j] + xs[j + 1]) / 2, (y0 + y1) / 2
            hw, hh = (xs[j + 1] - xs[j]) / 2 - joint, (y1 - y0) / 2 - joint
            rad = min(hw, hh) * .35
            qx = np.abs(XX - cx) - hw + rad; qy = np.abs(Y - cy) - hh + rad
            sd = -(np.sqrt(np.maximum(qx, 0) ** 2 + np.maximum(qy, 0) ** 2) + np.minimum(np.maximum(qx, qy), 0) - rad)
            d[m] = sd[m]; sid[m] = k; u[m] = ((XX - cx) / hw)[m]; v[m] = ((Y - cy) / hh)[m]; k += 1
    return d, sid, u, v, k

def pal(ids, n, cols, seed, amt=.06):
    r = np.random.default_rng(seed)
    c = np.array([hexc(x) for x in cols])
    t = c[r.integers(0, len(c), n)] * (1 + r.normal(0, amt, (n, 1)))
    return t[ids]

def stone():
    d, sid, u, v, n = blocks(9, .10, .22, 4.5, 3, .12)
    r = np.random.default_rng(1)
    prof = ss(0, 13, d) * 15
    tilt = r.normal(0, 2.2, (n, 2)); lift = r.uniform(-3, 4, n)
    det = fbm(1.8, 4, 256, 11)
    chip = fbm(2.0, 8, 90, 12)
    h = np.where(d > 0, prof + lift[sid] + u * tilt[sid, 0] + v * tilt[sid, 1] + det * 1.6 - np.maximum(chip - 1.0, 0) * 5, -3 + det)
    a = pal(sid, n, ['#c3b08d', '#b8a684', '#cdbb99', '#a99a80', '#bfae92', '#b39b76', '#d2c3a5'], 4)
    a = a * (1 + .055 * det[..., None] + .05 * fbm(2, 1, 8, 13)[..., None])
    mort = hexc('#9a8b70') * (1 + .08 * det[..., None])
    a = np.where((d > 2)[..., None], a, mort)
    moss = ss(1.0, 2.4, fbm(2.2, 2, 60, 14) + .5 * (d < 6))[..., None] * .45
    a = a * (1 - moss) + hexc('#7b8248') * moss
    save('stone', a, h, .86, 5.5, .34)

def roof():
    rows, cols = 10, 12
    H, W = N / rows, N / cols
    r = np.random.default_rng(5)
    h = np.full((N, N), -99.0); sid = np.zeros((N, N), int); U = np.zeros((N, N)); V = np.zeros((N, N))
    wob = fbm(2.2, 2, 30, 51) * 2.0
    for i in range(rows):
        ofs = (i % 2) * W / 2
        for dy in (-N, 0, N):
            y0 = i * H + dy            # top edge of the tile (hidden), tile hangs down 1.35 rows
            L = H * 1.42
            if y0 > N or y0 + L < 0: continue
            X = (xx + ofs) % N; c = (X // W).astype(int); fx = (X / W - c) * 2 - 1
            tid = i * cols + c
            jj = r.normal(0, 3.0, rows * cols)[tid]
            t = (yy + wob - y0 - jj) / L
            tip = 1 - .13 * np.abs(fx) ** 2.5
            m = (t >= 0) & (t < tip)
            body = 9 * np.sqrt(np.clip(1 - (fx * .96) ** 2, 0, 1)) + t * 15 + r.normal(0, 1.2, rows * cols)[tid]
            body -= 7 * ss(tip - .05, tip, t)
            up = m & (body > h)
            h[up] = body[up]; sid[up] = tid[up]; U[up] = fx[up]; V[up] = t[up]
    det = fbm(1.8, 4, 256, 52)
    a = pal(sid, rows * cols, ['#b5452a', '#a83d25', '#c25232', '#9b3a26', '#cc6340', '#b84a2c', '#8f3624'], 6, .07)
    a = a * (1 + .06 * det[..., None]) * (0.80 + .34 * V[..., None])
    a = a * (1 - .28 * np.abs(U[..., None]) ** 4)
    li = ss(1.5, 2.6, fbm(2.1, 3, 80, 53))[..., None] * .4
    a = a * (1 - li) + hexc('#b9a06a') * li
    save('roof', a, h + det * .8, .78, 6.0, .7)

def plaster():
    big = fbm(2.4, 1, 12, 61); det = fbm(1.6, 6, 300, 62); tro = fbm(2.0, 3, 60, 63, stretch=(1, 2.2))
    crack = ss(.05, 0, np.abs(fbm(2.6, 2, 40, 64)) ) * ss(.6, 1.6, fbm(2.2, 1, 6, 65))
    h = tro * 2.4 + det * .9 - crack * 5
    a = hexc('#e6d3ab') * (1 + .035 * big + .03 * det)[..., None]
    st = ss(.7, 2.0, fbm(2.2, 2, 30, 66, stretch=(3, .7)))[..., None] * .28
    a = a * (1 - st) + hexc('#b08e5c') * st
    a = a * (1 - .35 * crack[..., None])
    save('plaster', a, h, .92, 5.0, .4)

def wood():
    n = 7; W = N / n; r = np.random.default_rng(8)
    c = (xx // W).astype(int); f = (xx / W - c) * 2 - 1
    d = (1 - np.abs(f)) * W / 2
    off = r.uniform(0, N, n)[c].astype(int)
    g = fbm(1.7, 2, 300, 71, stretch=(1, 14)); g2 = fbm(2.0, 2, 120, 72, stretch=(1, 6))
    Y = ((yy + off) % N).astype(int)
    g = g[Y, xx.astype(int)]; g2 = g2[Y, xx.astype(int)]
    ends = np.abs(((yy - r.uniform(0, N, n)[c]) % N) - N / 2)
    h = ss(1, 9, d) * 9 + g * 1.5 + g2 * 1.6 - 9 * ss(4, 1, ends) + r.uniform(-2, 2, n)[c]
    a = pal(c, n, ['#8a5f38', '#7b5331', '#96693f', '#6f4b2d', '#84603d'], 9, .05)
    a = a * (1 + .13 * g + .08 * g2)[..., None]
    a = np.where((d < 3)[..., None], a * .45, a)
    save('wood', a, h, .8, 6.0, .6)

def voro(n, seed, jit=1.0):
    r = np.random.default_rng(seed)
    g = int(np.sqrt(n)); c = N / g
    gy, gx = np.mgrid[0:g, 0:g]
    px = (gx + .5 + r.uniform(-.42, .42, (g, g)) * jit + .5 * (gy % 2)) * c; py = (gy + .5 + r.uniform(-.42, .42, (g, g)) * jit) * c
    wx = xx + fbm(2.2, 2, 50, seed + 1) * 3; wy = yy + fbm(2.2, 2, 50, seed + 2) * 3
    d1 = np.full((N, N), 1e9); d2 = np.full((N, N), 1e9); i1 = np.zeros((N, N), int)
    for k in range(g * g):
        dx = np.abs(wx - px.flat[k]); dx = np.minimum(dx % N, N - dx % N)
        dy = np.abs(wy - py.flat[k]); dy = np.minimum(dy % N, N - dy % N)
        d = np.sqrt(dx * dx + dy * dy)
        m = d < d1
        d2 = np.where(m, d1, np.minimum(d2, d)); i1 = np.where(m, k, i1); d1 = np.where(m, d, d1)
    return d1, d2, i1, g * g

def cobble():
    d1, d2, i, n = voro(150, 21)
    e = (d2 - d1) * .5
    det = fbm(1.8, 4, 256, 22); r = np.random.default_rng(3)
    h = ss(1, 15, e) * 13 + r.uniform(-3, 3, n)[i] + det * 1.2
    a = pal(i, n, ['#a89a82', '#978a74', '#b7a98e', '#8c806c', '#a28f72'], 23, .06) * (1 + .05 * det[..., None])
    gap = ss(5, 2, e)[..., None]
    a = a * (1 - gap) + hexc('#6f6243') * gap
    save('cobble', a, h, .85, 5.0, .4)

def rock():
    # layered cracked cliff face
    big = fbm(2.6, 1, 10, 31); det = fbm(1.9, 4, 300, 32)
    d1, d2, i, n = voro(40, 33)
    r = np.random.default_rng(4); pl = r.normal(0, 1, (n, 2))
    h = big * 16 + (pl[i, 0] * (xx - N / 2) + pl[i, 1] * (yy - N / 2)) * 0 + r.uniform(-7, 7, n)[i] * ss(0, 9, (d2 - d1)) + det * 3
    ck = ss(5, 0, d2 - d1)
    h -= ck * 7
    a = hexc('#a2957f') * (1 + .07 * det + .10 * (r.normal(0, 1, n)[i]) * .7 + .05 * big)[..., None]
    a = a * (1 - .4 * ck[..., None])
    li = ss(1.1, 2.0, fbm(2.0, 3, 70, 35))[..., None] * .4
    a = a * (1 - li) + hexc('#c0b48f') * li
    save('rock', a, h, .9, 5.0, .55)

def dirt():
    big = fbm(2.3, 1, 14, 41); det = fbm(1.7, 5, 400, 42)
    h = big * 6 + det * 1.6
    a = hexc('#a9814f') * (1 + .07 * big + .075 * det)[..., None]
    r = np.random.default_rng(43)
    for k in range(900):
        s = r.uniform(2.0, 9.5) ** 1.0; cx, cy = r.uniform(0, N, 2)
        R = int(s * 1.6) + 2
        ys = np.arange(int(cy) - R, int(cy) + R + 1); xs = np.arange(int(cx) - R, int(cx) + R + 1)
        gx, gy = np.meshgrid(xs, ys); th = r.uniform(0, 3.14); asp = r.uniform(.6, 1)
        dx, dy = gx - cx, gy - cy
        q = np.sqrt((dx * np.cos(th) + dy * np.sin(th)) ** 2 + ((-dx * np.sin(th) + dy * np.cos(th)) / asp) ** 2) / s
        m = q < 1
        col = hexc(['#b79c74', '#8d7350', '#c6b08a', '#9a8260'][r.integers(4)])
        I = (gy % N)[m], (gx % N)[m]
        h[I] = np.maximum(h[I], h[I] * .3 + np.sqrt(1 - q[m] ** 2) * s * .9); a[I] = col * (.9 + .2 * np.sqrt(1 - q[m] ** 2))[:, None]
    save('dirt', a, h, .95, 5.0, .5)

def grass():
    """Thousands of painted blades, back to front."""
    S = 2; r = np.random.default_rng(77); M = N * S
    base = Image.new('RGB', (M, M), (62, 78, 26)); dr = ImageDraw.Draw(base)
    hm = Image.new('L', (M, M), 0); dh = ImageDraw.Draw(hm)
    patch = fbm(2.3, 1, 9, 78); warm = fbm(2.2, 1, 7, 79)
    cs = [hexc('#4f6a22'), hexc('#64812a'), hexc('#7a9432'), hexc('#93a63d'), hexc('#a8ad49')]
    n = 21000
    for k in range(n):
        x, y = r.uniform(0, M, 2); z = k / n
        ln = r.uniform(26, 62) * (S / 2) * 1.2; w = r.uniform(2.2, 4.4) * S / 2
        an = r.normal(-np.pi / 2, .95); cv = r.normal(0, .5)
        ix, iy = int(x / S) % N, int(y / S) % N
        t = np.clip(.12 + .55 * z + .13 * patch[iy, ix] + r.normal(0, .13), 0, .999) * 4
        c = cs[int(t)] * (1 - t % 1) + cs[min(int(t) + 1, 4)] * (t % 1)
        c = c * (1 + np.array([.06, .0, -.05]) * warm[iy, ix])
        if r.random() < .035: c = hexc('#c2b066') * r.uniform(.85, 1.05)
        p = []; a = an; px, py = x, y
        for s in range(5):
            p.append((px, py, a)); px += np.cos(a) * ln / 4; py += np.sin(a) * ln / 4; a += cv / 4
        L = [(q[0] + np.cos(q[2] + 1.57) * w * (1 - i / 4.2), q[1] + np.sin(q[2] + 1.57) * w * (1 - i / 4.2)) for i, q in enumerate(p)]
        R = [(q[0] - np.cos(q[2] + 1.57) * w * (1 - i / 4.2), q[1] - np.sin(q[2] + 1.57) * w * (1 - i / 4.2)) for i, q in enumerate(p)]
        poly = L + R[::-1]
        col = tuple(int(np.clip(v, 0, 1) * 255) for v in c); hv = int(60 + 190 * z)
        xsn = [0] + ([M] if x < 90 else []) + ([-M] if x > M - 90 else []); ysn = [0] + ([M] if y < 90 else []) + ([-M] if y > M - 90 else [])
        for ox in xsn:
            for oy in ysn:
                q = [(a_ + ox, b_ + oy) for a_, b_ in poly]
                dr.polygon(q, fill=col); dh.polygon(q, fill=hv)
    a = np.asarray(base.resize((N, N), Image.LANCZOS)).astype(float) / 255
    h = np.asarray(hm.resize((N, N), Image.LANCZOS)).astype(float) / 255 * 16
    save('grass', a, h, .93, 2.6, .5)

if __name__ == '__main__':
    fs = dict(stone=stone, roof=roof, plaster=plaster, wood=wood, cobble=cobble, rock=rock, dirt=dirt, grass=grass)
    for k in (sys.argv[1:] or fs): fs[k]()
