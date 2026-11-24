#!/usr/bin/env python3
"""Shows each screen the way colour blindness and the Grayscale filter show it, for the Differentiate Without Color check.

Reads the pictures `ColorCuesDeviceUITests` keeps (a result bundle from the iPhone or the Simulator, or a folder of `<name>.png` with the
hierarchy beside it as `<name>.txt`, as `TEST_RUNNER_CUE_SCREENSHOT_DIR` writes them) and makes one contact sheet per screen: each state
(as Cue looks by default, then with Differentiate Without Color on) in a row of four, as seen, in grey, with deuteranopia and with
protanopia (Machado, Oliveira and Fernandes 2009, full severity, in linear RGB).

    python3 tools/contrast/color_cues.py <result.xcresult | folder> [--out <folder>] [--width 300]

The pictures and hierarchies are also written to `<out>` as `<name>.png` / `<name>.txt`, so `tools/contrast/audit.py <out>` measures their texts.

Leads (printed, and drawn in red on the sheet's first column): in a default picture, two elements of one family (`paywall.plan.annual` and
`paywall.plan.monthly`), kind and size where one is Selected and the other isn't, whose middles are under 3:1 apart in grey: their state
may be only a colour. Read them as leads, then look at the picture: a ✓, a ring, a bar or a word beside them is a cue the measure doesn't
see. Needs Pillow (`pip3 install pillow`).
"""
import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from collections import defaultdict

from PIL import Image, ImageDraw

# Machado et al. 2009, severity 1.0, on linear RGB.
MATRICES = {
    "deuteranopia": ((0.367322, 0.860646, -0.227968), (0.280085, 0.672501, 0.047413), (-0.011820, 0.042940, 0.968881)),
    "protanopia": ((0.152286, 1.052583, -0.204868), (0.114503, 0.786281, 0.099216), (-0.003882, -0.048116, 1.051998)),
}
COLUMNS = ["as seen", "grey", "deuteranopia", "protanopia"]
DEFAULT_TAG = "default"
DWC_TAG = "DWC"
ELEMENT = re.compile(r"^\s*(\w+),\s*0x[0-9a-f]+,\s*\{\{(-?[\d.]+),\s*(-?[\d.]+)\},\s*\{([\d.]+),\s*([\d.]+)\}\}(.*)$")
LABEL = re.compile(r"label:\s*'((?:[^'\\]|\\.)*)'")
IDENT = re.compile(r"identifier:\s*'([^']*)'")


def to_linear(value):
    value /= 255
    return value / 12.92 if value <= 0.04045 else ((value + 0.055) / 1.055) ** 2.4


LINEAR = [to_linear(v) for v in range(256)]
STEPS = 4096
TO_SRGB = [round(255 * (12.92 * x if x <= 0.0031308 else 1.055 * x ** (1 / 2.4) - 0.055)) for x in (i / (STEPS - 1) for i in range(STEPS))]


def simulate(image, matrix):
    """The picture as seen through `matrix`: per channel lookups, so plain Python stays quick on a thumbnail."""
    rows = [[[m * LINEAR[v] for v in range(256)] for m in row] for row in matrix]
    top = STEPS - 1
    out = []
    for r, g, b in image.getdata():
        pixel = []
        for row in rows:
            value = row[0][r] + row[1][g] + row[2][b]
            pixel.append(TO_SRGB[0 if value <= 0 else top if value >= 1 else int(value * top)])
        out.append(tuple(pixel))
    result = Image.new("RGB", image.size)
    result.putdata(out)
    return result


def luminance(rgb):
    r, g, b = (LINEAR[c] for c in rgb)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def ratio(first, second):
    high, low = sorted((luminance(first), luminance(second)), reverse=True)
    return (high + 0.05) / (low + 0.05)


def collect(source, out):
    """Copies every picture with its hierarchy into `out` as `<name>.png` / `<name>.txt`; returns the names."""
    os.makedirs(out, exist_ok=True)
    if source.endswith(".xcresult"):
        with tempfile.TemporaryDirectory() as folder:
            subprocess.run(["xcrun", "xcresulttool", "export", "attachments", "--path", source, "--output-path", folder], check=True,
                           capture_output=True)
            with open(os.path.join(folder, "manifest.json"), encoding="utf-8") as handle:
                manifest = json.load(handle)
            for test in manifest:
                for attachment in test.get("attachments", []):
                    name = attachment.get("suggestedHumanReadableName", "")
                    exported = os.path.join(folder, attachment["exportedFileName"])
                    # XCTest adds "_<n>_<uuid>" and the extension to the name it was given.
                    name = re.sub(r"_\d+_[0-9A-F-]{36}(\.\w+)?$", "", name)
                    name = re.sub(r"\.(png|txt)$", "", name)
                    if name.endswith(" hierarchy"):
                        shutil.copy(exported, os.path.join(out, name[: -len(" hierarchy")] + ".txt"))
                    elif exported.lower().endswith((".png", ".jpg", ".jpeg")):
                        Image.open(exported).convert("RGB").save(os.path.join(out, name + ".png"))
    elif os.path.abspath(source) != os.path.abspath(out):
        for name in os.listdir(source):
            if name.endswith((".png", ".txt")):
                shutil.copy(os.path.join(source, name), os.path.join(out, name))
    return sorted(name[:-4] for name in os.listdir(out) if name.endswith(".png"))


def elements(path):
    found = []
    if not os.path.exists(path):
        return found
    for line in open(path, encoding="utf-8"):
        match = ELEMENT.match(line)
        if not match:
            continue
        kind, x, y, w, h, rest = match.groups()
        label = LABEL.search(rest)
        ident = IDENT.search(rest)
        found.append({
            "kind": kind, "frame": (float(x), float(y), float(w), float(h)), "label": label.group(1) if label else "",
            "id": ident.group(1) if ident else "", "selected": bool(re.search(r"\bSelected\b", rest)),
        })
    return found


