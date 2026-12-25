"""Iron Nations look kit: soldiers, workers, cavalry, General and catapult.
Models, skeleton and animation are all made here in code.
  python tools/look/units.py  -> build/units.json (read by tools/look/import_look.gd)"""
import sys, os, json
import numpy as np
from mk import *

FPS = 15.0
pi = np.pi
SKIN, MAIL, STEEL, DSTEEL, LEATH, DLEATH, CREAM, GOLD, WOOD, DWOOD, HAIR = '#dba17a', '#8b9199', '#c3cad3', '#7f868f', '#80532f', '#4f3420', '#dccba4', '#e0ad3e', '#8f6539', '#5b3f26', '#4a3020'

# --- skeleton ---------------------------------------------------------------------
BN = ['root', 'hips', 'spine', 'chest', 'head', 'uaL', 'faL', 'haL', 'uaR', 'faR', 'haR', 'thL', 'shL', 'ftL', 'thR', 'shR', 'ftR', 'cape', 'cape2', 'wR', 'wL']
B = {n: i for i, n in enumerate(BN)}
SX, SY = .225, 1.43
REST = {'root': (0, 0, 0), 'hips': (0, .95, 0), 'spine': (0, 1.08, 0), 'chest': (0, 1.26, 0), 'head': (0, 1.52, .01),
        'uaL': (SX, SY, 0), 'faL': (SX, SY - .27, 0), 'haL': (SX, SY - .52, 0), 'uaR': (-SX, SY, 0), 'faR': (-SX, SY - .27, 0), 'haR': (-SX, SY - .52, 0),
        'thL': (.095, .93, 0), 'shL': (.095, .51, 0), 'ftL': (.095, .09, 0), 'thR': (-.095, .93, 0), 'shR': (-.095, .51, 0), 'ftR': (-.095, .09, 0),
        'cape': (0, 1.42, -.13), 'cape2': (0, .98, -.2), 'wR': (0, 0, 0), 'wL': (0, 0, 0)}
UA, FA, TH, SH = .27, .25, .42, .42

def weights(pairs):
    """pairs: f(V)-> list of (bone, weight array)."""
    def f(V):
        L = pairs(V); n = len(V); I = np.zeros((n, 4)); W = np.zeros((n, 4))
        for k, (b, w) in enumerate(L): I[:, k] = b; W[:, k] = np.maximum(w, 0)
        W /= W.sum(1, keepdims=True) + 1e-9
        return I, W
    return f
def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def limb(b0, b1, y, s=.05): return weights(lambda V: [(b0, ss(y - s, y + s, V[:, 1])), (b1, 1 - ss(y - s, y + s, V[:, 1]))])
def torso_w(V):
    y = V[:, 1]; c = ss(1.12, 1.26, y); h = 1 - ss(.96, 1.10, y); return [(B['chest'], c), (B['hips'], h), (B['spine'], np.maximum(0, 1 - c - h) + 1e-3)]
def skirt_w(V):
    y = V[:, 1]; d = 1 - ss(.62, .98, y); l = ss(-.12, .12, V[:, 0]); return [(B['hips'], 1 - d * .8), (B['thL'], d * .8 * l), (B['thR'], d * .8 * (1 - l))]

def human(m, c, q=1):
    """c: look options. q: 1 full detail, 0 far-away version."""
    n = 10 if q else 6; k = 6 if q else 4; ao = c.get('ao', 0)
    g = lambda lo, hi, y0, y1: (lambda V: lo + (hi - lo) * ss(y0, y1, V[:, 1]))
    A = lambda *a, **kw: m.add(*a, ao=ao, **kw)
    body, bt = c.get('body', '#ffffff'), c.get('body_t', 1)
    arm, at = c.get('arm', body), c.get('arm_t', bt); leg = c.get('leg', '#6b5236'); am = c.get('arm_m', 0)
    bk = c.get('bulk', 1.0)
    # torso
    prof = [(.90, .155, .115), (1.02, .150, .112), (1.12, .158, .118), (1.28, .195, .135), (1.40, .205, .125), (1.47, .13, .09), (1.51, .07, .07)]
    A(loft([ring((0, y, .0), a * bk, b * bk, n) for y, a, b in prof]), body, bt, c.get('body_m', 0), c.get('body_r', .85), bone=weights(torso_w), ang=80, grad=g(.82, 1.05, 1.0, 1.4))
    if c.get('skirt', 1):
        lo = c.get('skirt_lo', .60); fl = c.get('flare', 1.0)
        rs = [ring((0, 1.04, 0), .158 * bk, .122 * bk, n), ring((0, .88, 0), .19 * bk * fl, .16 * bk * fl, n), ring((0, lo, 0), .225 * bk * fl, .205 * bk * fl, n)]
        if q:
            z = np.arange(n) % 2; rs[2] = rs[2] * np.where(z[:, None] == 0, 1.06, .92) * [1, 0, 1] + [0, lo, 0]
        V, F = loft(rs, False, False)
        A((V, F + [f[::-1] for f in F]), c.get('skirt_c', body), c.get('skirt_t', bt), c.get('skirt_m', 0), bone=weights(skirt_w), ang=70, grad=g(.72, 1.0, lo, 1.0))
        if c.get('hem') and q: A(loft([rs[2] * [1.03, 1, 1.03] + [0, .045, 0], rs[2] * [1.05, 1, 1.05] - [0, .012, 0]], False, False), c['hem'], 0, .4, .5, bone=weights(skirt_w))
    # belt
    if q: A(loft([ring((0, y, 0), .166 * bk * s, .128 * bk * s, n) for y, s in ((1.0, 1), (1.01, 1.05), (1.06, 1.05), (1.07, 1))], False, False), c.get('belt', DLEATH), 0, bone=weights(torso_w)); A(box((0, 1.035, .137 * bk), (.06, .055, .02)), GOLD, 0, .7, .4, bone=B['hips'])
    # legs and boots
    for s, S in ((1, 'L'), (-1, 'R')):
        x = .095 * s; w = limb(B['th' + S], B['sh' + S], .51)
        A(loft([ring((x, y, z), r, r, k) for y, r, z in ((.92, .092, 0), (.70, .085, 0), (.51, .066, .005), (.40, .068, -.008), (.12, .050, 0))][::-1]), leg, c.get('leg_t', 0), c.get('leg_m', 0), bone=w, ang=80)
        bt_ = c.get('boot', DLEATH)
        A(loft([ring((x, y, z), a, b, k) for y, a, b, z in ((.0, .058, .125, .045), (.06, .060, .115, .04), (.12, .062, .070, 0), (.34, .080, .082, -.005))]), bt_, 0, c.get('boot_m', 0), bone=limb(B['sh' + S], B['ft' + S], .10, .04), ang=70)
        if c.get('knee') and q: A(ball((x, .52, .035), (.062, .062, .055), 6, 4), STEEL, 0, .8, .35, bone=B['sh' + S])
        # arms
        x = SX * s; w = limb(B['ua' + S], B['fa' + S], SY - .27)
        A(loft([ring((x, y, 0), r, r, k) for y, r in ((SY + .055, .035), (SY + .01, .078), (SY - .12, .070), (SY - .27, .055), (SY - .40, .050), (SY - .49, .040))][::-1]), arm, at, am, c.get('arm_r', .85), bone=w, ang=80)
        A(loft([ring((x, y, 0), r, r, k) for y, r in ((SY - .33, .062), (SY - .48, .050))][::-1]), c.get('cuff', LEATH), 0, c.get('cuff_m', 0), .5 if c.get('cuff_m') else .8, bone=B['fa' + S])
        A(ball((x, SY - .545, .005), (.045, .058, .052), k, 4), c.get('glove', SKIN), 0, bone=B['ha' + S])
        if c.get('pauldron'):
            A(lathe([(.105, -.10), (.112, -.05), (.095, .03), (.045, .075)], n if q else 5, (x + .012 * s, SY + .01, 0), rz(-.30 * s), False), c['pauldron'], c.get('paul_t', 0), .85 * (1 - c.get('paul_t', 0)), .35, bone=B['ua' + S], ang=60)
    # head
    A(lathe([(.058, 1.46), (.055, 1.56)], k), c.get('neck', SKIN), 0, bone=B['head'])
    A(loft([ring((0, y, z), a, b, n) for y, a, b, z in ((1.545, .060, .062, .022), (1.59, .088, .098, .012), (1.66, .102, .112, .006), (1.73, .100, .110, 0), (1.79, .075, .082, 0), (1.815, .03, .03, 0))]), SKIN, 0, bone=B['head'], ang=80)
    if q: A(ball((0, 1.655, .118), (.017, .024, .02), 5, 3), SKIN, 0, bone=B['head'])
    if c.get('beard') and q: A(loft([ring((0, y, z), a, b, n) for y, a, b, z in ((1.53, .035, .035, .075), (1.565, .075, .070, .048), (1.625, .096, .085, .034))]), HAIR, 0, bone=B['head'])
    helm(m, c, q, n, A)
    if c.get('cape'):
        G = []; 
        for y, w_, z in ((1.45, .17, -.095), (1.28, .22, -.165), (1.0, .26, -.215), (.75, .29, -.25), (c.get('cape_lo', .48), .31, -.27)):
            nx = 5 if q else 3
            G.append([(x * w_, y - (.03 * (1 - x * x) if y > 1.4 else 0), z + .05 * x * x + (.028 * (i % 2) if q and y < 1.3 else 0)) for i, x in enumerate(np.linspace(-1, 1, nx))])
        cw = weights(lambda V: [(B['chest'], ss(1.25, 1.42, V[:, 1])), (B['cape'], ss(.75, 1.1, V[:, 1]) * (1 - ss(1.25, 1.42, V[:, 1])) + 1e-3), (B['cape2'], 1 - ss(.75, 1.1, V[:, 1]))])
        A(sheet(np.array(G)[:, ::-1], .02, (0, 0, -1)), c['cape'], c.get('cape_t', 1), bone=cw, ang=80, grad=g(.72, 1.05, .5, 1.4))
    if c.get('basket'):
        A(lathe([(.10, -.17), (.135, .12), (.145, .14), (.13, .16)], n, (0, 1.24, -.24)), '#b98d4e', 0, bone=B['chest'])
        if q:
            for i in range(3): A(ball((-.06 + .06 * i, 1.41, -.24 + .02 * i), .055, 5, 3), ['#d9b04a', '#c8973a', '#e3c062'][i], 0, bone=B['chest'])
    if c.get('quiver'):
        R = rz(.5); A(lathe([(.05, -.24), (.06, .16)], 6, (.02, 1.26, -.17), R), LEATH, 0, bone=B['chest'])
        if q:
            for i in range(4): A(box(R @ V3(-.03 + .02 * i, .22, 0) + [.02, 1.26, -.17 + .02 * (i % 2)], (.02, .12, .02), R), ['#ffffff', CREAM][i % 2], i % 2, bone=B['chest'])
    if c.get('scarf'): A(loft([ring((0, y, .01), a, b, n) for y, a, b in ((1.44, .125, .115), (1.50, .115, .11), (1.55, .08, .085))], False, False), '#ffffff', 1, bone=B['chest'], ang=80)
    if c.get('apron') and q: A(sheet([[(x, y, .125 + .035 * (1.1 - y) + (.015 if abs(x) < .05 else 0)) for x in (-.12, 0, .12)] for y in (.66, .95, 1.30)], .015, (0, 0, 1)), c['apron'], 0, bone=weights(lambda V: [(B['chest'], ss(1.0, 1.2, V[:, 1])), (B['hips'], 1 - ss(1.0, 1.2, V[:, 1]))]))

