"""Iron Nations look kit: the Age of Crowns town. Castle, houses, workshops, walls and props.
Writes build/m_buildings.json and build/m_props.json. Front is +Z, origin on the ground."""
import json, sys
from mk import *
STONE, ROOF, PLAS, WOODL, COBB, ROCK, DIRT, GRASS, LEAF, PLAIN, GLOW = 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10
US = {STONE: 1 / 2.9, ROOF: 1 / 2.3, PLAS: 1 / 3.0, WOODL: 1 / 1.5, COBB: 1 / 2.4, ROCK: .42, DIRT: .3, GRASS: .3}
TIM, DTIM, IRON, GOLD = '#8a6a4c', '#6a4d36', '#6d7279', '#e0ad3e'
def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def gr(lo, y0, y1): return lambda V: lo + (1 - lo) * ss(y0, y1, V[:, 1])

class Bld(Mesh):
    def a(s, vf, col='#ffffff', layer=PLAIN, team=0, **k):
        k.setdefault('ang', 35); return s.add(vf, col, team, layer=layer, uvs=US.get(layer, 1), **k)
    # vertical wall with subdivisions (for occlusion) between two ground points
    def wall(s, p0, p1, y0, y1, layer=STONE, col='#ffffff', step=1.0, off=0.0, **k):
        p0, p1 = np.asarray(p0, float), np.asarray(p1, float); L = np.linalg.norm(p1 - p0); nx = max(1, int(round(L / step))); ny = max(1, int(round((y1 - y0) / step)))
        G = np.array([[(*(p0 + (p1 - p0) * i / nx), y0 + (y1 - y0) * j / ny) for i in range(nx + 1)] for j in range(ny + 1)]); V = G.reshape(-1, 3)[:, [0, 2, 1]]
        u = np.array([[i / nx * L + off, -(y0 + (y1 - y0) * j / ny)] for j in range(ny + 1) for i in range(nx + 1)]) * US.get(layer, 1)
        F = [(j * (nx + 1) + i, j * (nx + 1) + i + 1, (j + 1) * (nx + 1) + i + 1, (j + 1) * (nx + 1) + i) for j in range(ny) for i in range(nx)]
        s.a((V, F), col, layer, uv=u, **k); return s
    def block(s, cx, cz, w, d, y0, y1, layer=STONE, col='#ffffff', top=True, step=1.0, batter=0.0, **k):
        n0 = len(s.parts); x0, x1, z0, z1 = cx - w / 2, cx + w / 2, cz - d / 2, cz + d / 2; o = 0
        for a, b in (((x0, z1), (x1, z1)), ((x1, z1), (x1, z0)), ((x1, z0), (x0, z0)), ((x0, z0), (x0, z1))): s.wall(a, b, y0, y1, layer, col, step, o, **k); o += np.hypot(b[0] - a[0], b[1] - a[1])
        if top: s.a((np.array([(x0, y1, z1), (x1, y1, z1), (x1, y1, z0), (x0, y1, z0)]), [(0, 1, 2, 3)]), col, layer, **k)
        if batter:
            for p in s.parts[n0:]:
                V = p['V']; f = 1 + batter * (1 - np.clip((V[:, 1] - y0) / (y1 - y0), 0, 1)) ** 2; V[:, 0] = cx + (V[:, 0] - cx) * f; V[:, 2] = cz + (V[:, 2] - cz) * f
        return s
    def tower(s, x, z, r, y0, y1, n=14, layer=STONE, col='#ffffff', batter=.10, step=1.1, r1=None, **k):
        ny = max(1, int(round((y1 - y0) / step))); rs = []; U = []; r1 = r if r1 is None else r1; per = round(2 * np.pi * r * US[layer]) or 1
        for j in range(ny + 1):
            f = j / ny; rr = (r + (r1 - r) * f) * (1 + batter * (1 - f) ** 3); a = np.arange(n + 1) * 2 * np.pi / n
            rs.append(np.stack([np.sin(a) * rr + x, 0 * a + y0 + (y1 - y0) * f, np.cos(a) * rr + z], 1)); U += [(i / n * per, -(y0 + (y1 - y0) * f) * US[layer]) for i in range(n + 1)]
        V, F = loft(rs, False, False, closed=False); s.a((V, F), col, layer, uv=np.array(U), **{**dict(ang=50), **k}); return s
    def merlons(s, x, z, r, y, n=10, h=.42, w=None, t=.22, layer=STONE, col='#fff6e4'):
        w = w or 2 * np.pi * r / n * .56
        for i in range(n): a = i * 2 * np.pi / n + np.pi / n; s.a(bbox((x + np.sin(a) * (r - t / 2), y + h / 2, z + np.cos(a) * (r - t / 2)), (w, h, t), .04, ry(a)), col, layer)
    def crenels(s, cx, cz, w, d, y, h=.40, sp=.62, t=.24, sides='FBLR', col='#fff6e4'):
        for sd, L, R, ox, oz in (('F', w, ry(0), 0, d / 2 - t / 2), ('B', w, ry(np.pi), 0, -d / 2 + t / 2), ('L', d, ry(np.pi / 2), -w / 2 + t / 2, 0), ('R', d, ry(-np.pi / 2), w / 2 - t / 2, 0)):
            if sd not in sides: continue
            n = max(2, int(round(L / sp))); 
            for i in range(n): u = -L / 2 + (i + .5) * L / n; p = R @ V3(u, 0, 0); s.a(bbox((cx + ox + p[0], y + h / 2, cz + oz + p[2]), (L / n * .56, h, t), .04, R), col, STONE)
    def corbel(s, x, z, r, y, n=14, out=.16, h=.34):
        s.a(lathe([(r * .99, y - h), (r + out, y), (r + out, y + .22), (r + out - .06, y + .22)], n, (x, 0, z), cap0=False, cap1=False), '#efe3cb', STONE, ang=30); s.a(lathe([(.02, y + .10), (r + out - .05, y + .10)][::-1], n, (x, 0, z), cap0=False, cap1=False), '#cfc3ab', COBB)
    def cone(s, x, z, r, y, h, n=16, team=1, flare=1.10, fin=True):
        pr = [(r * flare, y - .10), (r * .93, y + .12), (r * .66, y + h * .34), (r * .34, y + h * .67), (.03, y + h)]; rs = []; U = []; sl = 0; per = round(2 * np.pi * r * US[ROOF]) or 1
        for j, (q, yy) in enumerate(pr):
            if j: sl += np.hypot(q - pr[j - 1][0], yy - pr[j - 1][1])
            a = np.arange(n + 1) * 2 * np.pi / n; rs.append(np.stack([np.sin(a) * q + x, 0 * a + yy, np.cos(a) * q + z], 1)); U += [(i / n * per, -sl * US[ROOF]) for i in range(n + 1)]
        V, F = loft(rs, False, False, closed=False); s.a((V, F), '#ffffff', ROOF, team, uv=np.array(U), ang=60); s.a((np.array([p + [0, .0, 0] for p in rs[0][:-1]]), [tuple(range(n))[::-1]]), DTIM, WOODL)
        if fin: s.a(lathe([(.05, y + h - .12), (.09, y + h), (.03, y + h + .10), (.06, y + h + .20), (0, y + h + .42)], 6, (x, 0, z)), GOLD, metal=.8, rough=.35)
    def flag(s, x, z, y, h=1.5, L=1.0, w=.55):
        s.a(tube([(x, y, z), (x, y + h, z)], .028, 5), TIM, WOODL); G = np.array([[(x + .02 + L * u, y + h - .05 - w * v * (1 - .55 * u) - .08 * u, z) for u in (0, .33, .66, 1)] for v in (1, .5, 0)])
        s.a(sheet(G, .012, (0, 0, 1)), '#ffffff', PLAIN, 1, wind=lambda V: np.clip((V[:, 0] - x) / L, 0, 1), ang=80); s.a(ball((x, y + h + .03, z), .05, 6, 4), GOLD, metal=.8, rough=.35)
    def banner(s, x, z, y, w=.62, h=1.7, R=None, sym='crown'):
        """Long wall banner hanging from y, facing +Z (turned by R)."""
        R = np.eye(3) if R is None else R; T = lambda P: np.asarray(P, float) @ R.T + [x, y, z]
        G = np.array([[(-w / 2 + w * u, -h * v - (.22 * (1 - abs(u * 2 - 1)) if v == 1 else 0), .05 + .015 * np.sin(v * 5)) for u in (0, .25, .5, .75, 1)] for v in (1, .75, .5, .25, 0)])
        V, F = sheet(G, .015, (0, 0, -1)); s.a((T(V), F), '#ffffff', PLAIN, 1, wind=lambda P: .35 * np.clip((y - P[:, 1]) / h, 0, 1), ang=80)
        for sx in (-1, 1): s.a((T(box((sx * (w / 2 - .035), -h / 2, .066), (.05, h, .012))[0]), box((0, 0, 0), (1, 1, 1))[1]), GOLD, metal=.7, rough=.4, wind=lambda P: .35 * np.clip((y - P[:, 1]) / h, 0, 1))
        V, F = box((0, .02, .05), (w * 1.18, .07, .07)); s.a((T(V), F), DTIM, WOODL)
        k = w * .30; c = -h * .45     # crown
        V, F = poly([(-k, c - k * .5, .07), (k, c - k * .5, .07), (k * 1.15, c + k * .55, .07), (k * .5, c + .0, .07), (0, c + k * .8, .07), (-k * .5, c + .0, .07), (-k * 1.15, c + k * .55, .07)], (0, 0, 1), .02)
        F = [(0, 1, 2, 3), (0, 3, 4, 5), (0, 5, 6)]; s.a((T(V), F), GOLD, metal=.7, rough=.4, wind=lambda P: .35 * np.clip((y - P[:, 1]) / h, 0, 1))
    def window(s, x, y, z, w=.5, h=.75, R=None, lit=True, shut=True, arch=False):
        R = np.eye(3) if R is None else R; T = lambda vf: (vf[0] @ R.T + [x, y, z], vf[1])
        s.a(T(box((0, 0, .02), (w, h, .04))), '#ffc061' if lit else '#2a2622', GLOW if lit else PLAIN); fr = TIM
        for sx in (-1, 1): s.a(T(box((sx * w / 2, 0, .05), (.07, h + .1, .10))), fr, WOODL)
        for sy in (-1, 1): s.a(T(box((0, sy * h / 2, .06), (w + .2, .08, .13))), fr, WOODL)
        s.a(T(box((0, 0, .045), (.045, h, .05))), fr, WOODL); s.a(T(box((0, .04, .045), (w, .045, .05))), fr, WOODL)
        if shut:
            for sx in (-1, 1): s.a(T(box((sx * (w * .5 + w * .28), 0, .045), (w * .48, h, .05))), '#ffffff', PLAIN, .85, grad=lambda V: .78)
    def slit(s, x, y, z, R=None):
        R = np.eye(3) if R is None else R; V, F = box((0, 0, 0), (.14, .7, .05)); s.a((V @ R.T + [x, y, z], F), '#1d1a18'); 
        for sy in (-1, 1): V, F = bbox((0, sy * .40, .02), (.34, .12, .08), .02); s.a((V @ R.T + [x, y, z], F), '#efe3cb', STONE)
    def door(s, x, z, w=.9, h=1.7, R=None, y=0):
        R = np.eye(3) if R is None else R; T = lambda vf: (vf[0] @ R.T + [x, y, z], vf[1]); n = 7
        ar = [(np.cos(a) * w / 2, h - w / 2 + np.sin(a) * w / 2, .05) for a in np.linspace(0, np.pi, n)]; P = [(-w / 2, 0, .05), (w / 2, 0, .05)] + ar
        s.a(T(poly(P, (0, 0, 1), .06)), '#b98a5e', WOODL)
        o = [(np.cos(a) * (w / 2 + .09), h - w / 2 + np.sin(a) * (w / 2 + .09), .05) for a in np.linspace(0, np.pi, n)]; path = [(w / 2 + .09, 0, .05)] + o + [(-w / 2 - .09, 0, .05)]
        s.a(T(tube(path, (.09, .10), 5, up=(0, 0, 1))), '#d8cbb2', STONE, ang=30)
        for yy in (.4, h - w * .55): s.a(T(box((0, yy, .09), (w * .9, .07, .03))), IRON, metal=.7, rough=.45)
    def gable(s, cx, cz, w, d, y, h, ov=.32, along='z', team=1, wallL=PLAS, th=.13, sag=.05):
        """Tiled gable roof; ridge runs along z (or x)."""
        n0 = len(s.parts); hw = w / 2 + ov; sl = np.hypot(hw, h * (hw / (w / 2))); hh = h * hw / (w / 2); y0 = y - (hh - h); nz = max(2, int(round((d + 2 * ov) / 1.0))); nx = 3
        for sx in (1, -1):
            G = []; U = []
            for j in range(nx + 1):
                f = j / nx
                for i in range(nz + 1): zz = -d / 2 - ov + (d + 2 * ov) * i / nz; sgy = sag * np.cos((i / nz * 2 - 1) * np.pi / 2) * (1 - f) + .05 * np.sin(f * np.pi); G.append((sx * hw * f, y0 + hh * (1 - f) - sgy, zz)); U.append((zz * US[ROOF] * sx, f * sl * US[ROOF]))
            G = np.array(G); k = nz + 1; F = [(j * k + i, (j + 1) * k + i, (j + 1) * k + i + 1, j * k + i + 1)[::1 if sx < 0 else -1] for j in range(nx) for i in range(nz)]
            if sx > 0: F = [f for f in F]
            s.a((G, F), '#ffffff', ROOF, team, uv=np.array(U), ang=60); s.a((G - [0, th, 0], [f[::-1] for f in F]), DTIM, WOODL)
            e = [G[nx * k + i] for i in range(k)]; s.a(tube([p - [sx * -.0, th * .5, 0] for p in e], (.07, .07), 4), TIM, WOODL)
            for zz in (0, nz): s.a(tube([G[j * k + zz] - [0, th * .45, 0] for j in range(nx + 1)], (.09, .06), 4, up=(0, 0, 1)), TIM, WOODL)
        rid = [(0, y0 + hh + .03 - sag * np.cos((i / nz * 2 - 1) * np.pi / 2), -d / 2 - ov + (d + 2 * ov) * i / nz) for i in range(nz + 1)]; s.a(tube(rid, .11, 6), '#ffffff', ROOF, team, grad=lambda V: .85)
        for sz in (1, -1):
            z = sz * d / 2; P = [(-w / 2, y, z), (w / 2, y, z), (0, y + h, z)]; P = P if sz > 0 else [P[1], P[0], P[2]]; s.a((np.array(P), [(0, 1, 2)]), '#ffffff', wallL)
            if wallL == PLAS:
                s.a(box((0, y + h * .48, z + sz * .03), (.14, h * .95, .10)), TIM, WOODL); s.a(box((0, y + .06, z + sz * .03), (w, .16, .10)), TIM, WOODL)
                for q in (-1, 1): a = np.arctan2(h * .55, w * .25); s.a(box((q * w * .13, y + h * .33, z + sz * .03), (.10, np.hypot(h * .55, w * .25), .08), rz(q * (np.pi / 2 - a))), TIM, WOODL)
        if along == 'x': s.xf(ry(np.pi / 2), start=n0)
        s.xf(None, (cx, 0, cz), start=n0); return s
    def chimney(s, x, z, y0, y1, w=.5): s.block(x, z, w, w, y0, y1, STONE, step=.8); s.a(bbox((x, y1 + .05, z), (w + .16, .16, w + .16), .03), '#cfc3ab', STONE); s.a(tube([(x, y1 + .1, z), (x, y1 + .34, z)], .12, 7), '#b5593a')
    def house(s, cx, cz, w, d, fl=1, gh=2.0, uh=1.7, rh=1.7, along='z', R=0, door=True, chim=True, team=1, seed=0, jet=.16, lit=True):
        """Stone ground floor, timber-framed plaster above, tiled roof."""
        n0 = len(s.parts); s.block(0, 0, w, d, -.4, gh, STONE, top=False, batter=.02); y = gh; W, Dp = w, d
        for f in range(fl):
            W, Dp = w + 2 * jet, d + 2 * jet; s.a(bbox((0, y + .02, 0), (W + .10, .18, Dp + .10), .03), TIM, WOODL); s.block(0, 0, W, Dp, y + .08, y + uh, PLAS, top=False)
            for sz, L, R_, o in ((1, W, 0, Dp / 2), (1, W, np.pi, Dp / 2), (1, Dp, np.pi / 2, W / 2), (1, Dp, -np.pi / 2, W / 2)):
                M = ry(R_); n = max(2, int(round(L / 1.15)))
                for i in range(n + 1): u = -L / 2 + L * i / n; p = M @ V3(np.clip(u, -L / 2 + .07, L / 2 - .07), y + uh / 2 + .04, o + .015); s.a(box(p, (.14, uh, .10), M), TIM, WOODL)
                p = M @ V3(0, y + uh - .05, o + .02); s.a(box(p, (L, .15, .10), M), TIM, WOODL)
                for i in range(n):
                    u = -L / 2 + L * (i + .5) / n
                    if (i + int(R_ * 3) + seed) % 2 == 0: q = M @ V3(u, y + uh * .54, o); s.window(*q, .42, .62, M, lit=lit and (i + seed) % 3 != 1, shut=False)
                    else: ln = np.hypot(L / n, uh * .9); a = np.arctan2(uh * .9, L / n); q = M @ V3(u, y + uh / 2, o + .01); s.a(box(q, (.10, ln * .92, .08), M @ rz((np.pi / 2 - a) * (1 if i % 4 < 2 else -1))), TIM, WOODL)
            y += uh
        if door: s.door(w * .0 if fl else w * .12, d / 2, .8, 1.6)
        for sx in (-1, 1): s.window(sx * (w / 2), gh * .56, 0, .45, .6, ry(sx * np.pi / 2), lit=lit, shut=True)
        s.gable(0, 0, W, Dp, y, rh, along='z', team=team)
        if chim: s.chimney(-w * .28, -d * .22, y, y + rh + .55)
        s.xf(ry(R + (np.pi / 2 if along == 'x' else 0)), (cx, 0, cz), start=n0); return s
    # small things
    def barrel(s, x, z, y=0, sc=1.0): s.a(lathe([(.20, 0), (.27, .16), (.29, .33), (.27, .50), (.20, .66)], 9, (x, y, z)), '#a5794d', WOODL, ang=40); [s.a(lathe([(r, a), (r, a + .06)], 9, (x, y, z), cap0=False, cap1=False), IRON, metal=.7, rough=.45) for r, a in ((.265, .10), (.285, .30), (.265, .50))]
    def crate(s, x, z, y=0, w=.62, a=0.): s.a(bbox((x, y + w / 2, z), (w, w, w), .03, ry(a)), '#b98a5a', WOODL); [s.a(box(ry(a) @ V3(0, q * w * .42, 0) + [x, y + w / 2, z], (w * 1.05, .09, w * 1.05), ry(a)), DTIM, WOODL) for q in (-1, 1)]
    def sack(s, x, z, y=0, c='#cdb88f'): s.a(ball((x, y + .22, z), (.27, .25, .22), 8, 5), c, ang=80); s.a(ball((x, y + .47, z), (.09, .07, .08), 6, 3), c, ang=80)
    def logs(s, x, z, L=2.4, n=3, a=0.0):
        n0 = len(s.parts)
        for row in range(n):
            for i in range(n - row): zz = (i - (n - row - 1) / 2) * .40; y = .20 + row * .35; s.a(tube([(-L / 2, y, zz), (L / 2, y, zz)], .20, 7, cap=False), '#8d6b4c', WOODL, ang=60); [s.a((lathe([(.20, 0)], 7)[0] @ (rz(-q * np.pi / 2)).T + [q * L / 2, y, zz], [tuple(range(7))]), '#d9b581') for q in (1, -1)]
        s.xf(ry(a), (x, 0, z), start=n0)
    def fence(s, p0, p1, h=.85):
        p0, p1 = V3(p0[0], 0, p0[1]), V3(p1[0], 0, p1[1]); L = np.linalg.norm(p1 - p0); n = max(1, int(round(L / 1.1))); a = np.arctan2(-(p1 - p0)[2], (p1 - p0)[0])
        for i in range(n + 1): p = p0 + (p1 - p0) * i / n; s.a(box((p[0], h / 2, p[2]), (.13, h + .1, .13), None, (.8, .8)), TIM, WOODL)
        for y in (.38, .72): c = (p0 + p1) / 2; s.a(box((c[0], h * y / .85 , c[2]), (L, .09, .06), ry(a)), '#a07c58', WOODL)
    def stall(s, x, z, a=0., team=1, alt='#f1e4c6'):
        n0 = len(s.parts); W, Dp = 2.1, 1.4
        for sx in (-1, 1): s.a(box((sx * W / 2, 1.1, Dp / 2), (.10, 2.2, .10)), TIM, WOODL); s.a(box((sx * W / 2, 1.28, -Dp / 2), (.10, 2.56, .10)), TIM, WOODL)
        s.a(bbox((0, .78, .18), (W, .12, .95), .03), '#b98a5a', WOODL); s.a(box((0, .40, .60), (W * .96, .72, .05)), '#9a7048', WOODL); k = 7
        for i in range(k):
            u0, u1 = -W / 2 - .15 + (W + .3) * i / k, -W / 2 - .15 + (W + .3) * (i + 1) / k; t = i % 2 == 0
            G = np.array([[(u, 2.62 - .10, -Dp / 2 - .12) for u in (u0, u1)], [(u, 2.42, .05) for u in (u0, u1)], [(u, 2.12, Dp / 2 + .22) for u in (u0, u1)], [(u, 1.90, Dp / 2 + .25) for u in (u0, u1)]]); s.a(sheet(G[::-1], .02, (0, -1, 0)), '#ffffff' if t else alt, PLAIN, 1 if t else 0, ang=60)
        cs = ['#d9a441', '#b8402c', '#7f9a3c', '#d77f35', '#e0cf9c']
        for i in range(4):
            s.a(box((-.75 + i * .5, .90, .22), (.42, .12, .62)), DTIM, WOODL); r = np.random.default_rng(i + int(abs(x) * 10))
            for j in range(5): s.a(ball((-.75 + i * .5 + r.uniform(-.13, .13), 1.0, .22 + r.uniform(-.22, .22)), .095, 5, 3), cs[(i + int(abs(x) * 3)) % 5], ang=80)
        s.xf(ry(a), (x, 0, z), start=n0)

