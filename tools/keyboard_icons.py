"""Draws the icon keys of the on-screen keyboard (api.ui.keyboard): clear, cancel, confirm, caps lock and erase, white on clear, side by side.
Writes res/keyboard.texture and res/keyboard.material.

Usage: python tools/keyboard_icons.py [path to HD1-LuaModdingSkill]. The texture writer is that repository's
tools/encyclopedia.py, which makes the pictures of mods. Needs Pillow and resvg_py.
"""
import io
import struct
import sys
from pathlib import Path

import resvg_py
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SKILL = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT.parents[2] / "Modding/HD1-LuaModdingSkill"
sys.path.insert(0, str(SKILL / "tools"))
from encyclopedia import murmur64, texture  # noqa: E402

SIDE, WIDE = 64, 512
# An eraser on its line, a cross, a check, an arrow up, and the key that erases a letter, each 100 wide.
ICONS = (
    '<g transform="rotate(-45 50 42)"><path d="M18 26H44V58H18zM50 26H84V58H50z"/></g><path d="M14 82H86V92H14z"/>',
    '<path fill="none" stroke="#fff" stroke-width="17" d="M18 18 82 82M82 18 18 82"/>',
    '<path fill="none" stroke="#fff" stroke-width="17" d="M12 52 38 78 88 24"/>',
    '<path d="M50 8 92 52H68V90H32V52H8z"/>',
    '<path fill-rule="evenodd" d="M34 18H96V82H34L4 50zM48 34 42 40 52 50 42 60 48 66 58 56 68 66 74 60 64 50 74 40 68 34 58 44z"/>',
)
# The material of the game's font: a white picture in the color it is drawn with.
VERSION, TEMPLATE, DIFFUSE_MAP, VARIABLE = 10, 0xba25de35, 0x3aa8b87e, 0x46f80ade

atlas = Image.new("RGBA", (WIDE, SIDE), (255, 255, 255, 0))
for i, shape in enumerate(ICONS):
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100"><g fill="#fff">{shape}</g></svg>'
    image = Image.open(io.BytesIO(bytes(resvg_py.svg_to_bytes(svg_string=svg, width=SIDE * 4, height=SIDE * 4)))).convert("RGBA")
    alpha = image.getchannel("A").resize((SIDE, SIDE), Image.Resampling.LANCZOS)
    atlas.paste(Image.merge("RGBA", (*[Image.new("L", alpha.size, 255)] * 3, alpha)), (i * SIDE, 0))
(ROOT / "res/keyboard.texture").write_bytes(texture(atlas))
tex = murmur64("obsidian/keyboard/icons")
(ROOT / "res/keyboard.material").write_bytes(struct.pack("<2I", VERSION, 1) + struct.pack(
    "<4I2IQ5I", murmur64("obsidian_keyboard") >> 32, TEMPLATE, 0, 0, 1, DIFFUSE_MAP, tex, 1, VARIABLE, 0, 0, 0))
