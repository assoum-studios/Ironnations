"""Iron Nations look kit: trees, bushes, grass, rocks. Writes build/m_nature.json."""
import json, numpy as np, bpy, bmesh
from mk import *
CELL = {'broad': (0, 0), 'pine': (.5, 0), 'tuft': (0, .5), 'flower': (.5, .5)}
LEAF, ROCK, WOODL = 8, 5, 3
def cuv(c, uv): o = CELL[c]; return np.asarray(uv, float) * .496 + np.array(o) + .002
def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
class Fol(Mesh):
    """Mesh plus hand-set normals for foliage cards."""
    def __init__(s): super().__init__(); s.cards = []
    def card(s, P, uv, N, col, ao, wind): s.cards.append((np.asarray(P, float), np.asarray(uv, float), np.asarray(N, float), np.asarray(col, float), np.asarray(ao, float), np.asarray(wind, float)))
    def out(s, rays=24):
        d = s.build(rays=rays) if s.parts else None; P, N, C, U, M, I = [], [], [], [], [], []; b = len(d['P']) if d else 0
        for p, uv, n, c, ao, w in s.cards:
            k = len(p); P.append(p); N.append(np.broadcast_to(n, (k, 3))); C.append(np.concatenate([np.broadcast_to(c, (k, 3)), np.zeros((k, 1))], 1)); U.append(uv)
            M.append(np.stack([np.zeros(k), np.full(k, .8), np.broadcast_to(ao, k), np.full(k, LEAF), np.broadcast_to(w, k)], 1)); I += [(b, b + 1, b + 2), (b, b + 2, b + 3)] if k == 4 else [(b + q, b + q + 1, b + q + 3) if t == 0 else (b + q, b + q + 3, b + q + 2) for q in range(0, k - 2, 2) for t in (0, 1)]; b += k
        e = dict(P=np.concatenate(P), N=np.concatenate(N), U=np.concatenate(U), U2=np.concatenate(M), I=np.array(I), C=np.concatenate(C)) if P else None
        if d is None: d = dict(P=np.zeros((0, 3)), N=np.zeros((0, 3)), C=np.zeros((0, 3)), A=np.zeros(0), U=np.zeros((0, 2)), U2=np.zeros((0, 5)), I=np.zeros((0, 3), int), B=np.zeros((0, 4)), W=np.zeros((0, 4)))
        if e: d = dict(P=np.concatenate([d['P'], e['P']]), N=np.concatenate([d['N'], e['N']]), C=np.concatenate([d['C'], e['C'][:, :3]]), A=np.concatenate([d['A'], e['C'][:, 3]]), U=np.concatenate([d['U'], e['U']]), U2=np.concatenate([d['U2'], e['U2']]), I=np.concatenate([d['I'], e['I']]), B=np.zeros((len(d['P']) + len(e['P']), 4)), W=np.zeros((len(d['P']) + len(e['P']), 4)))
        d['I'] = d['I'].astype(int); return d

def broadleaf(seed, H=5.6, far=False):
    r = np.random.default_rng(seed); m = Fol(); h0 = H * .36; bark = '#c9a27a'
    tw = [(r.uniform(-.12, .12), 0, r.uniform(-.12, .12)) for _ in range(4)]
    pts = [(0, -.3, 0), (0, .15, 0), (tw[0][0], h0 * .5, tw[0][2]), (tw[1][0] * 1.5, h0, tw[1][2] * 1.5), (tw[2][0] * 2, H * .62, tw[2][2] * 2)]
    m.add(tube(pts, [.42, .27, .20, .17, .07], 7 if not far else 5), bark, layer=WOODL, uvs=.6, ang=80, wind=0)
    lobes = []
    n = 9
    for i in range(n):
        if i == 0: c = V3(0, H * .84, 0); R = H * .19
        elif i < 4: a = i * 2.09 + r.uniform(-.3, .3); c = V3(np.cos(a) * H * .15, H * r.uniform(.68, .76), np.sin(a) * H * .15); R = H * r.uniform(.18, .21)
        else: a = i * 1.257 + r.uniform(-.25, .25); c = V3(np.cos(a) * H * .27, H * r.uniform(.46, .60), np.sin(a) * H * .27); R = H * r.uniform(.155, .195)
        lobes.append((c, R))
        if 3 < i and not far: m.add(tube([pts[3], np.array(pts[3]) * .4 + c * .6 - [0, R * .3, 0], c], [.10, .07, .03], 4), bark, layer=WOODL, uvs=.6, ang=80)
    ctr = V3(0, H * .58, 0); top = hx('#fbf3a0'); low = hx('#8fa04a')
    for c, R in lobes:
        b = ball(c, R * .80, 6, 4); m.add(b, '#4d5a1c', layer=9, ang=80, wind=.35)
        k = 7 if far else 15
        for i in range(k):
            y = 1 - 1.75 * (i + .5) / k; q = np.sqrt(max(0, 1 - y * y)); a = i * 2.39996 + r.uniform(-.3, .3); d = V3(np.cos(a) * q, y, np.sin(a) * q)
            p = c + d * R * r.uniform(.72, .96); s = R * (r.uniform(.95, 1.25) if not far else 1.7) * .62
            nn = nrm(d + r.normal(0, .55, 3)); fr = frame(nn, V3(0, 1, 0) if abs(nn[1]) < .9 else V3(1, 0, 0)); ro = ry(r.uniform(0, 6.28)); X, Z = (fr @ ro)[:, 0], (fr @ ro)[:, 2]
            P = [p - X * s - Z * s, p + X * s - Z * s, p + X * s + Z * s, p - X * s + Z * s]
            N = [nrm((v - c) / R * .75 + nrm(v - ctr) * .8 + [0, .25, 0]) for v in P]; hh = np.array([ss(H * .40, H * .92, v[1]) for v in P]); ol = np.array([np.clip(np.linalg.norm((v - ctr) * [1, .8, 1]) / (H * .40), 0, 1) for v in P])
            cc = low + (top - low) * (hh * .8 + .2 * r.uniform(0, 1))[:, None]; ao = np.clip(.25 + .75 * ol * (.45 + .55 * hh), .2, 1)
            m.card(P, cuv('broad', [(0, 0), (1, 0), (1, 1), (0, 1)]), N, cc * r.uniform(.9, 1.08), ao, np.full(4, .4))
    return m.out()