def castle(cap=True):
    b = Bld(); b.a(bbox((0, .06, 0), (8.8, .30, 8.8), .10), '#d8ccb4', COBB)
    # curtain wall with a gatehouse on the front
    s = 3.45
    for z, side in ((s - .1, 1), (-s + .1, -1)): b.block(0, z, 2 * s, .62, .1, 3.05)
    for x in (-s + .1, s - .1): b.block(x, 0, .62, 2 * s, .1, 3.05)
    b.crenels(0, 0, 2 * s + .42, 2 * s + .42, 3.05, .42, .64)
    for x, z, h in ((-s, s, 4.4), (s, s, 4.4), (-s, -s, 5.1), (s, -s, 5.1)):
        b.tower(x, z, .92, .05, h, 14); b.corbel(x, z, .92, h); b.merlons(x, z, 1.08, h + .22, 9)
        if z < 0: b.cone(x, z, .86, h + .35, 2.1)
        else: b.flag(x, z, h + .1, 1.7, 1.0, .55)
        for a in (.6, 2.2, 3.8, 5.3): b.slit(x + np.sin(a) * .93, h * .62, z + np.cos(a) * .93, ry(a))
    # gatehouse
    for sx in (-1, 1): b.tower(sx * 1.18, s + .22, .62, .05, 3.9, 12, batter=.14); b.corbel(sx * 1.18, s + .22, .62, 3.9, 12, .12, .26); b.merlons(sx * 1.18, s + .22, .74, 4.12, 7, .34, t=.18); b.banner(sx * 1.18, s + .86, 3.35, .56, 1.45)
    b.block(0, s + .16, 1.9, .95, 2.3, 3.55); b.crenels(0, s + .16, 1.9, .95, 3.55, .34, .5, sides='FB'); b.door(0, s + .30, 1.35, 2.35, y=.12); b.a(box((0, .18, s + 1.15), (1.5, .14, 1.0)), '#b08259', WOODL)
    # keep
    k = 3.5; h = 6.4; b.block(0, -.55, k, k, .1, h, batter=.05); b.a(bbox((0, h + .02, -.55), (k + .36, .26, k + .36), .06), '#efe3cb', STONE); b.crenels(0, -.55, k + .36, k + .36, h + .15, .44, .62)
    for sx, sz in ((1, 1), (-1, 1), (1, -1), (-1, -1)):
        x, z, hh = sx * k / 2, -.55 + sz * k / 2, h + (1.0 if sz > 0 else .5); b.tower(x, z, .56, 2.4, hh, 12, batter=0); b.a(lathe([(.12, 1.7), (.40, 2.1), (.58, 2.42)], 12, (x, 0, z), cap1=False), '#efe3cb', STONE); b.corbel(x, z, .56, hh, 12, .10, .22); b.cone(x, z, .62, hh + .18, 1.75, 12)
    b.block(0, -.55, 1.9, 1.9, h, h + 1.5); b.gable(0, -.55, 2.0, 2.0, h + 1.5, 1.35, .22, wallL=STONE); b.flag(0, -.55, h + 2.8, 2.0, 1.35, .75)
    b.banner(0, -.55 + k / 2 + .03, 5.5, .95, 2.4)
    for sx in (-1, 1):
        b.window(sx * 1.05, 5.35, -.55 + k / 2, .36, .66, shut=False); b.window(sx * 1.05, 3.9, -.55 + k / 2, .36, .66, shut=False)
        for y in (3.9, 5.3): b.window(sx * k / 2, y, -.55, .40, .70, ry(sx * np.pi / 2), shut=False)
    b.window(0, 5.0, -.55 - k / 2, .5, .8, ry(np.pi), shut=False)
    b.house(2.05, 1.55, 1.5, 1.7, 0, 1.6, rh=.95, R=np.pi / 2 * 0, chim=False, door=True); b.barrel(-2.3, 2.1, .2); b.barrel(-1.85, 2.35, .2); b.crate(-2.4, 1.4, .2)
    return b
