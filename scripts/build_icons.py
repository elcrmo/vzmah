#!/usr/bin/env python3
"""Copies the icons of the free packs into Shared/Icons.xcassets.

Usage: build_icons.py PACKS, where PACKS holds the unpacked npm packages
@phosphor-icons/core (MIT), @tabler/icons (MIT), @material-symbols/svg-400
(Apache 2.0) and @fluentui/svg-icons (MIT), each in a directory named like
_phosphor-icons_core.
"""
import json
import pathlib
import re
import shutil
import sys

ICONS = ["shift", "shiftOn", "caps", "backspace", "enter", "globe", "emoji", "copy", "cut", "paste",
         "cursorStart", "cursorEnd", "hide", "settings", "plus"]
PHOSPHOR = ["arrow-fat-up", "arrow-fat-up/fill", "arrow-fat-line-up/fill", "backspace", "arrow-elbow-down-left", "globe",
            "smiley", "copy", "scissors", "clipboard-text", "arrow-line-left", "arrow-line-right", "caret-down",
            "gear-six", "plus"]
MATERIAL = ["shift", "shift-fill", "shift_lock-fill", "backspace", "keyboard_return", "language", "mood", "content_copy",
            "content_cut", "content_paste", "first_page", "last_page", "keyboard_hide", "settings", "add"]
TABLER = ["outline/arrow-big-up", "filled/arrow-big-up", "filled/arrow-big-up-line", "outline/backspace",
          "outline/corner-down-left", "outline/world", "outline/mood-smile", "outline/copy", "outline/cut",
          "outline/clipboard-text", "outline/arrow-bar-to-left", "outline/arrow-bar-to-right", "outline/keyboard-hide",
          "outline/settings", "outline/plus"]
FLUENT = ["keyboard_shift", "keyboard_shift/", "keyboard_shift_uppercase/", "backspace", "arrow_enter_left", "globe",
          "emoji", "copy", "cut", "clipboard_paste", "arrow_previous", "arrow_next", "keyboard_dock", "settings", "add"]


def phosphor(weight):
    def path(name):
        name, _, own = name.partition("/")
        # A filled line is no thicker, so line icons are bold among filled ones.
        kind = own or ("bold" if weight == "fill" and name in ("arrow-elbow-down-left", "caret-down", "plus", "globe",
                                                               "arrow-line-left", "arrow-line-right", "scissors") else weight)
        return f"_phosphor-icons_core/package/assets/{kind}/{name}-{kind}.svg"
    return list(map(path, PHOSPHOR))


SETS = {
    "thin": phosphor("light"),
    "filled": phosphor("fill"),
    "round": [f"_tabler_icons/package/icons/{name}.svg" for name in TABLER],
    "material": [f"_material-symbols_svg-400/package/rounded/{name}{'' if name.endswith('-fill') else '-fill'}.svg"
                 if name != "shift" else "_material-symbols_svg-400/package/rounded/shift.svg" for name in MATERIAL],
    "fluent": [f"_fluentui_svg-icons/package/icons/{name.rstrip('/')}_24_{'filled' if name.endswith('/') else 'regular'}.svg"
               for name in FLUENT],
}


def main():
    packs = pathlib.Path(sys.argv[1])
    catalog = pathlib.Path(__file__).parent.parent / "Shared/Icons.xcassets"
    shutil.rmtree(catalog, ignore_errors=True)
    info = {"author": "xcode", "version": 1}
    catalog.mkdir()
    (catalog / "Contents.json").write_text(json.dumps({"info": info}))
    for name, files in SETS.items():
        for icon, file in zip(ICONS, files, strict=True):
            svg = (packs / file).read_text().replace("currentColor", "#000")
            tag = re.search(r"<svg[^>]*>", svg).group()
            sized = re.sub(r'\s(width|height)="[^"]*"', "", tag).replace("<svg", '<svg width="24" height="24"', 1)
            folder = catalog / f"{name}-{icon}.imageset"
            folder.mkdir()
            (folder / "icon.svg").write_text(svg.replace(tag, sized))
            (folder / "Contents.json").write_text(json.dumps({
                "images": [{"filename": "icon.svg", "idiom": "universal"}], "info": info,
                "properties": {"preserves-vector-representation": True, "template-rendering-intent": "template"}}))


main()
