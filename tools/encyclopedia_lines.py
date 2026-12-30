"""Draws res/encyclopedia_lines.texture: the pale lines of a screen that the Encyclopedia's shader lays over a picture, one every
5 rows and stronger toward the middle, which makes a band that rolls down, as over the game's own pictures.

Usage: python tools/encyclopedia_lines.py [path to HD1-LuaModdingSkill]. The texture writer is that repository's
tools/encyclopedia.py, which makes the pictures of mods.
"""
import math
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SKILL = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT.parents[2] / "Modding/HD1-LuaModdingSkill"
sys.path.insert(0, str(SKILL / "tools"))
from encyclopedia import texture  # noqa: E402

image = Image.new("RGBA", (16, 256))
for y in range(256):
    most = 76 + 134 * math.sin(math.pi * y / 255) ** .8
    image.paste((203, 213, 219, round(23 + (most - 23) * (0, .55, 1, 1, .55)[y % 5])), (0, y, 16, y + 1))
(ROOT / "res").mkdir(exist_ok=True)
(ROOT / "res/encyclopedia_lines.texture").write_bytes(texture(image))