def townhall():
    b = Bld(); b.a(bbox((0, .05, 0), (8.2, .24, 8.2), .10), '#d8ccb4', COBB); b.house(-.8, -.6, 4.2, 5.4, 1, 2.3, 1.8, 2.2, seed=1); b.tower(2.2, 1.0, 1.25, .05, 6.2, 14); b.corbel(2.2, 1.0, 1.25, 6.2); b.merlons(2.2, 1.0, 1.40, 6.42, 10); b.flag(2.2, 1.0, 6.4, 2.0, 1.2, .7); b.banner(2.2, 2.30, 5.3, .8, 2.0); b.door(2.2, 2.26, .8, 1.7); b.barrel(-3.2, 3.2); b.crate(3.3, -2.6); b.crate(2.6, -3.0, 0, .5, .4); return b
def house(i):
    b = Bld(); [lambda: b.house(0, 0, 2.7, 3.4, 1, 1.75, 1.45, 1.55, seed=0), lambda: b.house(0, 0, 2.9, 2.9, 0, 2.0, rh=1.6, seed=1), lambda: (b.house(0, 0, 2.6, 4.0, 1, 1.7, 1.4, 1.5, seed=2), b.house(2.0, .5, 1.9, 2.2, 0, 1.6, rh=1.1, along='x', chim=False, door=False))][i](); return b