def plume(A, q, base, h=.2, back=.18, col='#ffffff', t=1, bone=None):
    b = V3(*base); pts = [b, b + [0, h * .7, -.02], b + [0, h, -back * .5], b + [0, h * .75, -back], b + [0, h * .1, -back * 1.45]]
    A(tube(pts, [(.018, .02), (.032, .05), (.038, .062), (.032, .055), (.010, .018)], 6 if q else 4, up=(1, 0, 0)), col, t, bone=B['head'] if bone is None else bone, ang=80)

def helm(m, c, q, n, A):
    h = c.get('helm'); b = B['head']; S = dict(metal=.85, rough=.34, bone=b)
    if h == 'nasal':       # man-at-arms: domed helm, mail coif, crest plume
        A(loft([ring((0, y, z), a, d, n) for y, a, d, z in ((1.46, .15, .13, 0), (1.54, .125, .125, -.005), (1.70, .118, .124, -.012))], False, False), MAIL, 0, .6, .5, bone=b, ang=80)
        A(lathe([(.128, 1.685), (.130, 1.70), (.124, 1.755), (.098, 1.83), (.05, 1.885), (.012, 1.91)], n, sz=1.08), STEEL, 0, **S, ang=70)
        A(lathe([(.134, 1.68), (.138, 1.70), (.133, 1.722)], n, sz=1.08, cap0=False, cap1=False), GOLD, 0, metal=.8, rough=.35, bone=b)
        if q: A(box((0, 1.655, .137), (.026, .11, .016)), STEEL, 0, **S)
        plume(A, q, (0, 1.88, .02), .15, .20)
    elif h == 'kettle':    # pikeman: broad steel hat with a team cloth band
        A(loft([ring((0, y, z), a, d, n) for y, a, d, z in ((1.47, .14, .125, 0), (1.55, .118, .12, -.006), (1.68, .112, .118, -.012))], False, False), '#ffffff', 1, bone=b, ang=80)
        A(lathe([(.205, 1.70), (.21, 1.708), (.128, 1.752), (.118, 1.80), (.088, 1.86), (.03, 1.90)], n, sz=1.05), STEEL, 0, **S, ang=50)
        A(lathe([(.133, 1.752), (.128, 1.79)], n, sz=1.05, cap0=False, cap1=False), '#ffffff', 1, bone=b)
    elif h == 'hood':      # crossbowman: deep hood with a peak
        A(loft([ring((0, y, z), a, d, n) for y, a, d, z in ((1.44, .165, .15, -.01), (1.53, .125, .128, -.018), (1.66, .128, .125, -.035), (1.76, .115, .115, -.035), (1.83, .07, .08, -.055), (1.86, .015, .02, -.10))]), '#ffffff', 1, bone=b, ang=80, grad=lambda V: .8 + .3 * ss(1.5, 1.85, V[:, 1]))
        A(loft([ring((0, y, .062), a, .052, n) for y, a in ((1.575, .05), (1.62, .078), (1.70, .078), (1.75, .055))]), SKIN, 0, bone=b, ang=80)
        if q: A(tube([(.06, 1.80, -.05), (.10, 1.90, -.12), (.10, 1.93, -.22)], [.006, .016, .004], 4), '#f2e6c8', 0, bone=b)
    elif h == 'great':     # knight: closed great helm, gold cross, big plume
        A(lathe([(.10, 1.47), (.125, 1.53), (.132, 1.62), (.134, 1.74), (.118, 1.82), (.06, 1.865), (.01, 1.875)], n, sz=1.08), STEEL, 0, **S, ang=55)
        A(box((0, 1.70, .140), (.17, .022, .018)), '#1b1d22', 0, bone=b)
        if q: A(box((0, 1.64, .146), (.022, .20, .014)), GOLD, 0, metal=.8, rough=.35, bone=b); A(lathe([(.137, 1.775), (.137, 1.80)], n, sz=1.08, cap0=False, cap1=False), GOLD, 0, metal=.8, rough=.35, bone=b)
        plume(A, q, (0, 1.85, 0), .24, .26)
    elif h == 'light':     # light rider: open helm with a tail
        A(lathe([(.125, 1.67), (.127, 1.70), (.112, 1.79), (.06, 1.87), (.015, 1.93)], n, sz=1.08), STEEL, 0, **S, ang=60)
        A(loft([ring((0, y, z), a, d, n) for y, a, d, z in ((1.47, .13, .12, -.01), (1.55, .115, .115, -.015), (1.69, .115, .118, -.018))], False, False), '#ffffff', 1, bone=b, ang=80)
        A(loft([ring((0, y, .068), a, .05, n) for y, a in ((1.58, .05), (1.62, .074), (1.69, .074))]), SKIN, 0, bone=b, ang=80)
        plume(A, q, (0, 1.90, -.01), .10, .16)
    elif h == 'crown':     # the General: gilded helm with a crown and a tall crest
        A(lathe([(.128, 1.66), (.130, 1.70), (.120, 1.78), (.08, 1.85), (.02, 1.88)], n, sz=1.08), GOLD, 0, metal=.8, rough=.3, bone=b, ang=60)
        A(loft([ring((0, y, z), a, d, n) for y, a, d, z in ((1.47, .14, .125, 0), (1.55, .12, .12, -.008), (1.68, .118, .122, -.014))], False, False), MAIL, 0, .6, .5, bone=b, ang=80)
        A(loft([ring((0, y, .068), a, .05, n) for y, a in ((1.55, .045), (1.61, .074), (1.68, .074))]), SKIN, 0, bone=b, ang=80)
        for i in range(8 if q else 5):
            a = i * 2 * pi / (8 if q else 5); A(box((np.sin(a) * .137, 1.735, np.cos(a) * .147), (.035, .085, .014), ry(a), (.2, 1)), GOLD, 0, metal=.8, rough=.3, bone=b)
        plume(A, q, (0, 1.87, .03), .24, .30)
    elif h == 'straw':     # worker: wide straw hat with a team ribbon
        A(lathe([(.275, 1.735), (.285, 1.745), (.15, 1.785), (.118, 1.80), (.108, 1.87), (.07, 1.895)], n + 2, R=rx(-.10), c=(0, .008, .17)), '#e6c878', 0, bone=b, ang=50, grad=lambda V: .85 + .2 * ss(1.72, 1.9, V[:, 1]))
        A(lathe([(.134, 1.782), (.122, 1.825)], n, R=rx(-.10), c=(0, .008, .17), cap0=False, cap1=False), '#ffffff', 1, bone=b)
        A(loft([ring((0, y, -.02), a, d, n) for y, a, d in ((1.60, .095, .098), (1.76, .108, .112))], False, False), HAIR, 0, bone=b, ang=80)

