"""Iron Nations look kit: smoke/dust sprites (2x2, 512 px) made from noise. Writes assets/look/tex/puff.png."""
import numpy as np, os
from PIL import Image
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'assets', 'look', 'tex')
N = 256; y, x = np.mgrid[0:N, 0:N] / (N - 1) * 2 - 1
o = np.zeros((2 * N, 2 * N, 4))
for s in range(4):
    r = np.random.default_rng(90 + s); d = np.zeros((N, N)); h = np.zeros((N, N))
    for i in range(26):
        q = r.uniform(.16, .40); a = r.uniform(0, 6.28); k = r.uniform(0, .56 - q * .3) ; cx, cy = np.cos(a) * k, np.sin(a) * k * .9
        rr = np.sqrt((x - cx) ** 2 + (y - cy) ** 2) / q; b = np.clip(1 - rr * rr, 0, 1); hh = np.sqrt(b) * q; m = hh + r.uniform(0, .2) * (b > 0) > h; h = np.where(m, hh + 0, h); d = 1 - (1 - d) * (1 - b * .55)
    gy, gx = np.gradient(h); l = np.clip(.62 + (-gx * .5 - gy * .9) * 22 + h * .5, 0, 1); f = np.clip(1 - (x * x + y * y) ** 1.5, 0, 1); a = np.clip(d * 1.05, 0, 1) * f
    from numpy.fft import fft2, ifft2, fftfreq
    kx = fftfreq(N); g = np.exp(-2 * (np.pi * 2.6) ** 2 * (kx[:, None] ** 2 + kx[None] ** 2)); l = ifft2(fft2(l) * g).real; a = ifft2(fft2(a) * g).real
    j, i = divmod(s, 2); c = np.stack([l, l, l, np.clip(a, 0, 1)], -1); c[0] = c[-1] = 0; c[:, 0] = c[:, -1] = 0; o[j * N:(j + 1) * N, i * N:(i + 1) * N] = c
Image.fromarray((np.clip(o, 0, 1) * 255).astype('uint8')).save(OUT + '/puff.png')
