#!/usr/bin/env python3
"""Makes packages/phone_parts/fonts/PhoneIcons.ttf and its lib/src/icons.dart from Lucide's icon font.

  pip install fonttools
  python3 tool/build_icons.py <folder with lucide.ttf and codepoints.json>

The folder is `assets` in the lucide_icons_flutter package or `font` in lucide-static.
To add an icon, add its Lucide name below and run this again.
"""
import json
import sys

from fontTools.subset import Subsetter
from fontTools.ttLib import TTFont

# Lucide name -> name in the app (None: the same name in camelCase).
ICONS = {
    'house': None, 'user': None, 'message-circle': None, 'search': None, 'sparkles': None,
    'camera': None, 'check': None, 'x': 'close', 'clock': None, 'chevron-right': None,
    'chevron-left': None, 'id-card': None, 'send': None, 'phone': None, 'file-text': None,
    'landmark': None, 'lock': None, 'log-out': 'signOut', 'bell': None, 'copy': None,
    'circle-alert': 'alert', 'info': None, 'shield-check': None, 'rotate-ccw': None,
    'plus': None, 'scan-face': None, 'fingerprint': None, 'inbox': None, 'calendar': None,
    'star': None, 'briefcase': None, 'history': None, 'square-pen': 'write',
    'paperclip': None, 'arrow-up': None, 'eye': None, 'eye-off': None, 'user-plus': None,
    'square': 'stop', 'life-buoy': None,
}


def camel(name):
    first, *rest = name.split('-')
    return first + ''.join(r.title() for r in rest)


def main():
    folder = sys.argv[1]
    points = json.load(open(folder + '/codepoints.json'))
    missing = [i for i in ICONS if i not in points]
    if missing:
        sys.exit('Not in this Lucide version: ' + ', '.join(missing))
    codes = {i: int(points[i]) for i in ICONS}
    font = TTFont(folder + '/lucide.ttf')
    del font['GSUB']  # Its ligatures are not used, and they do not subset.
    subset = Subsetter()
    subset.populate(unicodes=codes.values())
    subset.subset(font)
    # Lucide's file says every icon starts at the left edge, which pushes narrow
    # ones, such as the back arrow, off centre. Say where each really starts.
    glyphs = font['glyf']
    for name, (width, _) in list(font['hmtx'].metrics.items()):
        glyph = glyphs[name]
        glyph.recalcBounds(glyphs)
        font['hmtx'][name] = (width, getattr(glyph, 'xMin', 0))
    font.save('packages/phone_parts/fonts/PhoneIcons.ttf')
    lines = [
        "import 'package:flutter/widgets.dart';", '',
        "/// The prototype's thin line icons (Lucide, ISC licence in",
        '/// fonts/LICENSE-lucide.txt). Made by tool/build_icons.py: add an icon there.',
        'abstract final class AppIcons {', "  static const _family = 'PhoneIcons';", "  static const _package = 'phone_parts';", '',
    ]
    for name, code in codes.items():
        lines.append('  static const %s = IconData(0x%x, fontFamily: _family, fontPackage: _package);' % (ICONS[name] or camel(name), code))
    open('packages/phone_parts/lib/src/icons.dart', 'w').write('\n'.join(lines + ['}', '']))


main()