# --- things held in the hands (grip at the origin, pointing up +Y, front +Z) ------------
def sword(m, q, b, gold=True):
    A = lambda *a, **k: m.add(*a, bone=b, ao=3, **k)
    A(tube([(0, -.09, 0), (0, .07, 0)], .018, 5), DLEATH); A(ball((0, -.105, 0), .032, 5, 3), GOLD, 0, .8, .35)
    A(box((0, .085, 0), (.045, .035, .20)), GOLD, 0, .8, .35)
    V, F = poly([(0, .10, -.036), (0, .72, -.026), (0, .86, 0), (0, .72, .026), (0, .10, .036)], (1, 0, 0), .018); A((V, F), '#dfe6ee', 0, .9, .22, ang=20)
def spear(m, q, b, L=2.9, lo=-.9):
    A = lambda *a, **k: m.add(*a, bone=b, ao=3, **k)
    A(tube([(0, lo, 0), (0, L + lo, 0)], .019 if q else .024, 5 if q else 4), WOOD)
    t = L + lo; V, F = lathe([(.022, t - .06), (.024, t), (.052, t + .07), (.0, t + .30)], 4, sx=1, sz=.45); A((V, F), '#dfe6ee', 0, .9, .22, ang=20)
    if q: A(tube([(0, t - .16, 0), (0, t - .06, 0)], .036, 5), '#ffffff', 1)
def heater(m, q, b, s=1.0):
    """Knight's shield, front +Z, grip at the origin."""
    A = lambda *a, **k: m.add(*a, bone=b, ao=4, **k)
    ol = [(-.21, .27), (0, .30), (.21, .27), (.225, .05), (.17, -.17), (0, -.38), (-.17, -.17), (-.225, .05)]
    P = np.array([(x * s, y * s, .085 - .5 * x * x) for x, y in ol]); In = P * [.86, .86, 1] + [0, .0, .012]
    k = len(P); c = V3(0, 0, .115)
    A((np.concatenate([In, [c]]), [(i, k, (i + 1) % k)[::-1] if False else ((i + 1) % k, i, k) for i in range(k)]), '#ffffff', 1, 0, .6, ang=80)
    A((np.concatenate([P + [0, 0, .008], In]), [((i + 1) % k, i, i + k, (i + 1) % k + k) for i in range(k)]), GOLD, 0, .8, .35, ang=30)
    A((np.concatenate([P + [0, 0, .008], [V3(0, 0, .055)]]), [(i, (i + 1) % k, k) for i in range(k)]), WOOD, 0)
    if q:  # gold cross
        A(box((0, -.02, .118), (.045 * s, .50 * s, .012)), GOLD, 0, .8, .35); A(box((0, .06, .112), (.33 * s, .045 * s, .012), None), GOLD, 0, .8, .35)
def roundshield(m, q, b, r=.27):
    A = lambda *a, **k: m.add(*a, bone=b, ao=4, **k); n = 12 if q else 7; R = rx(pi / 2)
    A(lathe([(r * .92, .05), (r * .6, .085), (.07, .10)], n, R=R, cap0=False), '#ffffff', 1, 0, .65, ang=70)
    A(lathe([(r * .92, .035), (r, .04), (r, .058), (r * .90, .062)], n, R=R, cap0=False, cap1=False), GOLD, 0, .8, .35)
    A(lathe([(r * .95, .036), (.01, .05)][::-1], n, R=R), WOOD, 0); A(ball((0, 0, .10), (.075, .075, .05), 8, 4), GOLD, 0, .8, .35)
def crossbow(m, q, b):
    """Points along +Y (shoots +Y), top is +Z."""
    A = lambda *a, **k: m.add(*a, bone=b, ao=3, **k)
    A(box((0, .16, 0), (.05, .78, .06)), WOOD); A(box((0, -.26, -.025), (.05, .16, .09)), DWOOD)
    P = [(-.36, .36, .02), (-.22, .47, .02), (0, .52, .02), (.22, .47, .02), (.36, .36, .02)]
    A(tube(P, [.014, .022, .028, .022, .014], 5), DSTEEL, 0, .7, .4)
    if q: A(tube([P[0], (0, .16, .045), P[-1]], .006, 3), CREAM); A(tube([(0, .16, .045), (0, .60, .045)], .012, 4), CREAM); A(box((0, .56, 0), (.09, .03, .03)), DSTEEL, 0, .7, .4)
def pick(m, q, b):
    A = lambda *a, **k: m.add(*a, bone=b, ao=3, **k)
    A(tube([(0, -.22, 0), (0, .62, 0)], [.019, .025], 5), WOOD)
    A(tube([(0, .52, -.27), (0, .60, -.13), (0, .62, 0), (0, .60, .13), (0, .50, .29)], [(.010, .010), (.022, .026), (.032, .04), (.022, .026), (.006, .006)], 5, up=(1, 0, 0)), '#aeb6bf', 0, .7, .4)
def sabre(m, q, b):
    A = lambda *a, **k: m.add(*a, bone=b, ao=3, **k)
    A(tube([(0, -.07, 0), (0, .06, 0)], .018, 5), DLEATH); A(box((0, .07, 0), (.05, .03, .15)), GOLD, 0, .8, .35)
    V, F = poly([(0, .08, -.02), (0, .45, -.055), (0, .80, -.02), (0, .92, .06), (0, .74, .035), (0, .45, 0), (0, .08, .025)], (1, 0, 0), .016); A((V, F), '#dfe6ee', 0, .9, .22, ang=20)
def lance(m, q, b):
    A = lambda *a, **k: m.add(*a, bone=b, ao=3, **k)
    A(tube([(0, -.75, 0), (0, -.1, 0), (0, .1, 0), (0, 2.0, 0)], [.03, .03, .035, .018], 6 if q else 4), CREAM); A(lathe([(.02, .12), (.085, .16), (.03, .34)], 7), GOLD, 0, .8, .35)
    A(lathe([(.02, 2.0), (.035, 2.04), (0, 2.22)], 4), '#dfe6ee', 0, .9, .22)
    G = [[(0, y, -.02 - x * .52) for x in (0, .33, .66, 1)] for y in (1.55, 1.75, 1.92)]; G = np.array(G); G[1, 3, 2] += .16; G[:, 1, 0] += .03; G[:, 2, 0] -= .03
    A(sheet(G, .012, (1, 0, 0)), '#ffffff', 1, ang=80)
def standard(m, q, b):
    """The General's war standard."""
    A = lambda *a, **k: m.add(*a, bone=b, ao=3, **k)
    A(tube([(0, -.55, 0), (0, 2.75, 0)], .024, 6), WOOD); A(tube([(0, 2.62, .05), (0, 2.62, -.78)], .02, 5), GOLD, 0, .8, .35)
    A(lathe([(.02, 2.72), (.06, 2.80), (.02, 2.86), (.055, 2.94), (0, 3.08)], 6), GOLD, 0, .8, .35)
    nx, ny = 6, 5; G = np.array([[(.035 * np.sin(j * 1.3 + i * .5), 2.60 - i * .24 - (0.13 * (1 - abs(j - 2.5) / 2.5) if i == ny - 1 else 0), -.03 - j * .145) for j in range(nx)] for i in range(ny)])
    A(sheet(G[::-1], .014, (1, 0, 0)), '#ffffff', 1, ang=80)
    for zc in (-.03, -.755): A(box((.008, 2.14, zc), (.03, .92, .035)), GOLD, 0, .7, .4)
    # laurel wreath, both sides
    for sx in (-1, 1):
        for i in range(12):
            a = -2.5 + i * 5.0 / 11; p = V3(.035 * sx, 2.16 + np.cos(a) * -.20, -.39 + np.sin(a) * .20)
            A(ball(p, (.012, .058, .024), 5, 3, rx(-a + (.6 if i % 2 else 1.4))), GOLD, 0, .7, .4)

# --- posing -------------------------------------------------------------------------
def ik(a, t, l1, l2, pole, rest_pole):
    a, t = np.asarray(a, float), np.asarray(t, float); d = t - a; L = np.linalg.norm(d); L2 = min(max(L, abs(l1 - l2) + .02), (l1 + l2) * .999); u = d / (L + 1e-9)
    if L > L2: t = a + u * L2
    p = np.asarray(pole, float); p = nrm(p - u * (p @ u)); x = (l1 * l1 - l2 * l2 + L2 * L2) / (2 * L2); h = np.sqrt(max(l1 * l1 - x * x, 0)); e = a + u * x + p * h
    def rot(d0, pol):
        y = -nrm(d0); z = nrm(np.asarray(pol) - y * (np.asarray(pol) @ y)); R = np.stack([np.cross(y, z), y, z], 1)
        r = V3(0, 0, 1) * rest_pole; R0 = np.stack([np.cross(V3(0, 1, 0), r), V3(0, 1, 0), r], 1); return R @ R0.T
    return e, rot(e - a, p), rot(t - e, p), t

