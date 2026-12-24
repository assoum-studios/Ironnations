#!/usr/bin/env python3
"""Copy the Quaternius Medieval Village pieces the game uses into
assets/models/kit/ (shipped in the APK), with base-colour textures shrunk to
512 px and roughness/ORM maps left out, so buildings stay light on phones.

Run after: python3 tools/fetch_assets.py --only quaternius_medieval_village
"""
import json, os, shutil, sys
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "assets/thirdparty/quaternius_medieval_village")
DST = os.path.join(ROOT, "assets/models/kit")
SIZE = 512
PIECES = """
Wall_Plaster_Straight Wall_Plaster_WoodGrid Wall_Plaster_Door_Round Wall_Plaster_Window_Wide_Round
Wall_Plaster_Window_Thin_Round Wall_Plaster_Straight_Base Wall_UnevenBrick_Straight Wall_UnevenBrick_Door_Round
Wall_UnevenBrick_Window_Wide_Round Wall_Arch Corner_Exterior_Wood Corner_Exterior_Brick
Roof_RoundTiles_4x4 Roof_RoundTiles_4x6 Roof_RoundTiles_4x8 Roof_RoundTiles_6x6 Roof_RoundTiles_6x8
Roof_RoundTiles_8x8 Roof_Tower_RoundTiles Floor_WoodDark Floor_Brick Prop_Chimney Prop_Crate Prop_Wagon
Prop_WoodenFence_Single Prop_Support Prop_Vine2 Window_Wide_Round1 Window_Thin_Round1
WindowShutters_Wide_Round_Open Door_1_Round Balcony_Simple_Straight Overhang_Plaster_Long Prop_MetalFence_Simple
""".split()

sys.path.insert(0, os.path.join(ROOT, "tools"))
from fetch_assets import strip_missing_images  # noqa: E402


def main():
    if os.path.isdir(DST):
        shutil.rmtree(DST)
    os.makedirs(DST)
    images = set()
    for p in PIECES:
        g = json.load(open(os.path.join(SRC, p + ".gltf")))
        for b in g["buffers"]:
            shutil.copy(os.path.join(SRC, b["uri"]), DST)
        for im in g.get("images", []):
            if "BaseColor" in im["uri"] or "VineLeaf" in im["uri"]:
                images.add(im["uri"])
        shutil.copy(os.path.join(SRC, p + ".gltf"), DST)
    for uri in sorted(images):
        im = Image.open(os.path.join(SRC, uri))
        im.thumbnail((SIZE, SIZE), Image.LANCZOS)
        im.save(os.path.join(DST, uri), optimize=True)
    # Age variants of the roof tiles: straw (Dawn huts) and slate (Crowns).
    from PIL import ImageOps
    tiles = Image.open(os.path.join(DST, "T_RoundTiles_BaseColor.png")).convert("RGB")
    grey = ImageOps.grayscale(tiles)
    ImageOps.colorize(grey, black="#4a3412", white="#f2d58a").save(os.path.join(DST, "T_RoundTiles_Straw.png"), optimize=True)
    ImageOps.colorize(grey, black="#1e2733", white="#b9c6d6").save(os.path.join(DST, "T_RoundTiles_Slate.png"), optimize=True)
    strip_missing_images(DST)
    shutil.copy(os.path.join(SRC, "SOURCE.txt"), DST)
    lic = os.path.join(SRC, "License_Standard.txt")
    if os.path.exists(lic):
        shutil.copy(lic, DST)
    print("kit: %d pieces, %d textures" % (len(PIECES), len(images)))


if __name__ == "__main__":
    main()