def pine(seed, H=6.6, far=False):
    r = np.random.default_rng(seed); m = Fol(); m.add(tube([(0, -.3, 0), (0, .2, 0), (0, H * .9, 0)], [.30, .20, .04], 6 if not far else 4), '#a98260', layer=WOODL, uvs=.6, ang=80)
    m.add(lathe([(H * .17, H * .20), (H * .13, H * .5), (.02, H * .98)], 7), '#25351a', layer=9, ang=80, wind=.3)
    T = 6 if far else 9
    for t in range(T):
        f = t / (T - 1); y = H * (.20 + .72 * f ** .92); L = H * .335 * (1 - f) ** .85 + .22; n = (6 if far else 9) - int(4 * f) ; n = max(n, 4); droop = .55 - .25 * f
        for i in range(n):
            a = (i + .5 * (t % 2)) * 2 * np.pi / n + r.uniform(-.18, .18); l = L * r.uniform(.88, 1.12); d = V3(np.cos(a), 0, np.sin(a)); s = V3(-np.sin(a), 0, np.cos(a)); w = l * (.50 if not far else .72)
            p0 = V3(0, y + .10 * l, 0) + d * .03; p1 = p0 + d * l * .55 + V3(0, -droop * l * .22, 0); p2 = p0 + d * l + V3(0, -droop * l * .72, 0); tl = r.uniform(-.12, .12)
            P = []; UV = []
            for p, u, k in ((p0, 0, .75), (p1, .55, 1), (p2, 1, .9)): P += [p - s * w * k + V3(0, -.16 * w - tl * w, 0), p + s * w * k + V3(0, -.16 * w + tl * w, 0)]; UV += [(u, 0), (u, 1)]
            P = np.array(P); q = np.array([0, 0, .55, .55, 1, 1]); N = [nrm(d * (.35 + .8 * e) + V3(0, .85, 0) + s * (.25 if j % 2 else -.25)) for j, e in enumerate(q)]
            cc = hx('#8fa468') + (hx('#dfe08e') - hx('#8fa468')) * (q * .75 + .25 * f)[:, None]
            m.card(P, cuv('pine', UV), N, cc * r.uniform(.88, 1.1), np.clip(.30 + .70 * q ** .8 * (.7 + .3 * f), 0, 1), .15 + q * .55)
    return m.out()

def cross(cell, w, h, n=3, tint='#ffffff', bend=.12, aolo=.42):
    m = Fol()
    for i in range(n):
        a = i * np.pi / n + .3; s = V3(np.cos(a), 0, np.sin(a)) * w / 2; b = V3(-np.sin(a), 0, np.cos(a)) * bend * (1 if i % 2 else -1)
        P = [-s + b + [0, h, 0], s + b + [0, h, 0], s - [0, .05, 0], -s - [0, .05, 0]]; m.card(P, cuv(cell, [(0, 0), (1, 0), (1, 1), (0, 1)]), [(0, 1, 0)] * 4, hx(tint), np.array([1, 1, aolo, aolo]), np.array([1, 1, 0, 0]))
    return m.out()

def clump(cell, w=1.0):
    """Low flowering plant: two level cards, painted from above."""
    m = Fol()
    for y, q, a in ((.07, w, .4), (.20, w * .72, 2.1)):
        c, s = np.cos(a) * q / 2, np.sin(a) * q / 2
        m.card([(-c + s, y, -s - c), (c + s, y, s - c), (c - s, y, s + c), (-c - s, y, -s + c)], cuv(cell, [(0, 0), (1, 0), (1, 1), (0, 1)]), [(0, 1, 0)] * 4, hx('#ffffff'), np.full(4, .72 if y < .1 else 1.0), np.full(4, .4))
    return m.out()