def solve(P):
    """P: pose dict -> {bone: (R, pos)} in character space."""
    G = {}; I = np.eye(3); r = {k: V3(*v) for k, v in REST.items()}
    Rr = P.get('rootR', I); pr = V3(*P.get('root', (0, 0, 0))); G['root'] = (Rr, pr)
    def child(n, par, R): Rp, pp = G[par]; G[n] = (Rp @ R, pp + Rp @ (r[n] - r[par]))
    child('hips', 'root', P.get('hipsR', I)); G['hips'] = (G['hips'][0], G['hips'][1] + Rr @ V3(*P.get('hips', (0, 0, 0))))
    child('spine', 'hips', P.get('spineR', I)); child('chest', 'spine', P.get('chestR', I)); child('head', 'chest', P.get('headR', I))
    child('cape', 'chest', P.get('capeR', I)); child('cape2', 'cape', P.get('cape2R', I))
    Rc, pc = G['chest']; ch = lambda v: pc + Rc @ (np.asarray(v, float) - r['chest'])   # chest space given in rest coordinates
    ws = lambda v: pr + Rr @ np.asarray(v, float)
    for w in 'RL':
        if 'w' + w in P:
            pos, d, up, sp = P['w' + w]; f = frame(d, up)
            G['w' + w] = (Rc @ f, ch(pos)) if sp == 'c' else (Rr @ f, ws(pos))
        else: G['w' + w] = (I * 0, V3(0, -50, 0))
    for s, S in ((1, 'L'), (-1, 'R')):
        G['ua' + S] = (I, Rc @ (r['ua' + S] - r['chest']) + pc)
        h = P.get('ha' + S, ('c', (SX * s * 1.12, .95, .06)))
        if h[0] == 'w': Rw, pw = G[h[1]]; t = pw + Rw @ V3(*h[2])
        elif h[0] == 'c': t = ch(h[1])
        else: t = ws(h[1])
        pole = Rc @ V3(*P.get('pole' + S, (s * .55, -.25, -1)))
        e, R1, R2, t2 = ik(G['ua' + S][1], t, UA, FA, pole, -1)
        G['ua' + S] = (R1, G['ua' + S][1]); G['fa' + S] = (R2, e); G['ha' + S] = (R2, t2)
        hp = G['hips'][1] + G['hips'][0] @ (r['th' + S] - r['hips'])
        f = P.get('ft' + S, ((.095 * s, .09, 0), 0)); t = ws(f[0]) if len(f) < 3 else hp + G['hips'][0] @ V3(*f[0])
        kp = (G['hips'][0] if len(f) >= 3 else Rr) @ V3(*P.get('knee' + S, (s * .12, 0, 1)))
        e, R1, R2, t2 = ik(hp, t, TH, SH, kp, 1); G['th' + S] = (R1, hp); G['sh' + S] = (R2, e)
        G['ft' + S] = (Rr @ ry(f[1][1] if isinstance(f[1], tuple) else s * .15) @ rx(f[1][0] if isinstance(f[1], tuple) else f[1]), t2)
    return G

def rows_of(G, names=BN, rest=REST, off=None):
    out = np.zeros((len(names), 3, 4))
    for i, n in enumerate(names):
        R, p = G[n]; h = V3(*rest[n]); o = p - R @ h; Ra = R
        if off is not None: o = off[0] @ o + off[1]; Ra = off[0] @ R
        out[i, :, :3] = Ra; out[i, :, 3] = o
    return out

def keys(t, ks, ease=True):
    """ks: [(time, tuple of numbers)] -> interpolated array."""
    ts = [k[0] for k in ks]; 
    if t <= ts[0]: return np.asarray(ks[0][1], float)
    for (a, x), (b, y) in zip(ks, ks[1:]):
        if t <= b:
            f = (t - a) / max(b - a, 1e-6); f = f * f * (3 - 2 * f) if ease else f; return np.asarray(x, float) * (1 - f) + np.asarray(y, float) * f
    return np.asarray(ks[-1][1], float)

def gait(P, ph, half, lift, st, knee=0, w=.095, lean=0):
    for s, S, o in ((1, 'L', 0), (-1, 'R', .5)):
        f = (ph + o) % 1
        if f < st: u = f / st; z = half - 2 * half * u; y = .09 + .05 * ss(.7, 1, u); p = .5 * ss(.65, 1, u) - .15 * (1 - ss(0, .2, u))
        else: u = (f - st) / (1 - st); e = u * u * (3 - 2 * u); z = -half + 2 * half * e; y = .09 + lift * np.sin(pi * u) ** 1.0 + .05 * (1 - u) * (1 - u); p = .9 * (1 - u) * (1 - u) + .25 * np.sin(pi * u) - .15 * u
        P['ft' + S] = ((w * s, y, z), p)

STYLE = {}
def base_pose(st, breath=0.0):
    """Ready stance per fighting style."""
    P = {'spineR': rx(.03 + .012 * breath), 'chestR': rx(.0 + .02 * breath), 'ftL': ((.13, .09, .13), 0), 'ftR': ((-.13, .09, -.12), (0, -.5)), 'hips': (0, -.035, 0)}
    if st == 'sword': P.update(wR=((-.33, 1.05 + .01 * breath, .20), (-.12, .85, .50), (0, 0, 1), 'c'), haR=('w', 'wR', (0, 0, 0)), wL=((.20, 1.20 + .008 * breath, .27), (.0, 1, .05), (.25, 0, 1), 'c'), haL=('w', 'wL', (0, 0, -.0)))
    if st == 'pike': P.update(wR=((-.24, 1.02, .10), (.06, .97, .20), (0, 0, 1), 'c'), haR=('w', 'wR', (0, 0, 0)), haL=('w', 'wR', (0, .32, 0)), chestR=ry(-.25) @ rx(.02 * breath))
    if st == 'pikes': P.update(wR=((-.30, 1.12, .12), (-.05, .95, .28), (0, 0, 1), 'c'), haR=('w', 'wR', (0, 0, 0)), wL=((.23, 1.18, .22), (0, 1, .05), (.35, 0, 1), 'c'), haL=('w', 'wL', (0, 0, 0)))
    if st == 'xbow': P.update(wR=((-.10, 1.18, .24), (.45, .10, .9), (0, 1, 0), 'c'), haR=('w', 'wR', (0, -.10, -.05)), haL=('w', 'wR', (0, .26, -.05)), chestR=ry(-.2) @ rx(.02 * breath))
    if st == 'tool': P.update(wR=((-.24, 1.30, .03), (.05, .55, -.8), (0, 1, 0), 'c'), haR=('w', 'wR', (0, -.10, 0)), haL=('c', (.27, .96, .06)))
    return P

