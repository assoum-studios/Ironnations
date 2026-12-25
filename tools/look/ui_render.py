"""Iron Nations look kit: HUD icons. Small 3D models made in code, rendered with Blender Cycles.
  python tools/look/ui_render.py [name ...]   -> assets/look/ui/ic_<name>.png (192 px, transparent)"""
import bpy, sys, os, math
import numpy as np
from mk import *
OUT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'assets', 'look', 'ui'))
GOLD, STEEL, WOODC, RED, BLUE, PAPER, GREEN = ('#f7c65c', .72, .30), ('#c9d0d8', 1, .25), ('#8a5a30', 0, .6), ('#c23423', 0, .45), ('#2f6fde', 0, .4), ('#f1e2bd', 0, .7), ('#5fae3a', 0, .4)
LEAF = ('#e0a834', .15, .45); DARK = ('#2a2f38', .4, .4); HAY = ('#e3c06a', 0, .7); STONE = ('#8d96a3', .1, .55); SKIN = ('#d99a6c', 0, .5)
mats = {}
def mat(m):
    if m not in mats:
        x = bpy.data.materials.new(str(m)); x.use_nodes = True; b = x.node_tree.nodes['Principled BSDF']; c = hx(m[0]) ** 2.2; b.inputs['Base Color'].default_value = (*c, 1); b.inputs['Metallic'].default_value = m[1]; b.inputs['Roughness'].default_value = m[2]
        if len(m) > 3: b.inputs['Emission Color'].default_value = (*c, 1); b.inputs['Emission Strength'].default_value = m[3]
        mats[m] = x
    return mats[m]
objs = []
def put(vf, m, smooth=True, bevel=0.0):
    V, F = vf; me = bpy.data.meshes.new('m'); me.from_pydata([(v[0], -v[2], v[1]) for v in V], [], [tuple(map(int, f)) for f in F]); me.update()
    o = bpy.data.objects.new('o', me); bpy.context.collection.objects.link(o); me.materials.append(mat(m)); objs.append(o)
    if bevel: q = o.modifiers.new('b', 'BEVEL'); q.width = bevel; q.segments = 3; q.limit_method = 'ANGLE'; q.angle_limit = .6
    if smooth:
        for p in me.polygons: p.use_smooth = True
        e = o.modifiers.new('s', 'EDGE_SPLIT'); e.split_angle = .7
def ext(P, m, th=.22, bev=.05): 
    """extruded, bevelled outline in the x/y plane"""
    put(poly([(x, y, 0) for x, y in P], (0, 0, 1), th), m, True, bev)
def rot2(P, a): c, s = math.cos(a), math.sin(a); return [(x * c - y * s, x * s + y * c) for x, y in P]
def sword(a, m=STEEL):
    n = len(objs); ext(rot2([(-.09, -.35), (.09, -.35), (.09, .75), (0, .98), (-.09, .75)], a), m, .07, .03); ext(rot2([(-.30, -.47), (.30, -.47), (.30, -.35), (-.30, -.35)], a), GOLD, .16, .04); p = rot2([(0, -.47), (0, -.80)], a); put(tube([(p[0][0], p[0][1], 0), (p[1][0], p[1][1], 0)], .06, 10), WOODC); put(ball((p[1][0], p[1][1], 0), .10, 12, 8), GOLD)
def shield_pts(s=1.0): return [(x * s, y * s) for x, y in [(-.70, .72), (-.35, .80), (0, .86), (.35, .80), (.70, .72), (.72, .20), (.58, -.25), (.32, -.60), (0, -.88), (-.32, -.60), (-.58, -.25), (-.72, .20)][::-1]]
def shield(c=BLUE): ext(shield_pts(1), GOLD, .20, .06); ext([(x * .84, y * .84 + .01) for x, y in shield_pts(1)], c, .30, .05)
def arrow(a, L=.95, w=.14, h=.34, m=GOLD, y0=.18): ext(rot2([(-w, y0), (w, y0), (w, L - h), (h, L - h), (0, L), (-h, L - h), (-w, L - h)], a), m, .22, .05)
def helmet(x=0, y=0, s=1.0, m=STEEL, pl=True):
    T = lambda vf: (np.asarray(vf[0]) * s + [x, y, 0], vf[1])
    put(T(lathe([(.50, -.50), (.52, -.10), (.50, .15), (.38, .42), (.18, .58), (.02, .64)], 24)), m); put(T(lathe([(.545, .02), (.56, .08), (.545, .14)], 24, cap0=False, cap1=False)), GOLD); put(T(box((0, .02, .53), (.62, .10, .06))), DARK); put(T(box((0, -.20, .54), (.09, .52, .05))), GOLD)
    if pl: put(T(tube([(0, .60, .05), (0, .92, .0), (-.05, 1.05, -.25), (-.15, .85, -.55)], [.06, .14, .16, .05], 10)), RED)