def garrison():
    b = Bld(); b.a(bbox((0, 0, .0), (6.8, .16, 6.8), .08), '#c9b48c', DIRT); b.house(-.5, -1.55, 3.0, 5.2, 1, 1.9, 1.5, 1.6, along='x', seed=1, chim=True); b.tower(2.35, -1.4, 1.0, 0, 4.9, 12); b.corbel(2.35, -1.4, 1.0, 4.9, 12); b.merlons(2.35, -1.4, 1.14, 5.12, 8); b.flag(2.35, -1.4, 5.1, 1.7); b.banner(2.35, -.36, 4.2, .66, 1.6)
    for x in (-2.7, -1.5): b.a(box((x, .75, 2.4), (.12, 1.5, .12)), TIM, WOODL)
    b.a(box((-2.1, 1.25, 2.4), (1.5, .10, .12)), TIM, WOODL)
    for i in range(5): b.a(tube([(-2.6 + i * .25, .05, 2.65), (-2.55 + i * .25, 2.1, 2.38)], .025, 4), TIM, WOODL); b.a(lathe([(.02, 0), (.05, .06), (0, .28)], 4, (-2.55 + i * .25, 2.1, 2.38)), '#dfe6ee', metal=.9, rough=.25)
    for x in (.2, 1.5): b.a(tube([(x, 0, 2.3), (x, 1.5, 2.3)], .05, 5), TIM, WOODL); b.a(lathe([(.20, .75), (.27, 1.0), (.24, 1.45), (.10, 1.52)], 8, (x, 0, 2.3)), '#e0c069', ang=60); b.a(box((x, 1.25, 2.3), (.95, .07, .07)), TIM, WOODL); b.a(ball((x, 1.70, 2.3), .15, 7, 5), '#e0c069', ang=80)
    b.crate(2.8, 2.4); b.barrel(2.2, 2.7); return b
