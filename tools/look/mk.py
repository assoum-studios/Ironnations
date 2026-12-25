"""Iron Nations look kit: a tiny mesh maker (numpy) for units, buildings and props.
Everything is modelled in code. Y is up, +Z is the front, metres."""
import numpy as np, json, base64
import bpy
from mathutils.bvhtree import BVHTree
from mathutils import Vector

def hx(h):
    h = h.lstrip('#'); return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)])

def V3(*a): return np.array(a, float)
def nrm(v):
    v = np.asarray(v, float); return v / (np.linalg.norm(v, axis=-1, keepdims=True) + 1e-12)

def rx(a): c, s = np.cos(a), np.sin(a); return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])
def ry(a): c, s = np.cos(a), np.sin(a); return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])
def rz(a): c, s = np.cos(a), np.sin(a); return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])
def eul(x=0, y=0, z=0): return ry(y) @ rx(x) @ rz(z)
def D(a): return np.deg2rad(a)

def frame(d, up=(0, 1, 0)):
    """Rotation whose +Y axis is d; +Z leans to up."""
    y = nrm(d); u = np.asarray(up, float)
    if abs(np.dot(y, nrm(u))) > .97: u = V3(0, 0, 1) if abs(y[2]) < .9 else V3(1, 0, 0)
    x = nrm(np.cross(y, u)); z = np.cross(x, y)
    return np.stack([x, y, z], 1)

# --- primitive shapes: each returns (V, F) with F a list of polygons ---------------
def ring(c, rx_, rz_, n, R=None, p=2.0, ph=0.0):
    a = np.arange(n) * 2 * np.pi / n + ph
    s, co = np.sin(a), np.cos(a)
    f = lambda t: np.sign(t) * np.abs(t) ** (2 / p)
    P = np.stack([f(s) * rx_, 0 * a, f(co) * rz_], 1)
    if R is not None: P = P @ np.asarray(R).T
    return P + np.asarray(c, float)

def loft(rings, cap0=True, cap1=True, closed=True):
    n = len(rings[0]); V = np.concatenate(rings); F = []
    for k in range(len(rings) - 1):
        for i in range(n if closed else n - 1):
            j = (i + 1) % n
            F.append((k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i))
    if cap0: F.append(tuple(range(n))[::-1])
    if cap1: F.append(tuple((len(rings) - 1) * n + i for i in range(n)))
    return V, F

def lathe(prof, n, c=(0, 0, 0), R=None, cap0=True, cap1=True, ph=0.0, sx=1, sz=1):
    """prof: [(radius, y)] bottom to top."""
    V, F = loft([ring((0, y, 0), max(r, 1e-4) * sx, max(r, 1e-4) * sz, n, ph=ph) for r, y in prof], cap0, cap1)
    if R is not None: V = V @ np.asarray(R).T
    return V + np.asarray(c, float), F

def tube(pts, rad, n, cap=True, up=(0, 0, 1), ph=0.0):
    """rad: list of r or (r_side, r_up)."""
    pts = [np.asarray(p, float) for p in pts]; rings = []
    for i, p in enumerate(pts):
        d = pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]
        r = rad[i] if isinstance(rad, list) else rad
        if not isinstance(r, (list, tuple)): r = (r, r)
        rings.append(ring(p, r[0], r[1], n, frame(d, up), ph=ph))
    return loft(rings, cap, cap)

def ball(c, r, n=8, m=5, R=None):
    r = np.broadcast_to(np.asarray(r, float), 3)
    rs = [ring((0, -np.cos(np.pi * (k + .0) / m) , 0), max(np.sin(np.pi * k / m), .02), max(np.sin(np.pi * k / m), .02), n) for k in range(m + 1)]
    V, F = loft(rs)
    V = V * r
    if R is not None: V = V @ np.asarray(R).T
    return V + np.asarray(c, float), F

def box(c, s, R=None, taper=(1, 1)):
    """c = centre, taper scales the top face."""
    h = np.asarray(s, float) / 2
    V = np.array([[x * h[0] * (taper[0] if y > 0 else 1), y * h[1], z * h[2] * (taper[1] if y > 0 else 1)] for y in (-1, 1) for x, z in ((-1, -1), (1, -1), (1, 1), (-1, 1))], float)
    F = [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]
    if R is not None: V = V @ np.asarray(R).T
    return V + np.asarray(c, float), F

