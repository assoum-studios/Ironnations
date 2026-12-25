"""Iron Nations look kit: HUD frames (forged gold trim on dark hammered iron), painted by code.
Writes assets/look/ui/{panel,button,button_on,button_down,portrait,minimap,plate}.png as 9-patches."""
import numpy as np, os
from PIL import Image
from textures import fbm
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'assets', 'look', 'ui')
def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def frame(name, N=192, r=16, trim=7, inset=5, bg=((26, 31, 42), (13, 16, 24)), studs=True, inner=True, glow=None, alpha=.95, notch=0, lum=1.0):
    S = 3; M = N * S; y, x = np.mgrid[0:M, 0:M] / S; c = (N - 1 / S) / 2; hx_, hy = N / 2 - 1.5, N / 2 - 1.5
    def sd(ins, rad):
        qx, qy = np.abs(x - c) - (hx_ - ins) + rad, np.abs(y - c) - (hy - ins) + rad; d = np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - rad
        if notch: d = np.maximum(d, (np.abs(x - c) + np.abs(y - c)) - (hx_ + hy - 2 * ins * .75 - notch))
        return d
    d = sd(0, r); body = np.zeros((M, M, 3)); f = y / N
    for i in range(3): body[..., i] = (bg[0][i] * (1 - f) + bg[1][i] * f) / 255
    nz = fbm(1.8, 3, 160, 5, n=M); body *= (1 + .07 * nz)[..., None]; body *= lum
    din = -sd(inset + trim, max(r - inset - trim, 3)); body *= (.62 + .38 * ss(0, 16, din))[..., None]
    if glow is not None: body += np.array(glow)[None, None] * (np.exp(-np.clip(din, 0, 99) / 11) * .55 + .10)[..., None]
    # gold trim: rounded bar lit from the top left
    t = (-d - inset) / trim * 2 - 1; g = np.abs(t) < 1; nn = np.clip(t, -1, 1)
    gx = np.gradient(d, axis=1) * S; gy = np.gradient(d, axis=0) * S; L = np.hypot(gx, gy) + 1e-6; gx, gy = gx / L, gy / L
    nx, ny, nzz = -gx * nn, -gy * nn, np.sqrt(np.clip(1 - nn * nn, 0, 1)); lit = np.clip(nx * -.45 + ny * -.72 + nzz * .55, 0, 1); spec = np.clip(nx * -.35 + ny * -.62 + nzz * .70, 0, 1) ** 18
    along = .92 + .08 * np.sin(x * .09 + 1) * np.cos(y * .07) + .05 * nz
    gold = (np.array([.36, .22, .07])[None, None] + np.array([.62, .44, .18])[None, None] * lit[..., None] + np.array([.9, .8, .55])[None, None] * spec[..., None] * .8) * along[..., None]
    col = np.where(g[..., None], gold, body); outer = (-d < inset); col = np.where(outer[..., None], np.array([.030, .026, .024]), col)
    if inner: k = np.abs(-d - inset - trim - 5) < .8; col = np.where(k[..., None], col * .4 + np.array([.45, .32, .13]) * .6, col)
    sh = np.exp(-np.clip(-d - inset - trim, 0, 99) / 2.2) * (-d > inset + trim); col = col * (1 - .6 * sh)[..., None]
    if studs:
        q = inset + trim / 2 + 7
        for sx in (q, N - q):
            for sy in (q, N - q):
                e = np.abs(x - sx) + np.abs(y - sy); R = 9.0; m = e < R; hgt = 1 - e / R; l2 = np.where(np.abs(x - sx) > np.abs(y - sy), np.where(x < sx, .75, .35), np.where(y < sy, 1.0, .25)); cc = np.array([.42, .27, .09]) + np.array([.62, .46, .20]) * l2[..., None]; col = np.where(m[..., None], cc, col); col = np.where(((e >= R) & (e < R + 2))[..., None], np.array([.03, .025, .02]), col); rb = e < 3.6; col = np.where(rb[..., None], np.array([.55, .07, .05]) * (.6 + .7 * l2[..., None]), col)
    a = np.clip(.5 - d * 1.0, 0, 1) * np.where(-d > inset + trim, alpha, 1.0); im = np.concatenate([np.clip(col, 0, 1), a[..., None]], -1)
    Image.fromarray((im * 255).astype('uint8')).resize((N, N), Image.LANCZOS).save(f'{OUT}/{name}.png')
frame('panel', 192, 18, 7, 4)
frame('bar', 160, 16, 6, 3, studs=False)
frame('button', 128, 12, 5, 3, bg=((52, 60, 76), (22, 26, 36)), studs=False, inner=False)
frame('button_down', 128, 12, 5, 3, bg=((18, 21, 28), (34, 40, 52)), studs=False, inner=False)
frame('button_on', 128, 12, 5, 3, bg=((58, 62, 60), (34, 30, 24)), studs=False, inner=False, glow=(.80, .46, .10))
frame('button_off', 128, 12, 5, 3, bg=((34, 37, 44), (20, 22, 28)), studs=False, inner=False, lum=.8)
frame('portrait', 160, 14, 7, 3, bg=((58, 84, 130), (18, 24, 40)), studs=True, inner=False)
frame('minimap', 192, 14, 8, 4, studs=True, inner=False)
frame('alert', 160, 14, 6, 3, bg=((84, 22, 18), (40, 10, 10)), studs=False, inner=True)