def person(x, y, s, m, z=0): put((ball((0, .46, 0), .24, 16, 10)[0] * s + [x, y, z], ball((0, 0, 0), 1, 16, 10)[1]), m); V, F = lathe([(.40, -.62), (.42, -.30), (.34, .02), (.16, .16)], 20, sz=.6); put((V * s + [x, y, z], F), m)

def wheat():
    for a, l in ((-.38, .9), (0, 1.0), (.38, .9)):
        base = V3(0, -.85, 0); d = V3(math.sin(a), math.cos(a), 0); put(tube([base, base + d * .9 * l, base + d * 1.55 * l], [.028, .028, .02], 6), HAY)
        for i in range(6):
            c = base + d * (.85 + i * .145) * l
            for s in (-1, 1): e = c + V3(d[1], -d[0], 0) * s * .10; put(ball(e, (.065, .125, .07), 8, 6, rz(-a - s * .45)), LEAF)
        put(ball(base + d * 1.76 * l, (.06, .13, .07), 8, 6, rz(-a)), LEAF)
    put(lathe([(.17, -.40), (.19, -.33), (.17, -.26)], 14, sz=.7, cap0=False, cap1=False), RED)
def logs():
    for x, y in ((-.42, -.38), (.42, -.38), (0, .33)):
        R = ry(.55); put((tube([(0, 0, -.75), (0, 0, .75)], .37, 18)[0] @ R.T + [x, y, 0], tube([(0, 0, -.75), (0, 0, .75)], .37, 18)[1]), WOODC); V, F = lathe([(.30, 0), (.31, .03)], 18, R=rx(math.pi / 2)); put(((V + [0, 0, .75]) @ R.T + [x, y, 0], F), ('#e2bd82', 0, .6)); V, F = lathe([(.17, 0), (.17, .05)], 18, R=rx(math.pi / 2)); put(((V + [0, 0, .75]) @ R.T + [x, y, 0], F), ('#c08c50', 0, .6))
def coin():
    for x, z, n in ((-.38, .1, 3), (.42, -.1, 5)):
        for i in range(n): put(lathe([(.42, 0), (.46, .03), (.46, .13), (.42, .16)], 28, (x + (i % 2) * .03, -.72 + i * .165, z)), GOLD)
    V, F = lathe([(.52, -.07), (.56, -.04), (.56, .04), (.52, .07)], 32, R=rx(1.25)); put((V @ ry(.3).T + [-.12, .12, .5], F), GOLD); V, F = lathe([(.36, .06), (.36, .10)], 32, R=rx(1.25)); put((V @ ry(.3).T + [-.12, .12, .5], F), ('#f7cf6a', 1, .2))
def ore():
    from nature import boulder
    for i, (x, y, s) in enumerate(((-.42, -.38, .52), (.45, -.42, .50), (.0, .16, .62), (.02, -.55, .42))):
        b = boulder(3 + i, (s, s * .85, s), 14, .06)
        for p in b.parts: put((p['V'] + [x, y, .1 * i], p['F']), STONE if i != 2 else ('#a3adbb', .35, .35), False)
def book():
    for s in (-1, 1):
        P = [[(s * .04, y, .10), (s * .35, y + .05, .22), (s * .80, y - .02, .12), (s * .92, y - .05, .02)] for y in (-.55, .55)]; G = np.array([[P[0][i], P[1][i]] for i in range(4)]); put(sheet(G if s < 0 else G[::-1], .16, (0, 0, -1)), PAPER, True)
        ext([(s * .02, -.68), (s * 1.0, -.72), (s * 1.0, .52), (s * .02, .62)][::s], ('#7c2f22', 0, .5), .08, .02)
        for i in range(4): put(box((s * .46, .30 - i * .22, .235 - .03 * 0), (.50, .035, .03), rz(-.02 * s)), ('#9a7a4a', 0, .7))
    put(box((0, -.03, .16), (.05, 1.2, .05)), GOLD)