def clip(name, st, i, n):
    f = i / n; T = f; w2 = 2 * pi * f
    if name == 'idle':
        b = np.sin(w2 * 2); P = base_pose(st, b); P['headR'] = ry(.35 * np.sin(w2) * ss(0, .3, abs(np.sin(w2)))); P['capeR'] = rx(.05 + .03 * np.sin(w2 * 2)); P['hips'] = (.012 * np.sin(w2), -.035 + .004 * b, 0); return P
    if name in ('walk', 'run'):
        run = name == 'run'; P = base_pose(st); half, lift, sf, bob, lean = (.44, .22, .40, .035, .20) if run else (.33, .10, .58, .018, .06)
        gait(P, T, half, lift, sf); P['hips'] = (0, (-.06 if run else -.03) + bob * np.cos(2 * w2 + (.6 if run else 0)), 0); tw = (.16 if run else .10) * np.sin(w2 + .6)
        P['hipsR'] = rx(lean * .5) @ ry(tw); P['spineR'] = rx(lean * .4); P['chestR'] = ry(-tw * 1.6 + (-.25 if st in ('pike', 'xbow') else 0)); P['headR'] = rx(-lean * .7) @ ry(tw * .6)
        P['capeR'] = rx((.55 if run else .2) + .10 * np.sin(2 * w2)); P['cape2R'] = rx((.35 if run else .1) + .18 * np.sin(2 * w2 - 1)); P['kneeL'] = P['kneeR'] = (0, 0, 1)
        sw = np.sin(w2 + .6)
        if st == 'sword': P['wR'] = ((-.33, 1.03 + .02 * sw, .12 + .12 * sw), (-.2, .9, .35 + .1 * sw), (0, 0, 1), 'c'); P['wL'] = ((.22, 1.17, .25 - .05 * sw), (.05, 1, .1), (.5, 0, 1), 'c')
        if st == 'pikes': P['wR'] = ((-.30, 1.08, .10 + .08 * sw), (-.02, .80, .60), (0, 0, 1), 'c'); P['wL'] = ((.23, 1.15, .24 - .04 * sw), (.05, 1, .1), (.5, 0, 1), 'c')
        if st == 'pike': P['wR'] = ((-.25, .98, .08 + .04 * sw), (.04, .72, .72), (0, 1, 0), 'c')
        if st == 'xbow': P['wR'] = ((-.12, 1.10, .22), (.75, .45, .45), (0, 1, 0), 'c')
        if st == 'tool': P['haL'] = ('c', (.27, 1.0, .06 - .26 * sw))
        return P
    if name == 'attack' and st == 'sword':     # hits early, then recovers
        P = base_pose(st); K = lambda *k: keys(T, k)
        pos = K((0, (-.30, 1.55, -.05)), (.14, (-.05, 1.30, .42)), (.24, (.10, 1.02, .36)), (.40, (.02, 1.0, .30)), (.70, (-.33, 1.05, .20)), (.90, (-.32, 1.40, .0)), (1, (-.30, 1.55, -.05)))
        d = K((0, (-.25, .75, -.65)), (.14, (.15, .45, .95)), (.24, (.65, -.35, .7)), (.40, (.7, -.3, .6)), (.70, (-.12, .85, .5)), (.90, (-.2, .9, -.3)), (1, (-.25, .75, -.65)))
        tw = K((0, (-.45,)), (.18, (.45,)), (.45, (.35,)), (.8, (-.1,)), (1, (-.45,)))[0]; ln = K((0, (-.05,)), (.18, (.28,)), (.6, (.08,)), (1, (-.05,)))[0]
        P.update(wR=(pos, d, (0, .3, 1), 'c'), spineR=rx(ln) @ ry(tw * .4), chestR=ry(tw * .6), hips=(0, -.06, .10 * ss(0, .18, T) * (1 - ss(.5, 1, T))), headR=ry(-tw * .7), ftL=((.12, .09, .28), 0), ftR=((-.13, .09, -.22), (.25, -.5)), capeR=rx(.15 + .2 * np.sin(w2)))
        P['wL'] = ((.24, 1.20, .24 - .12 * ss(0, .2, T) * (1 - ss(.5, .9, T))), (0, 1, .05), (.3, 0, 1), 'c'); return P
    if name == 'attack' and st in ('pike', 'pikes'):
        P = base_pose(st); K = lambda *k: keys(T, k); z = K((0, (-.16,)), (.14, (.44,)), (.30, (.40,)), (.65, (-.02,)), (1, (-.16,)))[0]; ln = K((0, (-.02,)), (.14, (.26,)), (.35, (.22,)), (.8, (0,)), (1, (-.02,)))[0]; tw = K((0, (-.35,)), (.14, (.30,)), (.35, (.25,)), (1, (-.35,)))[0]
        P.update(wR=((-.24, 1.20, z), (.10, -.03, 1), (0, 1, 0), 'c'), spineR=rx(ln) @ ry(tw * .3), chestR=ry(tw * .7), headR=ry(-tw * .7), hips=(0, -.07, .12 * ss(0, .14, T) * (1 - ss(.4, .8, T))), ftL=((.12, .09, .30), 0), ftR=((-.13, .09, -.25), (.25, -.5)))
        if st == 'pike': P['haL'] = ('w', 'wR', (0, .42, 0))
        else: P['wL'] = ((.22, 1.18, .24), (0, 1, .05), (.4, 0, 1), 'c')
        return P
    if name == 'shoot':
        P = base_pose(st); K = lambda *k: keys(T, k); kick = K((0, (0,)), (.04, (1,)), (.16, (0,)), (1, (0,)))[0]; dn = K((0, (0,)), (.18, (0,)), (.32, (1,)), (.62, (1,)), (.82, (0,)), (1, (0,)))[0]; pull = K((0, (0,)), (.36, (0,)), (.52, (1,)), (.62, (.2,)), (1, (0,)))[0]
        pos = V3(-.07, 1.42, .16 - .07 * kick) * (1 - dn) + V3(-.06, 1.08, .20) * dn; d = nrm(V3(.10, .02 + .20 * kick, 1) * (1 - dn) + V3(.05, -.75, .55) * dn)
        P.update(wR=(pos, d, (0, 1, 0), 'c'), haR=('w', 'wR', (0, -.12 + .0 * pull, -.05)) if dn < .5 else ('w', 'wR', (0, .30 - .26 * pull, .05)), chestR=ry(-.35 * (1 - dn) - .1) @ rx(-.04 * kick), spineR=rx(.20 * dn), headR=ry(.35 * (1 - dn)) @ rx(.2 * dn), poleR=(-1, -.3, -.4), ftL=((.13, .09, .20), 0), ftR=((-.14, .09, -.18), (0, -.7)))
        return P
    if name in ('work', 'build'):
        P = base_pose('tool'); K = lambda *k: keys(T, k); hi = K((0, (1,)), (.34, (0,)), (.46, (0,)), (1, (1,)))[0]; hi = hi ** 1.3
        pos = V3(-.10, 1.52, .10) * hi + V3(-.04, 1.02, .42) * (1 - hi); d = nrm(V3(0, .55, -.85) * hi + V3(0, -.28, 1) * (1 - hi))
        P.update(wR=(pos, d, (0, 1, .2), 'c'), haR=('w', 'wR', (0, .12, 0)), haL=('w', 'wR', (0, -.16, 0)), spineR=rx(-.10 * hi + .45 * (1 - hi)), chestR=rx(-.08 * hi + .18 * (1 - hi)), headR=rx(.1 - .1 * hi), hips=(0, -.04 - .08 * (1 - hi), -.05 * (1 - hi)), ftL=((.16, .09, .16), 0), ftR=((-.16, .09, -.14), (0, -.5)))
        return P
    if name == 'attack': P = clip('work', st, i, n); return P
    if name == 'death':
        P = base_pose(st); K = lambda *k: keys(T, k); a = K((0, (0,)), (.10, (.15,)), (.42, (1.40,)), (.50, (1.50,)), (.58, (1.44,)), (.68, (1.50,)), (1, (1.50,)))[0]; g = ss(.05, .4, T); y = .13 * ss(.2, .45, T)
        P.update(rootR=ry(.35 * g) @ rx(-a), root=(0, y - .05 * g, -.10 * g), hips=(0, -.12 * np.sin(pi * min(T / .4, 1)), 0), headR=rx(-.35 * g) @ ry(.5 * g), spineR=rx(-.15 * g), haL=('c', (.48 * g + .25 * (1 - g), 1.15 + .1 * g, .10)), ftL=((.20, .12 + .12 * g, .10), .5 * g), ftR=((-.16, .10 + .02 * g, -.02), .6 * g), capeR=rx(.1))
        if st != 'tool' and T < 1:
            for w in ('wR', 'wL'):
                if w in P: p0, d0, u0, _ = P[w]; P[w] = (np.asarray(p0) + V3(-.18 if w == 'wR' else .25, -.15, .0) * g, nrm(np.asarray(d0) * (1 - g) + V3(-.6 if w == 'wR' else .3, .8, .05) * g), u0, 'c')
        P['haR'] = ('w', 'wR', (0, 0, 0)) if 'wR' in P else ('c', (-.45, 1.2, .1)); P.pop('haL') if st == 'pike' else None
        return P
    raise KeyError(name)

# --- horse ----------------------------------------------------------------------------
HB = ['hroot', 'hbody', 'hneck', 'hhead', 'htail', 'htail2'] + [a + b for a in ('FL', 'FR', 'BL', 'BR') for b in ('u', 'l', 'h')]
HR = {'hroot': (0, 0, 0), 'hbody': (0, 1.12, 0), 'hneck': (0, 1.30, .52), 'hhead': (0, 1.86, .86), 'htail': (0, 1.30, -.74), 'htail2': (0, .98, -.92)}
for a, x, z in (('FL', .15, .46), ('FR', -.15, .46), ('BL', .16, -.52), ('BR', -.16, -.52)):
    fr = a[0] == 'F'; HR[a + 'u'] = (x, 1.02 if fr else 1.05, z); HR[a + 'l'] = (x, .58, z + (.0 if fr else 0)); HR[a + 'h'] = (x, .13, z)
