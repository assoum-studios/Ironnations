#!/usr/bin/env python3
"""Download the free CC0 packs listed in tools/asset_sources.json (brief 2.1).

Usage: tools/fetch_assets.py [--only name,name] [--source kenney|quaternius|all]
                             [--zip-dir DIR] [--max-milestone N]
Keeps only the listed file types (inside the 'subdir_hint' folder when the zip
has one) plus licence/readme files, into assets/thirdparty/<name>/, and writes
assets/thirdparty/<name>/SOURCE.txt. A pack whose licence text does not say
CC0 / public domain is refused (never commit an unconfirmed licence).
"""
import argparse, io, json, os, re, shutil, sys, urllib.parse, urllib.request, zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "thirdparty")
UA = {"User-Agent": "Mozilla/5.0 (asset-fetch)"}
LICENCE_RE = re.compile(r"(licen[cs]e|readme|credits?)[^/]*\.(txt|md)$", re.I)


def get(url, binary=False):
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=600) as r:
        data = r.read()
    return data if binary else data.decode("utf-8", "replace")


def find_zip(pack):
    html = get(pack["page"])
    m = re.search(r"""(?:href=)?["']?([^"'\s>]*%s)""" % pack["zip_pattern"], html)
    if not m:
        raise RuntimeError("no zip link matching %s on %s" % (pack["zip_pattern"], pack["page"]))
    return urllib.parse.urljoin(pack["page"], m.group(1))


def licence_ok(text, expected):
    t = text.lower()
    return expected == "CC0" and ("cc0" in t or "public domain" in t or "creative commons zero" in t)


def extract(pack, data, page_html):
    z = zipfile.ZipFile(io.BytesIO(data))
    names = [n for n in z.namelist() if not n.endswith("/")]
    lic_text = "".join(z.read(n).decode("utf-8", "replace") for n in names if LICENCE_RE.search(n))
    # OpenGameArt shows the licence on the page; Kenney ships License.txt.
    if not licence_ok(lic_text, pack["license"]) and not ("opengameart.org" in pack["page"] and "license-name'>CC0<" in page_html):
        raise RuntimeError("licence of %s not confirmed as %s" % (pack["name"], pack["license"]))
    hint = pack.get("subdir_hint", "")
    keep = tuple("." + e for e in pack["keep"])
    drop = tuple(d.lower() for d in pack.get("drop", []))
    names = [n for n in names if not any(d in n.lower() for d in drop)]
    chosen = [n for n in names if n.lower().endswith(keep) and (not hint or ("/%s/" % hint.lower()) in ("/" + n.lower()))]
    if not chosen:  # zip without the expected folder: keep every matching file
        chosen = [n for n in names if n.lower().endswith(keep)]
    dest = os.path.join(OUT, pack["name"])
    shutil.rmtree(dest, ignore_errors=True)
    os.makedirs(dest)
    for n in chosen + [n for n in names if LICENCE_RE.search(n)]:
        parts = n.split("/")
        if hint and hint in parts:  # flatten everything above the hint folder
            parts = parts[parts.index(hint) + 1:]
        elif len(parts) > 1:
            parts = parts[1:] if len(set(x.split("/")[0] for x in names)) == 1 else parts
        rel = os.path.normpath(os.path.join(*parts))
        if rel.startswith("..") or os.path.isabs(rel):
            continue
        target = os.path.join(dest, rel)
        os.makedirs(os.path.dirname(target), exist_ok=True)
        with open(target, "wb") as f:
            f.write(z.read(n))
    strip_missing_images(dest)
    with open(os.path.join(dest, "SOURCE.txt"), "w") as f:
        f.write("%s by %s\nLicence: %s (confirmed)\nPage: %s\n" % (pack["name"], pack["author"], pack["license"], pack["page"]))
    return len(chosen)


def strip_missing_images(dest):
    """Drop material texture slots whose image file was not kept (e.g. the
    normal maps we skip for mobile), then compact the texture/image lists so
    Godot imports the glTF files without missing-file errors."""
    for root, _dirs, files in os.walk(dest):
        for f in files:
            if not f.lower().endswith(".gltf"):
                continue
            path = os.path.join(root, f)
            with open(path) as fh:
                g = json.load(fh)
            images = g.get("images", [])
            textures = g.get("textures", [])
            missing_img = {i for i, im in enumerate(images) if "uri" in im and not os.path.exists(os.path.join(root, urllib.parse.unquote(im["uri"])))}
            if not missing_img:
                continue
            bad_tex = {i for i, t in enumerate(textures) if t.get("source") in missing_img}
            def clean(obj):
                if isinstance(obj, dict):
                    for k in list(obj.keys()):
                        v = obj[k]
                        if isinstance(v, dict) and "index" in v and k.lower().endswith("texture") and v["index"] in bad_tex:
                            del obj[k]
                        else:
                            clean(v)
                elif isinstance(obj, list):
                    for v in obj:
                        clean(v)
            clean(g.get("materials", []))
            keep_tex = [i for i in range(len(textures)) if i not in bad_tex]
            tex_map = {old: new for new, old in enumerate(keep_tex)}
            keep_img = [i for i in range(len(images)) if i not in missing_img]
            img_map = {old: new for new, old in enumerate(keep_img)}
            g["textures"] = [dict(textures[i], source=img_map[textures[i]["source"]]) for i in keep_tex]
            g["images"] = [images[i] for i in keep_img]
            def remap(obj):
                if isinstance(obj, dict):
                    for k, v in obj.items():
                        if isinstance(v, dict) and "index" in v and k.lower().endswith("texture"):
                            v["index"] = tex_map[v["index"]]
                        else:
                            remap(v)
                elif isinstance(obj, list):
                    for v in obj:
                        remap(v)
            remap(g.get("materials", []))
            for key in ("textures", "images"):
                if not g[key]:
                    del g[key]
            with open(path, "w") as fh:
                json.dump(g, fh, indent=1)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default="")
    ap.add_argument("--source", default="all")
    ap.add_argument("--max-milestone", type=int, default=99)
    ap.add_argument("--zip-dir", default="", help="use already-downloaded zips named <name>.zip")
    a = ap.parse_args()
    packs = json.load(open(os.path.join(ROOT, "tools", "asset_sources.json")))["packs"]
    only = set(filter(None, a.only.split(",")))
    failed = []
    for p in packs:
        if only and p["name"] not in only:
            continue
        if a.source != "all" and not p["name"].startswith(a.source):
            continue
        if p["milestone"] > a.max_milestone or p.get("manual"):
            continue
        try:
            page = get(p["page"])
            local = os.path.join(a.zip_dir, p["name"] + ".zip") if a.zip_dir else ""
            data = open(local, "rb").read() if local and os.path.exists(local) else get(find_zip(p), True)
            print("%-32s %4d files" % (p["name"], extract(p, data, page)))
        except Exception as e:  # keep going, report at the end
            print("%-32s FAILED: %s" % (p["name"], e), file=sys.stderr)
            failed.append(p["name"])
    if failed:
        sys.exit("failed: " + ", ".join(failed))


if __name__ == "__main__":
    main()
