"""Splits art/bot-icon.png (white line-art robot, black outlines) into colourable layers.
Each layer is a white mask with alpha; the widget tints them in code.
usage: uv run --with pillow --with numpy --with scipy python tools/cut_bot.py art/bot-icon.png Sources/AgentWidget/Icons"""
import sys
import numpy as np
from PIL import Image, ImageFilter
from scipy import ndimage

src, out = sys.argv[1], sys.argv[2]
a = np.asarray(Image.open(src).convert("RGBA")).astype(float)
alpha = a[..., 3] / 255
lum = a[..., :3].mean(-1)
white = (lum > 128) & (alpha > 0.5)
lab, n = ndimage.label(white)
sizes = ndimage.sum(white, lab, range(1, n + 1))

def comp_at(x, y):
    return lab[y, x]

parts = {   # a point inside each white region of the 1254px original
    "shell": [(600, 520), (600, 1120), (860, 470), (850, 350)],   # upper shell, chin, antenna base, stalk
    "screen": [(615, 640)],
    "eyes": [(450, 810), (790, 810)],
    "accent": [(965, 220), (615, 440)],                            # antenna ball, top hatch
    "ears": [(205, 830), (1030, 830)],                             # outer ear rings
    "earcaps": [(130, 830), (1110, 830)],                          # inner ear caps
}
masks = {}
for k, pts in parts.items():
    m = np.zeros_like(white)
    for x, y in pts:
        c = comp_at(x, y)
        assert c, (k, x, y)
        m |= lab == c
    masks[k] = m
# anything white not claimed (e.g. holes in the "00") goes to the shell
claimed = np.zeros_like(white)
for m in masks.values(): claimed |= m
masks["shell"] |= white & ~claimed
line = (lum <= 128) & (alpha > 0.02)

# square canvas around the drawing, bottom-aligned
ys, xs = np.where(alpha > 0.1)
x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
side = max(x1 - x0, y1 - y0) + 8
def place(m, soft):
    crop = m[y0:y1, x0:x1].astype(float) * soft[y0:y1, x0:x1]
    sq = np.zeros((side, side))
    ox = (side - (x1 - x0)) // 2; oy = side - (y1 - y0) - 4
    sq[oy:oy + crop.shape[0], ox:ox + crop.shape[1]] = crop
    im = Image.fromarray((sq * 255).astype(np.uint8)).resize((256, 256), Image.LANCZOS)
    rgba = Image.new("RGBA", im.size, (255, 255, 255, 0)); rgba.putalpha(im)
    return rgba
for k, m in masks.items():
    m = ndimage.binary_dilation(m, iterations=6)          # tuck colour under the outline
    place(m, np.ones_like(alpha)).save(f"{out}/bot-{k}.png")
place(line, alpha).save(f"{out}/bot-line.png")
print("bbox", x0, x1, y0, y1, "side", side)
