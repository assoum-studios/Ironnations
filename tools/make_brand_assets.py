#!/usr/bin/env python3
"""Generate app icons, splash and trimmed logos from the owner's brand files.

Brief section 3.1: 512x512 Play icon (shield on background, square corners),
Android adaptive icon layers (shield inside the ~61% safe zone), legacy icon
and splash screen. Run from the repo root:  python3 tools/make_brand_assets.py
Requires Pillow.
"""
from pathlib import Path
from PIL import Image, ImageFilter, ImageChops

ROOT = Path(__file__).resolve().parent.parent
BRAND = ROOT / "assets" / "brand"
OUT = BRAND / "generated"
SAFE_ZONE = 0.61  # Android adaptive icon safe zone: a CIRCLE of 66dp in 108dp
SHIELD_IN_SAFE = 0.54  # shield bounding box so its corners stay inside that circle


def trim(img: Image.Image, pad: int = 8) -> Image.Image:
    alpha = img.getchannel("A").point(lambda a: 255 if a > 10 else 0)
    box = alpha.getbbox()
    l, t, r, b = box
    return img.crop((max(l - pad, 0), max(t - pad, 0), min(r + pad, img.width), min(b + pad, img.height)))


def fit(img: Image.Image, max_side: int) -> Image.Image:
    s = max_side / max(img.size)
    return img.resize((max(1, round(img.width * s)), max(1, round(img.height * s))), Image.LANCZOS)


def centered(canvas: Image.Image, img: Image.Image) -> Image.Image:
    c = canvas.copy()
    c.alpha_composite(img, ((c.width - img.width) // 2, (c.height - img.height) // 2))
    return c


def glow(img: Image.Image, radius: int, color=(242, 140, 40), strength: float = 0.8) -> Image.Image:
    a = img.getchannel("A").filter(ImageFilter.GaussianBlur(radius))
    a = a.point(lambda v: int(min(255, v * strength)))
    g = Image.new("RGBA", img.size, color + (0,))
    g.putalpha(a)
    return g


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    shield = trim(Image.open(BRAND / "app_icon_shield_foreground.png").convert("RGBA"))
    bg = Image.open(BRAND / "app_icon_background.png").convert("RGBA")
    word = trim(Image.open(BRAND / "wordmark_iron_nations.png").convert("RGBA"))
    studio = trim(Image.open(BRAND / "assoum_studios_logo.png").convert("RGBA"))

    word.save(OUT / "wordmark_trimmed.png")
    fit(shield, 512).save(OUT / "shield_512.png")
    studio.save(OUT / "studio_logo_trimmed.png")

    # Google Play icon: 512x512, square corners, shield on the background.
    play = bg.resize((512, 512), Image.LANCZOS)
    s = fit(shield, int(512 * 0.78))
    play = centered(play, glow(Image.new("RGBA", play.size, (0, 0, 0, 0)), 1))
    pad = Image.new("RGBA", play.size, (0, 0, 0, 0))
    pad = centered(pad, s)
    play.alpha_composite(glow(pad, 18, strength=0.6))
    play.alpha_composite(pad)
    play.convert("RGB").save(OUT / "icon_play_512.png")

    # Adaptive icon layers, 432x432 (Godot's expected size).
    fg = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    fg = centered(fg, fit(shield, int(432 * SHIELD_IN_SAFE)))
    fg.save(OUT / "icon_adaptive_foreground_432.png")
    bg.resize((432, 432), Image.LANCZOS).convert("RGB").save(OUT / "icon_adaptive_background_432.png")
    mono = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    m = fit(shield, int(432 * SHIELD_IN_SAFE))
    white = Image.new("RGBA", m.size, (255, 255, 255, 255))
    white.putalpha(m.getchannel("A"))
    mono = centered(mono, white)
    mono.save(OUT / "icon_monochrome_432.png")

    # Legacy launcher icon 192x192.
    leg = bg.resize((192, 192), Image.LANCZOS)
    leg = centered(leg, fit(shield, int(192 * 0.74)))
    leg.convert("RGB").save(OUT / "icon_legacy_192.png")

    # Splash: glowing shield on transparent canvas (Godot fills deep navy behind it).
    sp = Image.new("RGBA", (720, 720), (0, 0, 0, 0))
    sh = fit(shield, 440)
    layer = centered(Image.new("RGBA", sp.size, (0, 0, 0, 0)), sh)
    sp.alpha_composite(glow(layer, 40, strength=0.55))
    sp.alpha_composite(layer)
    sp.save(OUT / "splash.png")

    # Masks check images (round / squircle / square) for the checklist in brief 24.
    preview = Image.new("RGBA", (432 * 3 + 40, 432), (30, 30, 30, 255))
    full = Image.open(OUT / "icon_adaptive_background_432.png").convert("RGBA")
    full.alpha_composite(fg)
    for i, shape in enumerate(["circle", "squircle", "square"]):
        mask = Image.new("L", (432, 432), 0)
        from PIL import ImageDraw
        d = ImageDraw.Draw(mask)
        inset = 432 * (1 - 72 / 108) / 2  # launchers show the central 72dp
        box = (inset, inset, 432 - inset, 432 - inset)
        if shape == "circle":
            d.ellipse(box, fill=255)
        elif shape == "squircle":
            d.rounded_rectangle(box, radius=90, fill=255)
        else:
            d.rectangle(box, fill=255)
        tile = Image.new("RGBA", (432, 432), (30, 30, 30, 255))
        tile.paste(full, (0, 0), mask)
        preview.alpha_composite(tile, (i * (432 + 20), 0))
    (ROOT / "docs" / "checks").mkdir(parents=True, exist_ok=True)
    preview.convert("RGB").save(ROOT / "docs" / "checks" / "icon_masks.png")
    print("Brand assets written to", OUT)


if __name__ == "__main__":
    main()