def pop(): person(-.46, -.12, .95, GOLD, -.3); person(.46, -.12, .95, GOLD, -.3); person(0, -.22, 1.12, ('#f3c566', 1, .22), .25)
def sun():
    put(ball((0, -.35, 0), .42, 24, 14), GOLD); put(box((0, -.80, 0), (2.2, .82, 1.4)), ('#000000', 0, 1)); objs[-1].is_holdout = True
    for i in range(9): a = (i - 4) * .40; ext([(x, y - .35) for x, y in rot2([(-.08, .52), (.08, .52), (0, 1.02 if i % 2 == 0 else .84)], a)], GOLD, .10, .02)
    put(box((0, -.42, .0), (1.9, .07, .12)), GOLD)
def attack(): sword(-.75); n = len(objs); sword(.75); [setattr(o, 'location', (0, -.14, 0)) for o in objs[n:]]
def move(): [arrow(i * math.pi / 2, .98, .10, .27) for i in range(4)]; put(ball((0, 0, 0), .16, 16, 10), GOLD)
def hold(): shield()
def retreat():
    pts = [(-.35, .42), (.25, .42), (.62, .30), (.78, -.05), (.62, -.42), (.20, -.58), (-.45, -.58)]; put(tube([(x, y, 0) for x, y in pts], (.15, .12), 10, up=(0, 0, 1)), GOLD); ext([(-.98, .42), (-.30, .88), (-.30, -.04)], GOLD, .24, .05)
def stop(): a = np.arange(8) * math.pi / 4 + math.pi / 8; ext([(math.cos(q) * .92, math.sin(q) * .92) for q in a], GOLD, .16, .05); ext([(math.cos(q) * .78, math.sin(q) * .78) for q in a], RED, .26, .05); ext([(-.46, -.13), (.46, -.13), (.46, .13), (-.46, .13)], PAPER, .38, .03)
def aggressive(): shield(RED); n = len(objs); sword(0); [setattr(o, 'location', (0, -.32, .02)) for o in objs[n:]]; [setattr(o, 'scale', (.8, .8, .8)) for o in objs[n:]]
def defensive(): shield(BLUE); [ext([(x * .5, y * .5 + .04) for x, y in [(-.7, -.55), (.7, -.55), (.88, .55), (.38, .0), (0, .75), (-.38, .0), (-.88, .55)]], GOLD, .42, .03)]
def army(): helmet(-.48, -.02, .62, STEEL); helmet(.48, -.02, .62, STEEL); n = len(objs); helmet(0, -.22, .92, STEEL); [setattr(o, 'location', (0, -.7, 0)) for o in objs[n:]]
def pickaxe():
    n = len(objs); put(tube([(0, -.95, 0), (0, .85, 0)], [.07, .09], 10), WOODC); put(tube([(-.92, .30, 0), (-.50, .60, 0), (0, .72, 0), (.50, .60, 0), (.92, .30, 0)], [.03, .10, .14, .10, .03], 10, up=(0, 0, 1)), STEEL); put(lathe([(.13, .55), (.15, .60), (.15, .84), (.13, .88)], 12), GOLD); [setattr(o, 'rotation_euler', (0, .62, 0)) for o in objs[n:]]
def worker():
    n = len(objs); pickaxe(); [setattr(o, 'location', (.0, .3, 0)) for o in objs[n:]]; put(lathe([(.86, -.18), (.90, -.14), (.46, .06), (.40, .10), (.36, .42), (.20, .54), (.01, .56)], 28, R=rx(.42), c=(0, -.05, .3)), HAY); put(lathe([(.455, .06), (.40, .22)], 28, R=rx(.42), c=(0, -.05, .32), cap0=False, cap1=False), BLUE)
def select():
    for sx in (-1, 1):
        for sy in (-1, 1): ext([(sx * x, sy * y) for x, y in [(.86, .86), (.86, .34), (.70, .34), (.70, .70), (.34, .70), (.34, .86)]][::sx * sy], GOLD, .16, .03)
    helmet(0, -.10, .72, STEEL, False)
