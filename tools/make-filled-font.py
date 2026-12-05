#!/usr/bin/env python3
"""Rebuilds app/assets/fonts/MaterialSymbolsRoundedFilled.ttf.

The variable Material Symbols font draws filled icons (FILL=1) from overlapping shapes,
which leaves faint seams across many of them at TV sizes. This makes a static FILL=1
copy (weight 500, as TV mode uses) with the overlaps merged, so filled icons draw solid.

  pip install fonttools skia-pathops
  tools/make-filled-font.py "/usr/share/fonts/TTF/MaterialSymbolsRounded[FILL,GRAD,opsz,wght].ttf" \\
      app/assets/fonts/MaterialSymbolsRoundedFilled.ttf

Material Symbols is © Google, Apache License 2.0 (app/assets/fonts/LICENSE-MaterialSymbols.txt).
"""

import sys

from fontTools.ttLib import TTFont
from fontTools.varLib import instancer


def main():
    if len(sys.argv) != 3:
        print(__doc__, file=sys.stderr)
        return 2
    src, out = sys.argv[1], sys.argv[2]
    font = instancer.instantiateVariableFont(
        TTFont(src), {"FILL": 1, "wght": 500, "GRAD": 0, "opsz": 24},
        overlap=instancer.OverlapMode.REMOVE, updateFontNames=False)
    for rec in font["name"].names:
        if rec.nameID in (1, 3, 4, 16):
            rec.string = "Material Symbols Rounded Filled"
        elif rec.nameID == 6:
            rec.string = "MaterialSymbolsRoundedFilled"
    font.save(out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
