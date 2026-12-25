#!/usr/bin/env python3
"""Draw the HUD and command icons (brief 3.2: gold and bronze metal, dark
outline, bold and readable when small). Output: assets/ui/icons/<name>.png,
128 px, drawn at 4x and scaled down. Run: python3 tools/make_icons.py
"""
import math
import os
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets/ui/icons")
S = 512           # drawing size
OUTLINE = (20, 16, 12, 255)
GOLD = (233, 190, 92, 255)
GOLD_D = (168, 120, 40, 255)
BRONZE = (176, 108, 52, 255)
WOOD = (150, 96, 54, 255)
WOOD_L = (196, 140, 86, 255)
WOOD_D = (98, 60, 32, 255)
WHEAT = (240, 200, 90, 255)
STEEL = (170, 180, 192, 255)
STEEL_D = (96, 104, 116, 255)
ORE = (120, 128, 140, 255)
BLUE = (110, 170, 240, 255)
PARCH = (243, 233, 210, 255)
RED = (214, 72, 52, 255)
GREEN = (110, 190, 90, 255)
W = 18            # outline width at drawing size


def canvas():
    return Image.new("RGBA", (S, S), (0, 0, 0, 0))


def finish(img, name):
    # soft drop shadow, then downscale
    alpha = img.getchannel("A")
    shadow = Image.new("RGBA", img.size, (0, 0, 0, 0))
    shadow.putalpha(alpha.point(lambda a: int(a * 0.55)))
    shadow = shadow.filter(ImageFilter.GaussianBlur(10))
    base = Image.new("RGBA", img.size, (0, 0, 0, 0))
    base.alpha_composite(shadow, (8, 12))
    base.alpha_composite(img)
    base.resize((128, 128), Image.LANCZOS).save(os.path.join(OUT, name + ".png"), optimize=True)


def poly(d, pts, fill):
    d.polygon(pts, fill=fill, outline=OUTLINE, width=W)


def ell(d, box, fill):
    d.ellipse(box, fill=fill, outline=OUTLINE, width=W)


def rect(d, box, fill, r=20):
    d.rounded_rectangle(box, r, fill=fill, outline=OUTLINE, width=W)


def harvest():
    img = canvas(); d = ImageDraw.Draw(img)
    for ang in (-28, -12, 0, 12, 28):
        a = math.radians(ang)
        x0, y0 = 256, 430
        x1, y1 = 256 + math.sin(a) * 300, 430 - math.cos(a) * 300
        d.line((x0, y0, x1, y1), fill=OUTLINE, width=34)
        d.line((x0, y0, x1, y1), fill=GOLD_D, width=14)
        for k in range(4):
            t = 0.55 + k * 0.13
            cx, cy = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
            for side in (-1, 1):
                bx = cx + side * 26 * math.cos(a)
                by = cy + side * 26 * math.sin(a)
                ell(d, (bx - 22, by - 34, bx + 22, by + 34), WHEAT)
    rect(d, (170, 300, 342, 360), BRONZE, 14)
    return img


def lumber():
    img = canvas(); d = ImageDraw.Draw(img)
    for (cx, cy) in ((180, 330), (332, 330), (256, 200)):
        rect(d, (cx - 160, cy - 62, cx + 60, cy + 62), WOOD, 40)
        ell(d, (cx + 10, cy - 62, cx + 120, cy + 62), WOOD_L)
        ell(d, (cx + 45, cy - 22, cx + 85, cy + 22), WOOD)
    return img


def coin():
    img = canvas(); d = ImageDraw.Draw(img)
    ell(d, (96, 150, 456, 470), GOLD_D)
    ell(d, (70, 60, 430, 400), GOLD)
    d.ellipse((140, 130, 360, 330), outline=GOLD_D, width=16)
    d.text((0, 0), "")
    poly(d, [(250, 170), (290, 230), (250, 290), (210, 230)], WHEAT)
    return img


def ore():
    img = canvas(); d = ImageDraw.Draw(img)
    poly(d, [(80, 380), (130, 220), (240, 140), (360, 170), (440, 300), (400, 420), (190, 450)], ORE)
    poly(d, [(170, 260), (240, 200), (300, 250), (250, 320)], STEEL)
    poly(d, [(300, 330), (350, 290), (390, 350), (340, 390)], (210, 160, 90, 255))
    poly(d, [(130, 360), (170, 330), (200, 380)], STEEL)
    return img


