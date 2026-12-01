#!/usr/bin/env python3
"""Cut the panel's five static font files from a variable font.

  python3 fonts/make_fonts.py <VariableFont.ttf> [out_dir]

Writes Panel-{Light,Regular,Medium,Semibold,Bold}.ttf with PostScript names Panel-<Weight>,
Latin-only (about 100 KB each). iOS 8 can't use variable fonts and needs every weight to have
its own PostScript name, hence this. The repo ships these cut from Inter (OFL, see OFL.txt).
To use SF Pro instead, run it on your own copy of SF-Pro.ttf; don't commit the result
(Apple's license doesn't allow redistributing it). Needs: pip install fonttools
"""
import sys
from pathlib import Path
from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

WEIGHTS = [("Light", 300, "display"), ("Regular", 400, "text"), ("Medium", 500, "text"),
           ("Semibold", 600, "display"), ("Bold", 700, "display")]
LATIN = list(range(0x20, 0x17F)) + [0x2013, 0x2014, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2026, 0x2190,
                                    0x2191, 0x2192, 0x2193, 0x2194, 0x00D7, 0x00B0, 0x2212, 0x2264, 0x2265,
                                    0x25CF, 0x2713, 0x2715]


def main(src, out):
    out.mkdir(parents=True, exist_ok=True)
    axes = {a.axisTag: a for a in TTFont(src)["fvar"].axes}
    for style, wght, size in WEIGHTS:
        loc = {}
        for tag, a in axes.items():
            if tag == "wght":
                loc[tag] = max(a.minValue, min(a.maxValue, wght))
            elif tag == "opsz":   # small text vs large display optical size
                loc[tag] = a.minValue if size == "text" else a.maxValue
            else:
                loc[tag] = a.defaultValue
        f = instancer.instantiateVariableFont(TTFont(src), loc)
        opts = subset.Options()
        opts.layout_features = ["kern", "liga", "tnum", "case"]
        opts.name_IDs = ["*"]
        opts.notdef_outline = True
        s = subset.Subsetter(opts)
        s.populate(unicodes=LATIN)
        s.subset(f)
        for t in ("STAT", "MVAR", "HVAR", "avar", "trak", "MERG", "meta"):
            if t in f:
                del f[t]
        n = f["name"]
        for rec in list(n.names):
            v = {1: "Panel", 16: "Panel", 2: style, 17: style, 4: f"Panel {style}", 6: f"Panel-{style}",
                 3: f"Panel-{style};homelab-panel"}.get(rec.nameID)
            if v:
                n.setName(v, rec.nameID, rec.platformID, rec.platEncID, rec.langID)
        f["OS/2"].usWeightClass = wght
        f.save(out / f"Panel-{style}.ttf")
        print(f"Panel-{style}.ttf", loc)


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    main(sys.argv[1], Path(sys.argv[2]) if len(sys.argv) > 2 else Path(__file__).parent)