def horse(m, q, coat, mane, bard, off, sock='#e8dfd0', gold=False):
    """off: first bone index. bard: 0 none, 1 saddle cloth, 2 full caparison."""
    H = {n: off + i for i, n in enumerate(HB)}; n = 10 if q else 6; k = 6 if q else 4
    A = lambda *a, **kw: m.add(*a, ao=1, **kw)
    bw = weights(lambda V: [(H['hbody'], np.ones(len(V)))])
    sh = lambda V: .78 + .30 * ss(.8, 1.4, V[:, 1])
    A(loft([ring((0, y, z), a, b, n, rx(pi / 2)) for z, y, a, b in ((-.80, 1.15, .07, .10), (-.74, 1.16, .17, .20), (-.52, 1.15, .235, .265), (-.20, 1.10, .235, .255), (.15, 1.09, .235, .265), (.45, 1.13, .215, .275), (.64, 1.17, .14, .20), (.70, 1.18, .05, .08))]), coat, 0, 0, .55, bone=bw, ang=80, grad=sh)
    nw = weights(lambda V: [(H['hbody'], 1 - ss(.45, .68, V[:, 2] + (V[:, 1] - 1.3) * .5)), (H['hneck'], ss(.45, .68, V[:, 2] + (V[:, 1] - 1.3) * .5))])
    A(tube([(0, 1.18, .40), (0, 1.36, .60), (0, 1.60, .74), (0, 1.80, .84), (0, 1.88, .90)], [(.17, .24), (.13, .20), (.095, .155), (.082, .125), (.05, .08)], n, up=(0, 1, 0)), coat, 0, 0, .55, bone=nw, ang=80, grad=sh)
    hb = H['hhead']
    A(tube([(0, 1.93, .82), (0, 1.88, .92), (0, 1.76, 1.06), (0, 1.62, 1.20), (0, 1.57, 1.26)], [(.05, .05), (.085, .105), (.068, .085), (.052, .060), (.035, .036)], k + 2 if q else 5, up=(0, 1, 0)), coat, 0, 0, .55, bone=hb, ang=80)
    for s in (1, -1): A(lathe([(.032, 0), (.03, .05), (.0, .14)], 4, (.045 * s, 1.93, .83), rz(-.15 * s) @ rx(-.1)), coat, 0, bone=hb)
    A(box((0, 1.60, 1.225), (.085, .06, .07), rx(.7)), '#3a2c24', 0, bone=hb)
    # mane, tail
    pts = [(0, 1.98, .86), (0, 1.96, .78), (0, 1.80, .66), (0, 1.60, .52), (0, 1.42, .36)]
    A(tube(pts, [(.03, .02), (.035, .06), (.035, .085), (.035, .085), (.02, .03)], 5 if q else 4, up=(0, 1, 0)), mane, 0, bone=nw, ang=80)
    A(tube([(0, 1.30, -.74), (0, 1.27, -.88), (0, 1.02, -.96), (0, .66, -.95), (0, .50, -.92)], [.035, .055, .075, .07, .01], 5 if q else 4), mane, 0, bone=weights(lambda V: [(H['htail'], ss(.8, 1.1, V[:, 1])), (H['htail2'], 1 - ss(.8, 1.1, V[:, 1]))]), ang=80)
    for a in ('FL', 'FR', 'BL', 'BR'):
        x, y0, z = HR[a + 'u']; fr = a[0] == 'F'; r0 = (.10, .125) if fr else (.115, .175)
        w = weights(lambda V, a=a: [(H[a + 'u'], ss(.53, .63, V[:, 1])), (H[a + 'l'], (1 - ss(.53, .63, V[:, 1])) * ss(.10, .17, V[:, 1])), (H[a + 'h'], 1 - ss(.10, .17, V[:, 1]))])
        A(loft([ring((x, y, z + dz), ra, rb, k) for y, ra, rb, dz in ((.10, .046, .052, 0), (.17, .038, .042, 0), (.30, .036, .042, 0), (.52, .050, .056, 0), (.60, .055, .066, 0), (.82, r0[0] * .78, r0[1] * .80, 0), (y0 + .10, r0[0], r0[1], 0))]), coat, 0, 0, .55, bone=w, ang=80, grad=lambda V: .62 + .40 * ss(.1, .9, V[:, 1]))
        if q: A(loft([ring((x, y, z), .047, .053, k) for y in (.12, .27)], False, False), sock, 0, bone=weights(lambda V, a=a: [(H[a + 'l'], np.ones(len(V)))]))
        A(loft([ring((x, y, z + dz), r, r * 1.15, k) for y, r, dz in ((0, .070, .02), (.10, .050, 0))]), '#2f2620', 0, bone=H[a + 'h'])
    t = '#ffffff'
    if bard:
        zs = [-.78, -.50, -.15, .20, .50, .66] if bard == 2 else [-.36, -.05, .30]
        lo = .52 if bard == 2 else .88; G = []
        for z in zs:
            wv = .26 if -.7 < z < .55 else .20; cy = 1.14; top = cy + (.285 if z > -.6 else .22); jag = .05 if (zs.index(z) % 2) else -.03
            G.append([(-wv * 1.22, lo + jag, z), (-wv * 1.13, .85 if bard == 2 else .98, z), (-wv * .98, 1.22, z), (0, top, z), (wv * .98, 1.22, z), (wv * 1.13, .85 if bard == 2 else .98, z), (wv * 1.22, lo + jag, z)])
        G = np.array(G); V, F = sheet(G, .012, (0, -1, 0)); A((V, F), t, 1, 0, .8, bone=H['hbody'], ang=70, grad=lambda V: .74 + .30 * ss(.5, 1.35, V[:, 1]))
        if q:   # gold hem on both sides
            for c_ in (0, 6): A(tube([p for p in G[:, c_]], [(.016, .035)] * len(G), 4, up=(1, 0, 0)), GOLD, 0, .7, .4, bone=H['hbody'])
        if bard == 2:
            A(tube([(0, 1.16, .42), (0, 1.36, .61), (0, 1.62, .755), (0, 1.78, .84)], [(.20, .275), (.155, .23), (.115, .180), (.098, .145)], n, cap=False, up=(0, 1, 0)), t, 1, bone=nw, ang=80, grad=sh)
            A(tube([(0, 1.935, .87), (0, 1.80, 1.055), (0, 1.66, 1.19)], [(.075, .055), (.066, .05), (.045, .03)], 6, up=(0, 1, 0)), GOLD if gold else STEEL, 0, .85, .35, bone=hb, ang=50)
            plume(A, q, (0, 1.96, .90), .16, .16, bone=hb)
        # saddle
        A(loft([ring((0, y, -.05), a, b, n) for y, a, b in ((1.34, .19, .27), (1.42, .17, .25), (1.44, .10, .16))]), DLEATH, 0, bone=H['hbody'], ang=60)
        A(box((0, 1.47, -.28), (.24, .18, .05), rx(-.2)), DLEATH, 0, bone=H['hbody']); A(box((0, 1.45, .17), (.14, .14, .05), rx(.2)), DLEATH, 0, bone=H['hbody'])
    # bridle
    if q:
        for y, z, r in ((1.70, 1.12, .066), (1.86, .93, .100)): A(tube([(0, y + .012, z - .010), (0, y - .012, z + .010)], [(r, r * 1.22)] * 2, 6, cap=False, up=(0, 1, 0)), GOLD if gold else LEATH, 0, .5 if gold else 0, bone=hb)

def hsolve(P):
    G = {}; I = np.eye(3); r = {k: V3(*v) for k, v in HR.items()}
    G['hroot'] = (P.get('rootR', I), V3(*P.get('root', (0, 0, 0)))); Rr, pr = G['hroot']
    G['hbody'] = (Rr @ P.get('bodyR', I), pr + Rr @ (r['hbody'] + V3(*P.get('body', (0, 0, 0)))))
    def child(n, par, R): Rp, pp = G[par]; G[n] = (Rp @ R, pp + Rp @ (r[n] - r[par]))
    child('hneck', 'hbody', P.get('neckR', I)); child('hhead', 'hneck', P.get('headR', I)); child('htail', 'hbody', P.get('tailR', I)); child('htail2', 'htail', P.get('tail2R', I))
    Rb, pb = G['hbody']
    for a in ('FL', 'FR', 'BL', 'BR'):
        hp = pb + Rb @ (r[a + 'u'] - r['hbody']); (z, y), pit = P['legs'][a]; t = pr + Rr @ V3(r[a + 'u'][0], y, r[a + 'u'][2] + z)
        l1 = r[a + 'u'][1] - .58; l2 = .45; pole = V3(0, 0, 1) if a[0] == 'F' else V3(0, .0, 1)
        e, R1, R2, t2 = ik(hp, t, l1, l2, Rr @ pole, 1); G[a + 'u'] = (R1, hp); G[a + 'l'] = (R2, e); G[a + 'h'] = (Rr @ rx(pit), t2)
    return G

def hclip(name, i, n):
    f = i / n; w = 2 * pi * f; P = {}
    def leg(ph, half, lift, st):
        ph %= 1
        if ph < st: u = ph / st; return ((half - 2 * half * u, .13 + .05 * ss(.75, 1, u)), .7 * ss(.7, 1, u))
        u = (ph - st) / (1 - st); e = u * u * (3 - 2 * u); return ((-half + 2 * half * e, .13 + lift * np.sin(pi * u) ** .8), 1.3 * np.sin(pi * u) * (1 - u) + .7 * (1 - u) ** 2)
    if name in ('idle', 'attack'):
        P['legs'] = {a: ((0, .13), 0) for a in ('FL', 'FR', 'BL', 'BR')}; k = 1 if name == 'idle' else 0; P['neckR'] = rx(.10 * np.sin(w) * k + .05); P['headR'] = rx(-.05 * np.sin(w + 1)); P['tailR'] = rz(.18 * np.sin(w * 2)) @ rx(.05); P['tail2R'] = rz(.25 * np.sin(w * 2 - 1)); P['body'] = (0, .006 * np.sin(w), 0)
        if name == 'attack': a = np.sin(pi * min(f / .5, 1)); P['bodyR'] = rx(-.12 * a); P['neckR'] = rx(-.2 * a); P['legs']['FL'] = ((.10 * a, .13 + .22 * a), .5 * a)
    elif name == 'walk':
        P['legs'] = {a: leg(f + o, .32, .14, .62) for a, o in (('BL', 0), ('FL', .25), ('BR', .5), ('FR', .75))}; P['body'] = (0, -.02 + .012 * np.cos(2 * w), 0); P['neckR'] = rx(.10 + .06 * np.sin(2 * w)); P['tailR'] = rx(.1) @ rz(.12 * np.sin(w)); P['tail2R'] = rz(.2 * np.sin(w - 1))
    elif name == 'run':
        P['legs'] = {a: leg(f + o, .56, .34, .30) for a, o in (('BL', 0), ('BR', .10), ('FL', .42), ('FR', .54))}; P['body'] = (0, -.03 + .07 * np.sin(w - .4), 0); P['bodyR'] = rx(.11 * np.sin(w + 1.0)); P['neckR'] = rx(.34 - .16 * np.sin(w + .6)); P['headR'] = rx(-.12); P['tailR'] = rx(.85 + .12 * np.sin(w)); P['tail2R'] = rx(.15 + .2 * np.sin(w - 1))
    elif name == 'death':
        K = lambda *k: keys(f, k); a = K((0, (0,)), (.45, (1.35,)), (.55, (1.5,)), (1, (1.5,)))[0]; g = ss(0, .45, f)
        P['rootR'] = rz(a); P['root'] = (0, .24 * g, 0); P['neckR'] = rx(.3 * g); P['legs'] = {k_: ((.18 * g * s, .13 + .1 * g), .6 * g) for k_, s in (('FL', 1), ('FR', 1.6), ('BL', -1), ('BR', -.4))}
        P['legs'] = {k_: (v[0], v[1]) for k_, v in P['legs'].items()}
    return hsolve(P), P