def paddock():
    b = Bld(); b.a(bbox((0, 0, 0), (6.8, .14, 6.8), .08), '#c9b48c', DIRT); b.house(-1.0, -1.6, 3.0, 4.6, 0, 2.2, rh=1.9, along='x', seed=0, chim=False)
    for x in (-2.6, -1.0, .6): b.a(box((x, .95, -.08), (1.0, 1.6, .06)), '#3a2a1c'); b.a(box((x, .5, -.02), (1.0, .9, .06)), '#a07c58', WOODL)
    P = [(-3.2, .6), (-3.2, 3.2), (3.2, 3.2), (3.2, -3.2), (1.6, -3.2)]; [b.fence(p, q) for p, q in zip(P, P[1:])]
    b.a(bbox((2.3, .35, -1.6), (1.1, .7, .8), .06), '#dcb85e'); b.a(bbox((2.3, .95, -1.6), (.9, .5, .7), .06), '#e4c36c'); b.a(bbox((.2, .25, 1.7), (1.7, .5, .55), .04), TIM, WOODL); b.a(box((.2, .47, 1.7), (1.5, .06, .4)), '#5d93a8', rough=.1); b.flag(-2.9, 2.9, 0, 3.4, 1.0, .6); return b
def shed(b, x, z, w, d, h, rh, along='z', team=1):
    for sx in (-1, 1):
        for sz in (-1, 0, 1): b.a(box((x + sx * w / 2, h / 2, z + sz * d / 2), (.20, h, .20)), TIM, WOODL)
    b.gable(x, z, w + .2, d + .2, h, rh, .30, along, team)
def engine_works():
    b = Bld(); b.a(bbox((0, 0, 0), (6.8, .14, 6.8), .08), '#c9b48c', DIRT); shed(b, -1.2, -1.4, 3.6, 3.4, 2.5, 1.5); b.logs(-1.2, -1.4, 2.4, 3); b.logs(2.4, -2.2, 2.2, 3, np.pi / 2)
    for x, z in ((.7, 2.3), (1.5, 2.6)): R = rx(np.pi / 2) if x < 1 else rz(np.pi / 2) @ rx(.4); b.a(lathe([(.42, -.07), (.56, -.07), (.56, .07), (.42, .07)], 12, (x, .58, z), R, False, False), DTIM, WOODL, ang=30); b.a(lathe([(.42, .07), (.42, -.07)], 12, (x, .58, z), R, False, False), DTIM, WOODL, ang=30); [b.a(box((x, .58, z), (.08, .9, .08), R @ rx(np.pi / 2) @ rx(0) @ rz(k * np.pi / 3) if x < 1 else R @ rx(np.pi / 2) @ rz(k * np.pi / 3)), TIM, WOODL) for k in range(3)]
    b.a(bbox((-1.6, .55, 1.9), (2.4, .20, 1.0), .03), '#b98a5a', WOODL); [b.a(box((-1.6 + sx, .25, 1.9 + sz), (.14, .5, .14)), TIM, WOODL) for sx in (-1, 1) for sz in (-.4, .4)]; b.crate(2.8, .8); b.crate(2.2, .5, 0, .5, .5); b.flag(3.0, 3.0, 0, 3.4, 1.0, .6); return b
def mill():
    b = Bld(); b.tower(0, 0, 1.75, -.3, 2.4, 14, r1=1.62, batter=.05); b.tower(0, 0, 1.62, 2.4, 4.7, 14, PLAS, r1=1.28, batter=0); b.a(lathe([(1.70, 2.30), (1.84, 2.40), (1.84, 2.52), (1.60, 2.56)], 14, cap0=False, cap1=False), TIM, WOODL, ang=30)
    for i in range(7): a = i * 2 * np.pi / 7; b.a(tube([(np.sin(a) * 1.63, 2.5, np.cos(a) * 1.63), (np.sin(a) * 1.30, 4.7, np.cos(a) * 1.30)], .07, 4), TIM, WOODL)
    b.cone(0, 0, 1.42, 4.8, 1.75, 14); b.door(0, 1.70, .85, 1.7); b.window(1.52, 3.3, 0, .4, .6, ry(np.pi / 2), shut=False); b.window(-1.52, 3.3, 0, .4, .6, ry(-np.pi / 2), shut=False); b.a(tube([(0, 4.75, .9), (0, 4.85, 2.0)], .10, 6), DTIM, WOODL); b.sack(1.6, 1.7); b.sack(2.0, 1.45); b.sack(1.8, 1.6, .38); return b
def sails():
    b = Bld(); b.a(tube([(0, 0, -.12), (0, 0, .14)], .16, 8), DTIM, WOODL)
    for i in range(4):
        n0 = len(b.parts); b.a(box((0, 1.45, 0), (.11, 2.9, .09)), TIM, WOODL); G = np.array([[(x, y, .03 + x * .16) for x in (.06, .42, .78)] for y in (.55, 1.6, 2.8)]); b.a(sheet(G, .02, (0, 0, -1)), '#f0e4c8', PLAIN, ang=80)
        for y in (.55, 1.1, 1.65, 2.2, 2.8): b.a(box((.42, y, .10), (.78, .05, .04), ry(-.16)), TIM, WOODL)
        b.a(box((.78, 1.68, .15), (.05, 2.3, .04)), TIM, WOODL); b.xf(rz(i * np.pi / 2), start=n0)
    return b