def insight():
    img = canvas(); d = ImageDraw.Draw(img)
    poly(d, [(60, 150), (256, 190), (256, 450), (60, 410)], PARCH)
    poly(d, [(452, 150), (256, 190), (256, 450), (452, 410)], PARCH)
    for k in range(4):
        y = 230 + k * 45
        d.line((100, y - 8, 220, y + 14), fill=(120, 100, 70, 255), width=10)
        d.line((292, y + 14, 412, y - 8), fill=(120, 100, 70, 255), width=10)
    ell(d, (200, 40, 312, 152), BLUE)
    return img


def pop():
    img = canvas(); d = ImageDraw.Draw(img)
    for (cx, s, c) in ((170, 0.8, BRONZE), (342, 0.8, BRONZE), (256, 1.0, GOLD)):
        r = 62 * s
        top = 120 if s == 1.0 else 160
        ell(d, (cx - r, top, cx + r, top + 2 * r), c)
        b = top + 2 * r + 10
        d.pieslice((cx - 120 * s, b, cx + 120 * s, b + 260 * s), 180, 360, fill=c, outline=OUTLINE, width=W)
    return img


def hammer():
    img = canvas(); d = ImageDraw.Draw(img)
    poly(d, [(150, 420), (190, 460), (360, 250), (320, 210)], WOOD)
    poly(d, [(230, 120), (330, 60), (450, 200), (350, 260)], STEEL)
    poly(d, [(330, 60), (390, 80), (470, 170), (450, 200)], STEEL_D)
    return img


def move():
    img = canvas(); d = ImageDraw.Draw(img)
    poly(d, [(256, 50), (430, 240), (320, 240), (320, 450), (192, 450), (192, 240), (82, 240)], GREEN)
    return img


def stop():
    img = canvas(); d = ImageDraw.Draw(img)
    pts = [(256 + 190 * math.cos(math.radians(22.5 + 45 * i)), 256 + 190 * math.sin(math.radians(22.5 + 45 * i))) for i in range(8)]
    poly(d, pts, RED)
    rect(d, (170, 226, 342, 286), PARCH, 10)
    return img


def gather():
    img = canvas(); d = ImageDraw.Draw(img)
    poly(d, [(130, 430), (170, 460), (380, 160), (340, 130)], WOOD)
    d.arc((200, 40, 470, 300), 200, 330, fill=OUTLINE, width=60)
    d.arc((200, 40, 470, 300), 200, 330, fill=STEEL, width=30)
    return img


def demolish():
    img = canvas(); d = ImageDraw.Draw(img)
    poly(d, [(110, 160), (160, 110), (256, 206), (352, 110), (402, 160), (306, 256), (402, 352), (352, 402), (256, 306), (160, 402), (110, 352), (206, 256)], RED)
    return img


def rally():
    img = canvas(); d = ImageDraw.Draw(img)
    rect(d, (150, 60, 190, 460), WOOD, 10)
    poly(d, [(190, 80), (420, 150), (190, 250)], GOLD)
    ell(d, (110, 420, 230, 480), BRONZE)
    return img


def advance():
    img = canvas(); d = ImageDraw.Draw(img)
    for y in (230, 90):
        poly(d, [(256, y), (440, y + 160), (380, y + 220), (256, y + 110), (132, y + 220), (72, y + 160)], GOLD)
    return img


def research():
    img = canvas(); d = ImageDraw.Draw(img)
    rect(d, (110, 70, 400, 450), BRONZE, 24)
    rect(d, (150, 100, 380, 420), PARCH, 16)
    for k in range(5):
        y = 160 + k * 50
        d.line((190, y, 340, y), fill=(120, 100, 70, 255), width=12)
    return img


def idle():
    img = canvas(); d = ImageDraw.Draw(img)
    ell(d, (186, 70, 326, 210), WOOD_L)
    d.pieslice((116, 220, 396, 560), 180, 360, fill=BRONZE, outline=OUTLINE, width=W)
    d.text((0, 0), "")
    ell(d, (330, 40, 470, 180), GOLD)
    d.line((400, 75, 400, 120), fill=OUTLINE, width=22)
    d.line((400, 120, 435, 140), fill=OUTLINE, width=22)
    return img


