#!/usr/bin/env python3
"""Packs each Quaternius character texture (512 px) and its weapon texture into one
1024x512 atlas. Alpha holds the team-colour mask: saturated cloth that is not skin,
wood or leather (hue outside 12-55 degrees). Run from the repo root."""
import colorsys, sys
from PIL import Image

SRC = "assets/thirdparty/_src/rpg/"
OUT = "assets/models/units/"
CHARS = {"monk": ("Monk", None), "warrior": ("Warrior", "Warrior_Sword"), "ranger": ("Ranger", "Ranger_Bow"),
         "rogue": ("Rogue", "Rogue_Dagger"), "cleric": ("Cleric", "Cleric_Staff")}

# Extra per-character cloth that takes team colour (hue range, min saturation).
EXTRA = {"monk": (38, 75, 0.22), "warrior": (185, 250, 0.04), "ranger": (135, 200, 0.2)}

def mask(px, key):
    r, g, b = px[0] / 255, px[1] / 255, px[2] / 255
    h, s, v = colorsys.rgb_to_hsv(r, g, b)
    deg = h * 360
    if key in EXTRA:
        lo, hi, smin = EXTRA[key]
        if lo <= deg <= hi and s >= smin and v > 0.2:
            return 255
    if s > 0.38 and v > 0.18 and not (12 <= deg <= 55):
        return 255
    if s < 0.12 and v > 0.78:   # white cloth (Cleric/Monk robes) takes the colour lightly
        return 110
    return 0

for key, (body, weapon) in CHARS.items():
    atlas = Image.new("RGBA", (1024, 512))
    b = Image.open(SRC + body + "_Texture.png").convert("RGB").resize((512, 512), Image.LANCZOS)
    atlas.paste(b, (0, 0))
    if weapon:
        w = Image.open(SRC + weapon + "_Texture.png").convert("RGB").resize((512, 512), Image.LANCZOS)
        atlas.paste(w, (512, 0))
    px = atlas.load()
    n = 0
    for y in range(512):
        for x in range(512):   # weapons never take team colour
            p = px[x, y]
            a = mask(p, key)
            n += a > 0
            px[x, y] = (p[0], p[1], p[2], 255 - a)   # stored inverted: opaque = no team colour
    atlas.save(OUT + key + "_tex.png")
    if len(sys.argv) > 1:
        atlas.getchannel("A").save(sys.argv[1] + key + "_mask.png")
    print(key, "team mask %.1f%%" % (100 * n / (512 * 512)))