def timber_yard(): b = Bld(); b.a(bbox((0, 0, 0), (4.9, .12, 4.9), .06), '#c9b48c', DIRT); b.house(-.8, -.8, 2.5, 2.8, 0, 1.9, rh=1.5, chim=False); b.logs(1.5, 1.5, 1.9, 3); b.logs(1.7, -1.3, 2.0, 3, np.pi / 2); b.crate(-1.9, 1.8); return b
def sawpit(): b = Bld(); b.a(bbox((0, 0, 0), (4.9, .12, 4.9), .06), '#c9b48c', DIRT); shed(b, 0, -.5, 3.2, 2.8, 2.2, 1.3); b.logs(0, 1.75, 2.8, 3); [b.a(box((x, .45, -.4), (.16, .9, 1.1)), TIM, WOODL) for x in (-.8, .8)]; b.a(tube([(-1.5, 1.05, -.4), (1.5, 1.05, -.4)], .22, 8), '#8d6b4c', WOODL); return b
def forge():
    b = Bld(); b.a(bbox((0, 0, 0), (4.9, .14, 4.9), .06), '#cfc3ab', COBB); b.house(-.3, -.6, 3.3, 3.0, 0, 2.1, rh=1.6, along='x', seed=1, door=False, chim=False); b.chimney(1.2, -1.2, 0, 5.0, 1.0); b.a(box((-.3, .85, 1.08), (1.4, 1.5, .08)), '#1c1613'); b.a(box((-.3, .55, 1.13), (1.0, .7, .06)), '#ff8a2a', GLOW); b.a(lathe([(.30, 0), (.26, .5)], 8, (1.5, 0, 1.8)), TIM, WOODL); b.a(box((1.5, .62, 1.8), (.62, .22, .26)), IRON, metal=.8, rough=.4); b.barrel(-1.9, 1.6)
    for i in range(6): r = np.random.default_rng(i); b.a(ball((-1.1 + r.uniform(-.4, .4), .18, 1.9 + r.uniform(-.3, .3)), .2, 5, 3), '#57524e', ROCK, ang=20)
    return b
def archive(): b = Bld(); b.a(bbox((0, .05, 0), (5.7, .24, 5.7), .10), '#d8ccb4', COBB); b.house(-.6, 0, 3.0, 4.2, 1, 2.0, 1.6, 1.7, seed=0); b.tower(1.7, -1.0, .95, 0, 5.4, 12); b.corbel(1.7, -1.0, .95, 5.4, 12, .10, .24); b.cone(1.7, -1.0, 1.08, 5.6, 2.2, 14); b.banner(1.7, .02, 4.6, .6, 1.5); b.window(1.7, 2.4, -.02, .4, .7, shut=False); b.crate(1.7, 2.0, .15); b.crate(2.2, 1.5, .15, .45, .3); return b
def scholar(): 
    b = Bld(); b.a(bbox((0, .1, 0), (5.8, .4, 5.8), .10), '#e6dcc6', COBB); b.block(0, -.5, 3.8, 3.8, .3, 3.4); b.gable(0, 0, 4.4, 4.9, 3.6, 1.5, .25, wallL=STONE); b.a(bbox((0, 3.5, 0), (4.7, .24, 5.1), .05), '#efe3cb', STONE)
    for x in (-1.9, -.65, .65, 1.9): b.a(lathe([(.26, .3), (.26, .45), (.20, .5), (.18, 3.1), (.27, 3.3), (.27, 3.42)], 10, (x, 0, 2.2)), '#efe6d2', PLAS, ang=40)
    b.door(0, 1.4, 1.1, 2.2, y=.3); b.banner(0, -2.42, 3.2, .8, 1.8, ry(np.pi)); [b.window(sx * 1.9, 2.0, z, .45, .9, ry(sx * np.pi / 2), shut=False) for sx in (-1, 1) for z in (-1.4, .3)]; return b
def bazaar(): b = Bld(); b.a(bbox((0, 0, 0), (5.9, .16, 5.9), .08), '#d8ccb4', COBB); b.stall(-1.5, -1.6, .15); b.stall(1.5, -1.5, -.15); b.stall(-1.4, 1.5, .4, alt='#e7b54a'); b.barrel(2.2, 1.4); b.barrel(1.7, 1.7); b.crate(1.2, 2.2, 0, .55, .3); b.sack(2.3, 2.3); b.sack(.5, 2.4); b.flag(0, 0, 0, 4.0, 1.2, .7); return b
def field():
    b = Bld(); b.a(box((0, -.02, 0), (5.7, .12, 5.7)), '#8a6a44', DIRT); P = [(-2.85, -2.85), (2.85, -2.85), (2.85, 2.85), (.8, 2.85)]; [b.fence(p, q, .62) for p, q in zip(P, P[1:])]; b.fence((-2.85, -2.85), (-2.85, 2.85), .62); b.fence((-2.85, 2.85), (-.8, 2.85), .62)
    b.a(tube([(2.0, 0, 2.0), (2.0, 1.9, 2.0)], .05, 5), TIM, WOODL); b.a(box((2.0, 1.45, 2.0), (1.3, .08, .08)), TIM, WOODL); b.a(lathe([(.16, .85), (.24, 1.1), (.20, 1.5)], 7, (2.0, 0, 2.0)), '#ffffff', PLAIN, 1); b.a(ball((2.0, 1.72, 2.0), .16, 7, 5), '#e0c069', ang=80); b.a(lathe([(.30, 1.82), (.13, 1.86), (.10, 2.02)], 8, (2.0, 0, 2.0)), '#caa65a'); return b
def mineshaft():
    from nature import boulder
    b = Bld(); r = np.random.default_rng(5)
    for x, z, q, s in ((0, -1.3, 2.1, 1), (-1.5, -.7, 1.3, 2), (1.6, -.8, 1.4, 3), (-.6, -.4, 1.2, 4), (.9, -1.9, 1.5, 6)): b.merge(boulder(90 + s, (q, q * .95, q * .85), 15, .06), t=(x, q * .3 + (1.0 if s == 1 else 0), z))
    b.a(box((0, 1.05, .50), (1.6, 2.1, .3)), '#15110f'); [b.a(bbox((sx * .92, 1.15, .72), (.28, 2.4, .28), .03), TIM, WOODL) for sx in (-1, 1)]; b.a(bbox((0, 2.4, .72), (2.5, .30, .34), .03), TIM, WOODL)
    for sx in (-.35, .35): b.a(box((sx, .10, 1.6), (.07, .07, 2.0)), IRON, metal=.7, rough=.45)
    for i in range(5): b.a(box((0, .05, .8 + i * .42), (1.1, .07, .16)), TIM, WOODL)
    b.a(bbox((0, .62, 1.9), (.95, .60, 1.15), .05, None), '#8d6b4c', WOODL); [b.a(ball((r.uniform(-.28, .28), .98, 1.9 + r.uniform(-.38, .38)), .20, 5, 3), '#7f8794', ROCK, ang=20) for _ in range(7)]; b.barrel(-1.9, 1.7); b.crate(1.8, 1.8); return b