def close(): [ext(rot2([(-.15, -.88), (.15, -.88), (.15, .88), (-.15, .88)], a), GOLD, t, .05) for a, t in ((.785, .22), (-.785, .27))]
def pause(): [ext([(x - .17, -.68), (x + .17, -.68), (x + .17, .68), (x - .17, .68)], GOLD, .22, .05) for x in (-.32, .32)]
def play(): ext([(-.50, -.74), (.80, 0), (-.50, .74)], GOLD, .22, .05)
def compass(): ext([(-.26, 0), (.26, 0), (0, .95)], RED, .16, .04); ext([(-.26, 0), (0, -.95), (.26, 0)], PAPER, .16, .04); put(ball((0, 0, .06), .13, 14, 10), GOLD)
def alert(): ext([(-.95, -.72), (.95, -.72), (0, .92)], GOLD, .16, .08); ext([(-.72, -.58), (.72, -.58), (0, .66)], RED, .26, .05); ext([(-.09, -.12), (.09, -.12), (.13, .34), (-.13, .34)], PAPER, .38, .03); put(ball((0, -.36, .10), .11, 12, 8), PAPER)
def build(): n = len(objs); put(tube([(0, -.95, 0), (0, .62, 0)], .085, 10), WOODC); put(bbox((0, .62, 0), (1.10, .44, .42), .06), STEEL); put(bbox((0, .62, 0), (.26, .50, .48), .03), GOLD); [setattr(o, 'rotation_euler', (0, .6, 0)) for o in objs[n:]]
def crown(): ext([(-.72, -.55), (.72, -.55), (.92, .45), (.42, .02), (0, .72), (-.42, .02), (-.92, .45)], GOLD, .24, .05); [put(ball((x, y, .05), .10, 12, 8), RED) for x, y in ((-.92, .50), (0, .78), (.92, .50))]; ext([(-.74, -.72), (.74, -.72), (.74, -.52), (-.74, -.52)], ('#f7cf6a', 1, .2), .32, .04)
ALL = dict(harvest=wheat, lumber=logs, coin=coin, ore=ore, insight=book, pop=pop, age=sun, attack=attack, move=move, hold=hold, retreat=retreat, stop=stop, aggressive=aggressive, defensive=defensive, army=army, worker=worker, gather=pickaxe, select=select, close=close, pause=pause, play=play, compass=compass, alert=alert, build=build, crown=crown)
def setup():
    bpy.ops.wm.read_factory_settings(use_empty=True); s = bpy.context.scene; s.render.engine = 'CYCLES'; s.cycles.samples = 48; s.cycles.use_denoising = False; s.render.film_transparent = True; s.render.resolution_x = s.render.resolution_y = 192; s.view_settings.view_transform = 'Standard'; s.cycles.max_bounces = 4
    w = bpy.data.worlds.new('w'); s.world = w; w.use_nodes = True; nt = w.node_tree; bg = nt.nodes['Background']; tc = nt.nodes.new('ShaderNodeTexCoord'); sp = nt.nodes.new('ShaderNodeSeparateXYZ'); cr = nt.nodes.new('ShaderNodeValToRGB'); nt.links.new(tc.outputs['Generated'], sp.inputs[0]); nt.links.new(sp.outputs['Z'], cr.inputs[0]); nt.links.new(cr.outputs[0], bg.inputs[0]); e = cr.color_ramp.elements; e[0].position = .0; e[0].color = (.05, .04, .035, 1); e[1].position = .9; e[1].color = (1.0, .93, .80, 1); q = e.new(.46); q.color = (.62, .50, .36, 1); bg.inputs[1].default_value = .9
    cam = bpy.data.cameras.new('c'); cam.type = 'ORTHO'; cam.ortho_scale = 2.45; co = bpy.data.objects.new('c', cam); s.collection.objects.link(co); co.location = (0, -6, 1.6); co.rotation_euler = (math.radians(90 - 14.5), 0, 0); s.camera = co
    for loc, en, size, col in (((-3, -4, 5), 420, 2.5, (1, .93, .8)), ((4, -3, 1), 90, 3, (.6, .75, 1)), ((0, 3, 4), 160, 3, (1, .8, .5))):
        l = bpy.data.lights.new('l', 'AREA'); l.energy = en; l.size = size; l.color = col; o = bpy.data.objects.new('l', l); o.location = loc; s.collection.objects.link(o); d = -np.array(loc, float); o.rotation_euler = __import__('mathutils').Vector(d).to_track_quat('-Z', 'Y').to_euler()
if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    for k in (sys.argv[1:] or ALL):
        setup(); mats.clear(); objs.clear(); ALL[k](); bpy.context.scene.render.filepath = f'{OUT}/ic_{k}.png'; bpy.ops.render.render(write_still=True)