def bbox(c, s, b=.02, R=None):
    """Box with bevelled edges."""
    h = np.asarray(s, float) / 2; b = min(b, *(h * .9))
    V = []; 
    lv = [(-h[1], b), (-h[1] + b, 0), (h[1] - b, 0), (h[1], b)]
    rings = []
    for y, ins in lv:
        X, Z = h[0] - ins, h[2] - ins; k = b * .999 if ins == 0 else b * .4
        rings.append(np.array([(-X + k, y, -Z), (X - k, y, -Z), (X, y, -Z + k), (X, y, Z - k), (X - k, y, Z), (-X + k, y, Z), (-X, y, Z - k), (-X, y, -Z + k)], float))
    V, F = loft([r[::-1] for r in rings])
    if R is not None: V = V @ np.asarray(R).T
    return V + np.asarray(c, float), F

def sheet(grid, thick=0.0, normal=None):
    """grid: (a, b, 3) points; two-sided by a small thickness."""
    g = np.asarray(grid, float); a, b = g.shape[:2]
    F = [(i * b + j, i * b + j + 1, (i + 1) * b + j + 1, (i + 1) * b + j) for i in range(a - 1) for j in range(b - 1)]
    V = g.reshape(-1, 3)
    V2 = V + (np.asarray(normal, float) * thick if normal is not None else 0)
    F2 = [tuple(x + len(V) for x in f[::-1]) for f in F]
    return np.concatenate([V, V2]), F + F2

def poly(pts, n, thick):
    """Extruded flat outline; pts (k,3) counter-clockwise seen from +n."""
    P = np.asarray(pts, float); n = np.asarray(n, float); k = len(P)
    V = np.concatenate([P + n * thick / 2, P - n * thick / 2])
    F = [tuple(range(k)), tuple(range(k, 2 * k))[::-1]] + [(i, i + k, (i + 1) % k + k, (i + 1) % k) for i in range(k)]
    return V, F