def shrine():
    b = Bld(); b.a(lathe([(2.4, 0), (2.4, .22), (2.05, .24), (2.05, .46)], 16, cap0=False), '#e6dcc6', COBB, ang=30)
    for i in range(8): a = i * np.pi / 4; x, z = np.sin(a) * 1.6, np.cos(a) * 1.6; b.a(lathe([(.22, .46), (.22, .58), (.16, .62), (.145, 2.7), (.23, 2.86), (.23, 2.98)], 9, (x, 0, z)), '#f2ead8', PLAS, ang=40)
    b.a(lathe([(1.40, 2.98), (1.95, 2.98), (1.95, 3.22), (1.80, 3.26)], 16, cap0=False, cap1=False), '#efe3cb', STONE, ang=30); b.cone(0, 0, 1.75, 3.3, 1.5, 16); b.a(lathe([(.42, .46), (.30, .7), (.30, 1.05), (.50, 1.2), (.50, 1.3)], 10), '#d8ccb4', STONE); return b
def lookout():
    b = Bld(); b.tower(0, 0, 1.12, -.4, 5.6, 14, batter=.16); b.corbel(0, 0, 1.12, 5.6, 14, .20, .40); b.merlons(0, 0, 1.30, 5.82, 9); b.flag(0, 0, 5.7, 2.0, 1.15, .62); b.banner(0, 1.20, 4.9, .70, 1.8); b.door(0, 1.24, .7, 1.4); [b.slit(np.sin(a) * 1.13, 3.2, np.cos(a) * 1.13, ry(a)) for a in (1.6, 3.1, 4.7)]; b.a(lathe([(.10, 5.75), (.24, 6.35), (.28, 6.4)], 8, (.62, 0, -.55)), IRON, metal=.7, rough=.45); return b
def bastion():
    b = Bld(); b.tower(0, 0, 3.7, -.4, 3.6, 24, batter=.08); b.corbel(0, 0, 3.7, 3.6, 24, .20, .4); b.merlons(0, 0, 3.92, 3.82, 20, .5, t=.3); b.tower(0, 0, 1.9, 3.6, 6.8, 16, batter=.05); b.corbel(0, 0, 1.9, 6.8, 16); b.merlons(0, 0, 2.06, 7.02, 12); b.cone(0, 0, 1.4, 7.4, 2.6, 16); b.door(0, 3.86, 1.2, 2.2); [b.banner(np.sin(a) * 3.8, np.cos(a) * 3.8, 3.2, .8, 1.9, ry(a)) for a in (.7, -.7, 2.4, -2.4)]; return b
def wall():
    b = Bld(); b.block(0, 0, 3.04, 1.05, -.6, 2.75, top=False); b.a(bbox((0, 2.80, 0), (3.06, .18, 1.25), .05), '#efe3cb', STONE); [b.a(bbox((x, 3.12, z), (.56, .46, .26), .04), '#fff6e4', STONE) for x in (-1.0, 0, 1.0) for z in (.48, -.48)]; b.a(bbox((0, .0, 0), (3.04, .5, 1.35), .10), '#d8ccb4', STONE); return b
def gate():
    b = Bld()
    for sx in (-1, 1): b.tower(sx * 1.45, 0, .82, -.5, 4.3, 12, batter=.14); b.corbel(sx * 1.45, 0, .82, 4.3, 12, .14, .3); b.merlons(sx * 1.45, 0, .96, 4.52, 8, .36, t=.2); b.banner(sx * 1.45, .86, 3.7, .56, 1.6); b.banner(sx * 1.45, -.86, 3.7, .56, 1.6, ry(np.pi))
    b.block(0, 0, 1.7, 1.15, 2.4, 3.5); b.crenels(0, 0, 1.7, 1.2, 3.5, .36, .56, sides='FB'); b.door(0, .30, 1.25, 2.4); b.door(0, -.30, 1.25, 2.4, ry(np.pi)); b.flag(1.45, 0, 4.4, 1.6, .95, .5); b.flag(-1.45, 0, 4.4, 1.6, .95, .5); return b

def monument():
    """Grand plinth with a stepped obelisk, gold crown on top and four banner posts."""
    b = Bld(); b.a(bbox((0, .06, 0), (8.6, .30, 8.6), .10), '#d8ccb4', COBB)
    for i, (w, y0, y1) in enumerate(((7.2, .15, .65), (5.9, .65, 1.15), (4.6, 1.15, 1.65))): b.block(0, 0, w, w, y0, y1, step=.5); b.a(bbox((0, y1 + .02, 0), (w + .18, .14, w + .18), .03), '#efe3cb', STONE)
    for sx, sz in ((1, 1), (-1, 1), (1, -1), (-1, -1)):
        x, z = sx * 3.1, sz * 3.1; b.tower(x, z, .34, .6, 2.4, 10, batter=0); b.a(lathe([(.30, 2.4), (.48, 2.62), (.36, 2.78)], 10, (x, 0, z), cap0=False), '#efe3cb', STONE); b.a(lathe([(.33, 2.76), (.22, 2.86), (.02, 2.92)], 9, (x, 0, z)), '#ff7a24', GLOW)
    b.block(0, 0, 2.2, 2.2, 1.65, 3.2); b.a(bbox((0, 3.24, 0), (2.5, .2, 2.5), .04), '#efe3cb', STONE)
    rs = [(1.0, 3.3), (.86, 6.8), (.66, 9.4), (.0, 10.4)]; V = []
    for r, y in rs: V.append([(sx * r, y, sz * r) for sx, sz in ((-1, 1), (1, 1), (1, -1), (-1, -1), (-1, 1))])
    G = [np.array(v) for v in V]; Vv, F = loft(G, False, False, closed=False); s_ = 1 / 2.9; b.a((Vv, F), '#fff6e4', PLAS, ang=20)
    b.a(lathe([(.36, 9.2), (.42, 9.5), (.30, 9.7)], 10, cap0=False), GOLD, metal=.8, rough=.35)
    for sx in (-1, 1): b.banner(sx * .7, 1.12, 3.05, .62, 1.3)
    b.banner(0, -1.12, 3.05, .9, 1.3, ry(np.pi)); b.flag(0, 0, 10.2, 1.4, .9, .5)
    b.door(0, 1.12, .8, 1.25, y=1.65)
    for sx in (-1, 1): b.flag(sx * 3.1, 3.1, 2.9, 1.3, .7, .4)
    return b
def P(f):
    b = Bld(); f(b); return b
def tent(b):
    W, Dp, H = 2.7, 3.4, 2.3; k = 6
    for sx in (-1, 1):
        for i in range(k): z0, z1 = -Dp / 2 + Dp * i / k, -Dp / 2 + Dp * (i + 1) / k; t = i % 2 == 0; G = np.array([[(0, H, z) for z in (z0, z1)], [(sx * W * .30, H * .56, z) for z in (z0, z1)], [(sx * W * .56, .02, z) for z in (z0, z1)]]); b.a(sheet(G if sx > 0 else G[::-1], .02, (-sx, 0, 0)), '#ffffff' if t else '#f1e4c6', PLAIN, 1 if t else 0, ang=70, grad=gr(.75, 0, 1.6))
    for z, op in ((Dp / 2, 1), (-Dp / 2, 0)):
        if op: [b.a(sheet(np.array([[(0, H - .05, z), (sx * .30, H * .5, z + .10), (sx * .62, .02, z + .22)], [(0, H - .02, z), (sx * W * .30, H * .56, z), (sx * W * .56, .02, z)]])[::sx], .02, (0, 0, -1)), '#efe0c0', PLAIN, ang=80) for sx in (-1, 1)]
        else: b.a((np.array([(-W * .56, 0, z), (W * .56, 0, z), (W * .30, H * .56, z), (0, H, z), (-W * .30, H * .56, z)]), [(4, 3, 2, 1, 0)]), '#efe0c0')
    b.a(box((0, 1.0, .3), (1.9, 1.9, .05)), '#2c231b'); b.a(tube([(0, H - .03, -Dp / 2 - .2), (0, H - .03, Dp / 2 + .2)], .05, 5), GOLD, metal=.7, rough=.4); b.flag(0, Dp / 2, H, 1.0, .7, .4); b.a(tube([(0, 0, Dp / 2 + .05), (0, H, Dp / 2 + .05)], .05, 5), TIM, WOODL)