def ride_pose(st, name, i, n, HP):
    f = i / n; w = 2 * pi * f; P = {}; g = np.sin(w - .4) if name == 'run' else 0; b = np.sin(w)
    ln = .22 if name == 'run' else .02
    P.update(spineR=rx(ln + .06 * g), chestR=rx(.02 * b), headR=rx(-ln * .6), kneeL=(1.0, .15, .75), kneeR=(-1.0, .15, .75), capeR=rx((.95 if name == 'run' else .15) + .12 * np.sin(w * 2)), cape2R=rx((.25 if name == 'run' else 0) + .2 * np.sin(w * 2 - 1.2)))
    P['ftL'] = ((.20, -.62, .10), 0, 'h'); P['ftR'] = ((-.20, -.62, .10), 0, 'h')
    P['haL'] = ('c', (.10, 1.12, .33))
    K = lambda *k: keys(f, k)
    if st == 'sabre':
        P['wR'] = ((-.36, 1.12, .15), (-.25, .85, .45), (0, 0, 1), 'c')
        if name == 'run': P['wR'] = ((-.30, 1.42 + .02 * g, .28), (-.05, .55, .85), (0, 1, 0), 'c')
        if name == 'attack':
            pos = K((0, (-.36, 1.62, -.10)), (.18, (-.34, 1.22, .42)), (.34, (-.18, 1.0, .34)), (.7, (-.36, 1.2, .15)), (1, (-.36, 1.62, -.10))); d = K((0, (-.3, .8, -.5)), (.18, (-.35, .1, 1)), (.34, (.3, -.6, .7)), (.7, (-.25, .9, .3)), (1, (-.3, .8, -.5))); P['wR'] = (pos, d, (0, .3, 1), 'c'); P['chestR'] = ry(K((0, (-.4,)), (.2, (.35,)), (1, (-.4,)))[0]); P['spineR'] = rx(.18)
    if st == 'lance':
        P['wR'] = ((-.32, 1.02, .12), (-.10, .95, .22), (0, 0, 1), 'c'); P['wL'] = ((.26, 1.16, .20), (0, 1, 0), (.8, 0, .6), 'c'); P['haL'] = ('w', 'wL', (0, 0, 0))
        if name == 'run': P['wR'] = ((-.30, 1.12 + .015 * g, .18), (.05, .02, 1), (0, 1, 0), 'c')
        if name == 'attack': z = K((0, (-.05,)), (.16, (.42,)), (.35, (.36,)), (1, (-.05,)))[0]; P['wR'] = ((-.30, 1.18, z), (.06, -.10, 1), (0, 1, 0), 'c'); P['spineR'] = rx(.12 + .3 * z); P['chestR'] = ry(.5 * z)
    if st == 'general':
        P['wL'] = ((.30, 1.06, .16), (.04, 1, -.06 if name != 'run' else -.18), (0, 0, 1), 'c'); P['haL'] = ('w', 'wL', (0, 0, 0)); P['wR'] = ((-.34, 1.08, .16), (-.25, .85, .45), (0, 0, 1), 'c')
        if name == 'run': P['wR'] = ((-.30, 1.55, .25), (-.05, .75, .65), (0, 0, 1), 'c')
        if name == 'attack': Q = ride_pose('sabre', name, i, n, HP); P['wR'] = Q['wR']; P['chestR'] = Q['chestR']; P['spineR'] = Q['spineR']
    P['haR'] = ('w', 'wR', (0, 0, 0)); return P

def packrows(R):  # rows x bones x 3 x 4 -> rows x (bones*3) x 4
    return R.reshape(R.shape[0], -1, 4).astype('<f4')

# --- the roster -------------------------------------------------------------------------
FOOT = {
    'worker': dict(st='tool', look=dict(body='#e9dcbc', body_t=0, arm='#e9dcbc', arm_t=0, leg='#7d6243', boot='#6b4a2e', helm='straw', skirt_lo=.70, apron='#9a6b3c', basket=1, scarf=1, belt='#ffffff', beard=1, bulk=.98, cuff=SKIN), arms=lambda m, q: pick(m, q, B['wR'])),
    'scholar': dict(st='tool', look=dict(body='#ffffff', leg='#5b4a3a', skirt_lo=.12, flare=1.0, helm=None, beard=1, hem=GOLD, scarf=1), arms=lambda m, q: None),
    'pikeman': dict(st='pikes', look=dict(body='#ffffff', arm='#e2d3ae', arm_t=0, leg='#6a5a45', helm='kettle', skirt_lo=.62, hem=GOLD, cuff=LEATH, belt=DLEATH, glove=DLEATH), arms=lambda m, q: (spear(m, q, B['wR'], 2.7, -.75), roundshield(m, q, B['wL']))),
    'swordsman': dict(st='sword', look=dict(body='#ffffff', arm=MAIL, arm_t=0, arm_m=.6, arm_r=.5, leg=MAIL, leg_m=.6, helm='nasal', knee=1, pauldron=STEEL, skirt_lo=.56, hem=GOLD, bulk=1.10, glove=DLEATH, cuff=STEEL, cuff_m=.8, boot='#5d636b', boot_m=.6), arms=lambda m, q: (sword(m, q, B['wR']), heater(m, q, B['wL'], 1.05))),
    'crossbow': dict(st='xbow', look=dict(body='#8a5a33', body_t=0, arm='#ffffff', arm_t=1, skirt_c='#ffffff', skirt_t=1, leg='#5f4c37', helm='hood', skirt_lo=.66, quiver=1, cuff=DLEATH, glove=DLEATH), arms=lambda m, q: crossbow(m, q, B['wR'])),
}
CAV = {
    'cav_light': dict(st='sabre', bard=1, coat='#7a4a2a', mane='#2a1c14', look=dict(body='#ffffff', arm=MAIL, arm_t=0, arm_m=.6, arm_r=.5, leg='#5a4632', helm='light', cape='#ffffff', cape_lo=.78, skirt_lo=.80, flare=1.15, pauldron=LEATH, boot=DLEATH), arms=lambda m, q: sabre(m, q, B['wR'])),
    'cav_heavy': dict(st='lance', bard=2, coat='#4a3324', mane='#1c1410', look=dict(body='#ffffff', arm=STEEL, arm_t=0, arm_m=.85, arm_r=.38, leg=STEEL, leg_m=.85, helm='great', pauldron=STEEL, skirt_lo=.80, flare=1.15, knee=1, bulk=1.1, glove=STEEL, cuff=STEEL, cuff_m=.85, boot=DSTEEL, boot_m=.7, hem=GOLD), arms=lambda m, q: (lance(m, q, B['wR']), heater(m, q, B['wL'], .95))),
    'general': dict(st='general', bard=2, coat='#e9e2d6', mane='#cfc6b8', gold=1, look=dict(body='#ffffff', arm=STEEL, arm_t=0, arm_m=.85, arm_r=.38, leg=STEEL, leg_m=.85, helm='crown', cape='#ffffff', cape_lo=.50, pauldron=GOLD, skirt_lo=.80, flare=1.15, bulk=1.12, glove=DLEATH, cuff=GOLD, cuff_m=.8, boot=DSTEEL, boot_m=.7, hem=GOLD, beard=1), arms=lambda m, q: (sword(m, q, B['wR']), standard(m, q, B['wL']))),
}
SADDLE = V3(0, 1.36, -.06)     # where the rider's hips sit