def bush(seed, R=.75):
    r = np.random.default_rng(seed); m = Fol(); L = [(V3(0, R * .55, 0), R * .8), (V3(R * .62, R * .38, .1), R * .58), (V3(-R * .55, R * .36, R * .25), R * .60), (V3(.05, R * .34, -R * .6), R * .55)]
    for c, q in L:
        m.add(ball(c, q * .78, 6, 4), '#4d5a1c', layer=9, ang=80, wind=.3)
        for i in range(9):
            y = 1 - 1.3 * (i + .5) / 9; g = np.sqrt(max(0, 1 - y * y)); a = i * 2.4 + r.uniform(-.3, .3); d = V3(np.cos(a) * g, y, np.sin(a) * g); p = c + d * q * .82; s = q * .62; nn = nrm(d + r.normal(0, .5, 3)); fr = frame(nn, V3(0, 1, 0) if abs(nn[1]) < .9 else V3(1, 0, 0)) @ ry(r.uniform(0, 6)); X, Z = fr[:, 0], fr[:, 2]
            P = [p - X * s - Z * s, p + X * s - Z * s, p + X * s + Z * s, p - X * s + Z * s]; hh = np.array([ss(0, R * 1.3, v[1]) for v in P])
            m.card(P, cuv('broad', [(0, 0), (1, 0), (1, 1), (0, 1)]), [nrm((v - [0, R * .2, 0]) + [0, .4, 0]) for v in P], hx('#9aa850') + (hx('#f3ee9c') - hx('#9aa850')) * hh[:, None], np.clip(.35 + .7 * hh, 0, 1), .4)
    return m.out()

def boulder(seed, s=(1, 1, 1), n=15, bev=.05, tint='#ffffff', sub=True):
    """Convex, chunky, bevelled stone: hull of random points."""
    r = np.random.default_rng(seed); p = nrm(r.normal(size=(n, 3))) * r.uniform(.8, 1.0, (n, 1)); p[:, 1] = np.where(p[:, 1] < -.35, -.35, p[:, 1]); p = p * np.asarray(s)
    bm = bmesh.new(); vs = [bm.verts.new(x) for x in p]; bmesh.ops.convex_hull(bm, input=vs); bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
    bmesh.ops.dissolve_limit(bm, angle_limit=.22, verts=bm.verts, edges=bm.edges); bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bev * min(s), segments=1, affect='EDGES', profile=.5); bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.verts.ensure_lookup_table(); V = np.array([v.co[:] for v in bm.verts]); F = [tuple(v.index for v in f.verts) for f in bm.faces]; areas = np.array([f.calc_area() for f in bm.faces]); bm.free()
    m = Mesh(); big = [f for f, a in zip(F, areas) if a > bev * min(s) * .55]; small = [f for f, a in zip(F, areas) if a <= bev * min(s) * .55]
    g = lambda V: .80 + .28 * ss(-.3 * s[1], .8 * s[1], V[:, 1])
    m.add((V, F), tint, layer=ROCK, uvs=.42, ang=26, grad=g); return m

def rockpile(seed, S):
    r = np.random.default_rng(seed); m = Mesh(); m.merge(boulder(seed, (S, S * .95, S * .85), 16, .06), t=(0, S * .22, 0))
    for i in range(4):
        a = i * 1.6 + r.uniform(-.4, .4); q = S * r.uniform(.28, .58); m.merge(boulder(seed * 7 + i, (q * 1.1, q * .85, q), 12, .07), t=(np.cos(a) * S * .95, q * .2, np.sin(a) * S * .9), R=ry(r.uniform(0, 6)))
    return m

def main():
    o = {}
    for i in range(3): o[f'tree_{i}'] = pack(broadleaf(20 + i, [5.6, 6.3, 5.0][i])); o[f'tree_{i}_far'] = pack(broadleaf(20 + i, [5.6, 6.3, 5.0][i], True))
    for i in range(2): o[f'pine_{i}'] = pack(pine(30 + i, [6.8, 5.6][i])); o[f'pine_{i}_far'] = pack(pine(30 + i, [6.8, 5.6][i], True))
    o['tuft'] = pack(cross('tuft', .95, .62, 2)); o['tuft_tall'] = pack(cross('tuft', 1.1, 1.05, 3, '#f4eab0')); o['flowers'] = pack(clump('flower')); o['reeds'] = pack(cross('tuft', 1.0, 1.55, 3, '#c9d28c'))
    o['wheat'] = pack(cross('tuft', .8, 1.0, 2, '#ffd98a')); o['bush_0'] = pack(bush(3)); o['bush_1'] = pack(bush(4, .6))
    for i in range(3): o[f'rock_{i}'] = pack(boulder(50 + i, [(1, .8, .9), (1.2, .65, .8), (.8, .9, .8)][i]).build(rays=32, floor=True))
    for i in range(3): o[f'pile_{i}'] = pack(rockpile(70 + i, [1.9, 2.4, 1.5][i]).build(rays=32, floor=True))
    json.dump(o, open('build/m_nature.json', 'w'))
    for k, v in o.items(): print(k, len(base64.b64decode(v['I'])) // 12, end='  ')
if __name__ == "__main__": main()