def middle(image, frame, scale):
    """The median colour of the frame's middle third (its fill, clear of an edge or a glow around it)."""
    x, y, w, h = frame
    left, top = int((x + w / 3) * scale), int((y + h / 3) * scale)
    box = (left, top, max(left + 1, int((x + 2 * w / 3) * scale)), max(top + 1, int((y + 2 * h / 3) * scale)))
    pixels = list(image.crop(box).getdata())
    return tuple(sorted(p[i] for p in pixels)[len(pixels) // 2] for i in range(3))


def points_scale(image, items):
    """Pixels per point: the picture's width over the window's (the hierarchy's first frame at the origin)."""
    window = max((i["frame"][2] for i in items if i["frame"][:2] == (0.0, 0.0)), default=0.0)
    return image.width / window if window else image.width / 390


def family(item):
    """`paywall.plan.annual` and `paywall.plan.monthly` are one family: the same identifier up to its last part."""
    return item["id"].rsplit(".", 1)[0] if "." in item["id"] else ""


def leads(name, image, items):
    """Selected and unselected elements of one family, kind and size (so no change of shape) whose middles are under 3:1 apart in grey."""
    scale = points_scale(image, items)
    grey = image.convert("L").convert("RGB")
    groups = defaultdict(list)
    for item in items:
        x, y, w, h = item["frame"]
        # Whole on the picture: a row scrolled away or a chip folded off the edge is still in the hierarchy.
        inside = x >= 0 and y >= 0 and (x + w) * scale <= image.width and (y + h) * scale <= image.height
        if family(item) and w >= 12 and h >= 12 and inside:
            groups[(family(item), item["kind"], round(w / 4), round(h / 4))].append(item)
    found = []
    for group in groups.values():
        chosen = [i for i in group if i["selected"]]
        others = [i for i in group if not i["selected"]]
        for first in chosen:
            for second in others:
                value = ratio(middle(grey, first["frame"], scale), middle(grey, second["frame"], scale))
                if value < 3:
                    found.append((name, first, second, value))
    return found


def sheet(rows, width, marks):
    """Rows of (title, [pictures]) under each other, each picture `width` wide."""
    pad, title = 12, 26
    height = max(p.height for _, pictures in rows for p in pictures)
    columns = max(len(pictures) for _, pictures in rows)
    canvas = Image.new("RGB", (pad + columns * (width + pad), pad + len(rows) * (title + height + pad)), (24, 24, 30))
    draw = ImageDraw.Draw(canvas)
    for index, (label, pictures) in enumerate(rows):
        top = pad + index * (title + height + pad)
        draw.text((pad, top + 6), label, fill=(235, 235, 240))
        for column, picture in enumerate(pictures):
            left = pad + column * (width + pad)
            canvas.paste(picture, (left, top + title))
            if column > 0:
                draw.text((left, top + 6), COLUMNS[column], fill=(170, 170, 180))
            if column == 0:
                for box in marks.get(label, []):
                    draw.rectangle((left + box[0], top + title + box[1], left + box[2], top + title + box[3]), outline=(255, 40, 40), width=2)
    return canvas


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("source")
    parser.add_argument("--out", default="")
    parser.add_argument("--width", type=int, default=300)
    args = parser.parse_args()
    out = args.out or (args.source[: -len(".xcresult")] if args.source.endswith(".xcresult") else args.source) + "-color-cues"
    names = collect(args.source, out)
    if not names:
        print("No pictures found in " + args.source)
        return 1
    screens = defaultdict(list)
    for name in names:
        screen = re.sub(r"\s*·\s*(%s|%s)$" % (DEFAULT_TAG, DWC_TAG), "", name)
        screens[screen].append(name)
    sheets = os.path.join(out, "sheets")
    os.makedirs(sheets, exist_ok=True)
    all_leads = []
    for screen, members in sorted(screens.items()):
        # Default first, then with Differentiate Without Color.
        members.sort(key=lambda n: (n.endswith(DWC_TAG), n))
        rows, marks = [], {}
        for name in members:
            image = Image.open(os.path.join(out, name + ".png")).convert("RGB")
            thumb = image.resize((args.width, round(image.height * args.width / image.width)), Image.LANCZOS)
            rows.append((name, [thumb, thumb.convert("L").convert("RGB")] + [simulate(thumb, m) for m in MATRICES.values()]))
            if name.endswith(DWC_TAG):
                continue
            items = elements(os.path.join(out, name + ".txt"))
            found = leads(name, image, items)
            all_leads += found
            factor = points_scale(image, items) * args.width / image.width
            for _, first, second, _ in found:
                for item in (first, second):
                    x, y, w, h = (v * factor for v in item["frame"])
                    marks.setdefault(name, []).append((x, y, x + w, y + h))
        path = os.path.join(sheets, re.sub(r"[^\w.-]+", "-", screen).strip("-") + ".png")
        sheet(rows, args.width, marks).save(path)
    print("Columns: as seen · grey · deuteranopia · protanopia. Sheets in " + sheets)
    for name, first, second, value in sorted(all_leads, key=lambda lead: lead[3]):
        print(f"{value:4.2f}:1 in grey  {name}: '{first['label'] or first['id']}' (selected) vs '{second['label'] or second['id']}'")
    print(f"\n{len(names)} pictures, {len(screens)} screens, {len(all_leads)} leads (selected vs not, under 3:1 in grey, same kind and size)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