def catapult():
    """Mangonel with a two-man crew. Bones: body, front wheels, rear wheels, arm + 2 crew."""
    names = ['cb', 'wf', 'wb', 'arm']
    def geo(q):
        m = Mesh(); A = lambda *a, **k: m.add(*a, ao=1, **k); W, DW = '#9a6c3e', '#6b4828'
        for s in (1, -1):
            A(bbox((.55 * s, .62, 0), (.16, .20, 2.7), .02), W, 0, bone=0); A(bbox((.55 * s, 1.18, .25), (.13, 1.0, .16), .02, rx(-.12)), W, 0, bone=0); A(bbox((.55 * s, 1.10, .72), (.10, 1.15, .12), .02, rx(-.75)), DW, 0, bone=0)
            A(box((.64 * s, .62, 0), (.03, .10, 2.4)), DSTEEL, 0, .7, .45, bone=0)
            for z, b in ((.95, 1), (-.95, 2)):
                n = 14 if q else 8; R = rz(pi / 2); c = (.78 * s, .46, z)
                A(lathe([(.36, -.06), (.46, -.06), (.46, .06), (.36, .06)], n, c, R, False, False), DW, 0, bone=b, ang=30); A(lathe([(.36, .06), (.36, -.06)], n, c, R, False, False), DW, 0, bone=b, ang=30)
                A(lathe([(.455, -.045), (.485, -.045), (.485, .045), (.455, .045)], n, c, R, False, False), DSTEEL, 0, .7, .45, bone=b, ang=30)
                A(lathe([(.10, -.10), (.10, .10)], 8, c, R), DSTEEL, 0, .7, .45, bone=b)
                for i in range(6 if q else 4): A(box(V3(*c), (.05, .74, .07), rx(i * pi / (6 if q else 4))), W, 0, bone=b)
        for z in (-1.2, -.35, .55, 1.22): A(bbox((0, .62, z), (1.0, .15, .15), .02), DW, 0, bone=0)
        A(tube([(-.66, 1.70, .20), (.66, 1.70, .20)], .085, 8), DW, 0, bone=0); A(bbox((0, 1.72, .20), (.96, .20, .22), .04), CREAM, 0, bone=0)
        A(tube([(-.62, .80, -.05), (.62, .80, -.05)], .15, 8), '#c9ab77', 0, bone=0)
        if q:
            for i in range(5): A(tube([(-.40 + i * .2, .80, -.05), (-.34 + i * .2, .80, -.05)], .17, 8), '#a98a58', 0, bone=0)
        # arm, modelled lying back (loaded)
        A(tube([(0, .80, -.05), (0, .92, -1.0), (0, 1.02, -1.75)], [.085, .07, .055], 6), W, 0, bone=3)
        A(lathe([(.10, 0), (.22, .06), (.25, .17), (.21, .17), (.12, .08)], 10, (0, 1.00, -1.88)), DW, 0, bone=3, ang=40); A(ball((0, 1.19, -1.88), .17, 8, 5), '#8d8778', 0, bone=3)
        # team pennants and shield boards
        for s in (1, -1): A(box((.655 * s, .98, .28), (.03, .46, .62), rx(-.12)), '#ffffff', 1, bone=0); A(box((.665 * s, .98, .28), (.03, .06, .64), rx(-.12)), GOLD, 0, .7, .4, bone=0)
        A(tube([(.55, 1.6, .25), (.55, 2.5, .18)], .02, 4), WOOD, 0, bone=0); A(sheet([[(.55, y, .17 - x) for x in (0, .3, .62)] for y in (2.12, 2.30, 2.46)], .012, (1, 0, 0)), '#ffffff', 1, bone=0)
        for j in range(2):
            c = Mesh(); human(c, dict(body='#ffffff', arm='#e2d3ae', arm_t=0, leg='#6a5a45', helm='kettle' if j else None, skirt_lo=.62, belt=DLEATH, ao=5 + j, beard=j == 0), q)
            if j == 0: c.add(lathe([(.115, 1.72), (.10, 1.79), (.04, 1.83)], 8), HAIR, 0, bone=B['head'], ao=5)
            for p in c.parts:
                f0 = p['bone']; o = 4 + j * len(BN)
                p['bone'] = (lambda f0, o: (lambda V: (lambda r: (r[0] + o * (r[1] > 0), r[1]))(f0(V))))(f0, o) if callable(f0) else f0 + o
            m.merge(c)
        return m
    piv = V3(0, .80, -.05)
    spots = [(V3(1.25, 0, .55), -.15), (V3(-1.25, 0, -.75), .1)]
    def rows(name, n):
        out = []
        for i in range(n):
            f = i / n; w = 2 * pi * f; g = np.zeros((4, 3, 4)); g[:, :, :3] = np.eye(3)
            def rot(k, R, c): g[k, :, :3] = R; g[k, :, 3] = c - R @ c
            arm = 0
            if name == 'walk':
                rot(1, rx(w), V3(0, .46, .95)); rot(2, rx(w), V3(0, .46, -.95)); g[0, 1, 3] = .012 * np.sin(2 * w); g[3, 1, 3] = g[0, 1, 3]
            if name == 'attack': arm = keys(f, [(0, (0,)), (.07, (1.85,)), (.12, (1.62,)), (.18, (1.75,)), (.35, (1.7,)), (.85, (0,)), (1, (0,))])[0]
            if name == 'death': arm = 1.2 * ss(0, .5, f); 
            if arm: rot(3, rx(arm), piv)
            if name == 'death':
                R = rz(-.35 * ss(0, .5, f)); t = V3(0, -.25 * ss(0, .5, f), 0)
                for k in range(4): g[k, :, 3] = R @ g[k, :, 3] + t; g[k, :, :3] = R @ g[k, :, :3]
            r = [g]
            for j, (p, yaw) in enumerate(spots):
                P = base_pose('none', np.sin(w + j)); s = 1 if j else -1
                if name == 'walk': gait(P, f + j * .3, .33, .10, .58); P['spineR'] = rx(.42); P['haL'] = ('c', (.22, 1.15, .42)); P['haR'] = ('c', (-.22, 1.15, .42))
                if name == 'attack' and j: a = np.sin(w); P['spineR'] = rx(.35 + .15 * a); P['haL'] = ('c', (.15, 1.15 + .1 * a, .42)); P['haR'] = ('c', (-.15, 1.15 + .1 * a, .42))
                if name == 'attack' and not j: u = keys(f, [(0, (1,)), (.2, (1,)), (.4, (0,)), (1, (0,))])[0]; P['haR'] = ('c', (-.25, 1.1 + .75 * u, .2)); P['haL'] = ('c', (.25, 1.0, .3 * (1 - u)))
                if name == 'death': P = clip('death', 'none', i, n)
                r.append(rows_of(solve(P), off=(ry(yaw), p)))
            out.append(np.concatenate(r))
        return np.array(out)
    return geo, rows

def run(only=None):
    out = {}
    def emit(key, geo, clips, height, ref, box):
        meta = {}; rows = []; k = 0
        for c, (n, loop, fps, fn) in clips.items():
            r = fn(n); meta[c] = dict(start=k, frames=n, fps=fps, loop=loop); rows.append(r); k += n
        R = packrows(np.concatenate(rows)); hi = geo(1); lo = geo(0)
        out[key] = dict(hi=pack(hi.build(rays=32)), lo=pack(lo.build(rays=20)), w=R.shape[1], h=R.shape[0], anim=base64.b64encode(R.tobytes()).decode(), clips=meta, height=height, ref=ref, box=box)
        print(key, 'tris', hi.tris(), 'far', lo.tris(), 'rows', R.shape, flush=True)
    for key, d in FOOT.items():
        if only and key not in only: continue
        def geo(q, d=d): m = Mesh(); human(m, d['look'], q); d['arms'](m, q); return m
        def mk_(c, d=d): return lambda n: np.array([rows_of(solve(clip(c, d['st'], i, n if c != 'death' else n - 1))) for i in range(n)])
        cl = {'idle': (48, True, FPS, mk_('idle')), 'walk': (16, True, FPS, mk_('walk')), 'run': (14, True, FPS, mk_('run')), 'death': (20, False, FPS, mk_('death'))}
        if d['st'] == 'xbow': cl['shoot'] = (22, True, FPS, mk_('shoot'))
        else: cl['attack'] = (17, True, FPS, mk_('attack'))
        if d['st'] == 'tool': cl['work'] = (20, True, FPS, mk_('work')); cl['build'] = (14, True, FPS, mk_('build'))
        emit(key, geo, cl, 1.9, dict(walk=1.32 / .58 / 2 * 1.16, run=2.2), [-1.4, 0, -1.4, 2.8, 3.2, 3.2])
    nb = len(BN)
    for key, d in CAV.items():
        if only and key not in only: continue
        def geo(q, d=d):
            m = Mesh(); human(m, d['look'], q); d['arms'](m, q); horse(m, q, d['coat'], d['mane'], d['bard'], nb, gold=d.get('gold', 0)); return m
        def mk_(c, d=d):
            def f(n):
                R = []
                for i in range(n):
                    nn = n - 1 if c == 'death' else n; HG, HP = hclip(c, i, nn); Rb, pb = HG['hbody']; P = ride_pose(d['st'], c if c != 'death' else 'idle', i, n, HP)
                    P['rootR'] = Rb; s = pb + Rb @ (SADDLE - V3(*HR['hbody'])); P['root'] = s - Rb @ V3(0, .95, 0)
                    R.append(np.concatenate([rows_of(solve(P)), rows_of(HG, HB, HR)]))
                return np.array(R)
            return f
        cl = {'idle': (48, True, FPS, mk_('idle')), 'walk': (20, True, FPS, mk_('walk')), 'run': (15, True, FPS, mk_('run')), 'attack': (17, True, FPS, mk_('attack')), 'death': (18, False, FPS, mk_('death'))}
        emit(key, geo, cl, 2.65, dict(walk=1.05, run=3.75), [-1.6, 0, -1.8, 3.2, 4.8, 4.4])
    if not only or 'catapult' in only:
        geo, rows = catapult(); cl = {c: (n, lp, FPS, (lambda c: lambda n: rows(c, n))(c)) for c, n, lp in (('idle', 30, True), ('walk', 24, True), ('attack', 45, True), ('death', 18, False))}
        emit('catapult', geo, cl, 2.4, dict(walk=2.9, run=2.9), [-2.0, 0, -2.4, 4.0, 3.6, 4.8])
    os.makedirs('build', exist_ok=True)
    json.dump(out, open('build/units.json', 'w')); print('ok')
if __name__ == '__main__': run(sys.argv[1:])