def fountain(b):
    b.a(lathe([(1.5, 0), (1.55, .12), (1.42, .18), (1.42, .55), (1.55, .62), (1.55, .72), (1.28, .72), (1.28, .40), (.01, .40)], 14, cap0=False, cap1=False), '#efe3cb', STONE, ang=30); b.a(lathe([(1.28, .60), (.01, .60)], 14, cap0=False, cap1=False), '#6fb4c8', PLAIN, rough=.08); b.a(lathe([(.30, .4), (.20, .7), (.20, 1.35), (.70, 1.52), (.74, 1.62), (.60, 1.62), (.12, 1.55), (.12, 2.0), (.32, 2.10), (.10, 2.2), (.0, 2.5)], 12, cap0=False), '#f2ead8', PLAS, ang=35)
    for i in range(6): a = i * np.pi / 3; b.a(tube([(np.sin(a) * .66, 1.60, np.cos(a) * .66), (np.sin(a) * .88, 1.45, np.cos(a) * .88), (np.sin(a) * .98, .62, np.cos(a) * .98)], [.03, .04, .05], 4), '#d3eef5', PLAIN, rough=.1)
def brazier(b): [b.a(tube([(np.sin(a) * .36, 0, np.cos(a) * .36), (np.sin(a) * .20, 1.35, np.cos(a) * .20)], .045, 5), TIM, WOODL) for a in (0, 2.09, 4.19)]; b.a(lathe([(.16, 1.30), (.36, 1.55), (.40, 1.62), (.30, 1.62), (.05, 1.50)], 9), '#2b2622', metal=.1, rough=.8); b.a(lathe([(.33, 1.60), (.22, 1.68), (.02, 1.72)], 9), '#ff7a24', GLOW)
def stakes(b):
    for i in range(6): x = -1.4 + i * .56; b.a(tube([(x, -.1, -.5), (x, .62, .1), (x, 1.05, .46)], [.075, .07, .012], 6), '#b08a62', WOODL)
    b.a(tube([(-1.7, .45, 0), (1.7, .45, 0)], .07, 5), TIM, WOODL)
def cart(b):
    b.a(bbox((0, .78, 0), (1.15, .14, 2.0), .03), '#b98a5a', WOODL); [b.a(box((sx * .60, 1.02, 0), (.07, .42, 2.0)), '#a07c58', WOODL) for sx in (-1, 1)]; b.a(box((0, 1.02, -1.0), (1.15, .42, .07)), '#a07c58', WOODL); [b.a(tube([(sx * .4, .75, .9), (sx * .3, .35, 2.3)], .045, 5), TIM, WOODL) for sx in (-1, 1)]
    for sx in (-1, 1): R = rz(np.pi / 2); c = (sx * .74, .52, -.15); b.a(lathe([(.42, -.05), (.52, -.05), (.52, .05), (.42, .05)], 12, c, R, False, False), DTIM, WOODL, ang=30); b.a(lathe([(.42, .05), (.42, -.05)], 12, c, R, False, False), DTIM, WOODL, ang=30); [b.a(box(c, (.05, .86, .07), rx(k * np.pi / 3)), TIM, WOODL) for k in range(3)]
    [b.sack(x, z, .84) for x, z in ((-.25, -.55), (.28, -.45), (0, .1))]
def well(b): b.a(lathe([(.75, 0), (.75, .75), (.55, .75), (.55, .2)], 12, cap0=False, cap1=False), '#efe3cb', STONE, ang=30); b.a(lathe([(.55, .45), (.01, .45)], 12, cap0=False, cap1=False), '#2d4a56', rough=.1); [b.a(box((sx * .68, 1.0, 0), (.12, 2.0, .12)), TIM, WOODL) for sx in (-1, 1)]; b.gable(0, 0, 1.0, 1.4, 1.95, .55, .15, 'x', wallL=WOODL); b.a(tube([(-.68, 1.55, 0), (.68, 1.55, 0)], .06, 6), DTIM, WOODL)
def bannerpole(b): b.a(tube([(0, -.2, 0), (0, 4.6, 0)], [.075, .05], 7), TIM, WOODL); b.a(lathe([(.03, 4.6), (.10, 4.7), (.04, 4.8), (.08, 4.9), (0, 5.15)], 7), GOLD, metal=.8, rough=.35); b.a(tube([(-.05, 4.35, 0), (1.35, 4.35, 0)], .035, 5), GOLD, metal=.8, rough=.35); b.banner(.72, 0, 4.32, 1.15, 1.75); b.banner(.72, 0, 4.32, 1.15, 1.75, ry(np.pi)); [b.a(ball((np.sin(a) * .28, .05, np.cos(a) * .28), (.18, .14, .18), 6, 4), '#b3a78f', ROCK, ang=25) for a in (0, 1.5, 3, 4.6)]
def pile(b): b.barrel(0, 0); b.barrel(.6, .15); b.crate(-.65, .1, 0, .6, .3); b.sack(.25, .62); b.sack(-.3, .7)

def main():
    o = {}
    for k, f in dict(settlement_cap=castle, settlement=townhall, house_0=lambda: house(0), house_1=lambda: house(1), house_2=lambda: house(2), garrison=garrison, paddock=paddock, engine_works=engine_works, mill=mill, sails=sails, timber_yard=timber_yard, sawpit=sawpit, forge=forge, archive=archive, scholar_hall=scholar, bazaar=bazaar, field=field, mineshaft=mineshaft, shrine=shrine, lookout=lookout, bastion=bastion, wall=wall, gate=gate, monument=monument).items():
        if len(sys.argv) > 1 and k not in sys.argv[1:]: continue
        b = f(); o[k] = pack(b.build(rays=28, reach=1.6, floor=True)); print(k, b.tris(), end='  ', flush=True)
    if len(sys.argv) > 1: json.dump(o, open('build/m_part.json', 'w')); return
    json.dump(o, open('build/m_buildings.json', 'w')); o = {}
    for k, f in dict(tent=tent, fountain=fountain, brazier=brazier, stakes=stakes, cart=cart, well=well, bannerpole=bannerpole, pile=pile, stall=lambda b: b.stall(0, 0)).items(): b = P(f); o[k] = pack(b.build(rays=28, reach=1.0, floor=True)); print(k, b.tris(), end='  ', flush=True)
    json.dump(o, open('build/m_props.json', 'w'))
if __name__ == '__main__': main()