class Mesh:
    def __init__(s): s.parts = []; s.nb = 0
    def add(s, vf, col='#ffffff', team=0.0, metal=0.0, rough=.85, bone=0, layer=-1, uv=None, uvs=1.0, ang=50, ao=0, wind=0.0, grad=None):
        """bone: int, or f(V)->(idx(n,4), w(n,4)). uv: None=box mapping in metres*uvs, or (n,2) array per vertex.
        ao: occlusion group; grad: f(V)->n multiplier on colour."""
        V, F = vf; V = np.asarray(V, float)
        c = np.broadcast_to(hx(col) if isinstance(col, str) else np.asarray(col, float), (len(V), 3)).copy()
        if grad is not None: c = c * np.asarray(grad(V)).reshape(-1, 1)
        s.parts.append(dict(V=V, F=F, C=c, team=team, metal=metal, rough=rough, bone=bone, layer=layer, uv=uv, uvs=uvs, ang=ang, ao=ao, wind=wind))
        return s
    def xf(s, R=None, t=(0, 0, 0), start=0, sc=1.0):
        for p in s.parts[start:]:
            v = p['V'] * sc
            p['V'] = (v if R is None else v @ np.asarray(R).T) + np.asarray(t, float)
        return s
    def merge(s, o, R=None, t=(0, 0, 0), sc=1.0):
        for p in o.parts:
            q = dict(p); v = q['V'] * sc
            q['V'] = (v if R is None else v @ np.asarray(R).T) + np.asarray(t, float); s.parts.append(q)
        return s
    def tris(s): return sum(sum(len(f) - 2 for f in p['F']) for p in s.parts)

    def build(s, ao=True, rays=40, reach=.6, floor=False, sky=.35):
        out = {k: [] for k in ('P', 'N', 'C', 'A', 'U', 'U2', 'B', 'W', 'I')}; base = 0
        groups = {}
        for p in s.parts:
            V, F = p['V'], p['F']
            T = []; 
            for f in F:
                for i in range(1, len(f) - 1): T.append((f[0], f[i], f[i + 1]))
            T = np.array(T); a, b, c = V[T[:, 0]], V[T[:, 1]], V[T[:, 2]]
            fn = np.cross(b - a, c - a); ar = np.linalg.norm(fn, axis=1); ok = ar > 1e-10
            T, fn, ar = T[ok], fn[ok], ar[ok]; un = fn / ar[:, None]
            key = np.round(V * 2e4).astype(np.int64); _, wid = np.unique(key, axis=0, return_inverse=True); wid = wid.reshape(-1)
            ct = np.cos(D(p['ang'])); inc = {}
            for ti, t in enumerate(T):
                for v in t: inc.setdefault(wid[v], []).append(ti)
            dic = {}; P = []; Nn = []; src = []; I = []
            for ti, t in enumerate(T):
                for v in t:
                    L = inc[wid[v]]; m = [q for q in L if un[q] @ un[ti] > ct]
                    n = nrm((fn[m]).sum(0)); bx = int(np.argmax(np.abs(un[ti]))) if p['uv'] is None and p['layer'] >= 0 else 0
                    k = (v, bx, tuple(np.round(n, 2)))
                    if k not in dic:
                        dic[k] = len(P); P.append(V[v]); Nn.append(n); src.append((v, bx))
                    I.append(dic[k])
            P = np.array(P); Nn = np.array(Nn); sv = np.array([q[0] for q in src]); bx = np.array([q[1] for q in src]); n = len(P)
            if p['uv'] is not None: U = np.asarray(p['uv'], float)[sv]
            else:
                U = np.where(bx[:, None] == 0, P[:, [2, 1]], np.where(bx[:, None] == 1, P[:, [0, 2]], P[:, [0, 1]])) * p['uvs']; U = U * [1, -1]
            if callable(p['bone']): bi, bw = p['bone'](P)
            else: bi = np.tile([p['bone'], 0, 0, 0], (n, 1)); bw = np.tile([1., 0, 0, 0], (n, 1))
            I = np.array(I).reshape(-1, 3)
            groups.setdefault(p['ao'], []).append((P, I, len(out['P']), Nn))
            out['P'].append(P); out['N'].append(Nn); out['C'].append(p['C'][sv]); out['A'].append(np.full(n, float(p['team'])))
            out['U'].append(U); w = p['wind'](P) if callable(p['wind']) else np.full(n, float(p['wind']))
            out['U2'].append(np.stack([np.full(n, float(p['metal'])), np.full(n, float(p['rough'])), np.ones(n), np.full(n, float(p['layer'])), w], 1))
            out['B'].append(bi); out['W'].append(bw); out['I'].append(I + base); base += n
        if ao:
            r = np.random.default_rng(0)
            dirs = nrm(r.normal(size=(rays, 3)))
            for g, L in groups.items():
                vs = []; fs = []; o = 0
                for P, I, _, _ in L: vs += [Vector(x) for x in P]; fs += [tuple(int(q) + o for q in t) for t in I]; o += len(P)
                if floor:
                    vs += [Vector(x) for x in ((-99, -.01, -99), (99, -.01, -99), (99, -.01, 99), (-99, -.01, 99))]; fs += [(o, o + 1, o + 2), (o, o + 2, o + 3)]
                bvh = BVHTree.FromPolygons(vs, fs)
                for P, I, k, Nn in L:
                    val = np.zeros(len(P))
                    for i in range(len(P)):
                        d = dirs * np.sign(dirs @ Nn[i])[:, None]; d = nrm(d + Nn[i] * .6)
                        org = Vector(P[i] + Nn[i] * .008); h = 0.
                        for q in d:
                            hit = bvh.ray_cast(org, Vector(q), reach)
                            if hit[0] is not None: h += 1 - (hit[3] / reach) ** 1.0 * .7
                        val[i] = 1 - h / rays
                    out['U2'][k][:, 2] = np.clip(val, .12, 1)
        return {k: np.concatenate(v) for k, v in out.items()}

def pack(d):
    def b(x, t): return base64.b64encode(np.ascontiguousarray(x, t).tobytes()).decode()
    return dict(n=len(d['P']), P=b(d['P'], '<f4'), N=b(d['N'], '<f4'), C=b(np.concatenate([d['C'], d['A'][:, None]], 1), '<f4'), U=b(d['U'], '<f4'),
                M=b(d['U2'], '<f4'), B=b(d['B'], '<f4'), W=b(d['W'], '<f4'), I=b(d['I'][:, [0, 2, 1]], '<i4'))