def cancel():
    img = canvas(); d = ImageDraw.Draw(img)
    ell(d, (70, 70, 442, 442), RED)
    d.line((175, 175, 337, 337), fill=PARCH, width=50)
    d.line((337, 175, 175, 337), fill=PARCH, width=50)
    return img


def confirm():
    img = canvas(); d = ImageDraw.Draw(img)
    ell(d, (70, 70, 442, 442), GREEN)
    d.line((160, 260, 230, 340), fill=PARCH, width=54)
    d.line((220, 345, 360, 170), fill=PARCH, width=54)
    return img


def market():
    img = canvas(); d = ImageDraw.Draw(img)
    rect(d, (120, 230, 392, 450), WOOD, 12)
    poly(d, [(80, 240), (256, 80), (432, 240)], RED)
    ell(d, (200, 300, 312, 412), GOLD)
    return img


def pause():
    img = canvas(); d = ImageDraw.Draw(img)
    rect(d, (130, 90, 225, 420), PARCH, 16)
    rect(d, (287, 90, 382, 420), PARCH, 16)
    return img


def play():
    img = canvas(); d = ImageDraw.Draw(img)
    poly(d, [(150, 80), (430, 256), (150, 432)], PARCH)
    return img


def _sword(d, angle, col=STEEL):
    # blade from the centre outwards at angle (degrees), hilt at the centre
    a = math.radians(angle)
    ux, uy = math.cos(a), math.sin(a)
    px, py = -uy, ux
    def P(t, w):
        return (256 + ux * t + px * w, 256 + uy * t + py * w)
    poly(d, [P(-150, -26), P(140, -26), P(200, 0), P(140, 26), P(-150, 26)], col)
    poly(d, [P(-170, -80), P(-140, -80), P(-140, 80), P(-170, 80)], GOLD)
    poly(d, [P(-250, -20), P(-170, -20), P(-170, 20), P(-250, 20)], WOOD)


def attack():
    img = canvas(); d = ImageDraw.Draw(img)
    _sword(d, -45 + 180 + 90)
    _sword(d, -135 + 180 - 90)
    return img


def _shield(d, col):
    poly(d, [(256, 60), (420, 120), (400, 300), (256, 460), (112, 300), (92, 120)], col)


def aggressive():
    img = canvas(); d = ImageDraw.Draw(img)
    _sword(d, -90, STEEL)
    poly(d, [(80, 360), (256, 250), (432, 360), (432, 430), (256, 320), (80, 430)], RED)
    return img


def defensive():
    img = canvas(); d = ImageDraw.Draw(img)
    _shield(d, BLUE)
    poly(d, [(256, 120), (360, 160), (346, 290), (256, 390)], (80, 130, 200, 255))
    return img


def hold():
    img = canvas(); d = ImageDraw.Draw(img)
    rect(d, (90, 330, 422, 430), BRONZE, 16)
    poly(d, [(236, 60), (276, 60), (276, 330), (236, 330)], WOOD)
    poly(d, [(276, 70), (420, 120), (276, 170)], RED)
    return img


def release():
    img = canvas(); d = ImageDraw.Draw(img)
    rect(d, (70, 150, 300, 440), WOOD_L, 10)
    rect(d, (130, 250, 240, 440), WOOD_D, 40)
    poly(d, [(280, 200), (400, 200), (400, 130), (480, 260), (400, 390), (400, 320), (280, 320)], GREEN)
    return img


def wall():
    img = canvas(); d = ImageDraw.Draw(img)
    for i in range(5):
        x = 70 + i * 76
        poly(d, [(x, 450), (x, 170), (x + 38, 110), (x + 76, 170), (x + 76, 450)], WOOD if i % 2 == 0 else WOOD_L)
    return img


def main():
    os.makedirs(OUT, exist_ok=True)
    for fn in (harvest, lumber, coin, ore, insight, pop, hammer, move, stop, gather, demolish, rally,
               advance, research, idle, cancel, confirm, market, pause, play, attack, aggressive, defensive, hold, release, wall):
        finish(fn(), fn.__name__)
    print("icons written to", OUT)


if __name__ == "__main__":
    main()
