# -*- coding: utf-8 -*-
"""
gen_boss_core.py —— agent 牛来核心的底图：从跳杀雪碧图里裁一帧全身站姿

    python art/script/gen_boss_core.py

用户令 2026-09-11：「牛来 agent 形象就是牛来乱码形象」「动态乱码」。
乱码是**着色器**做的（`2d/boss/glitch_niulai.gdshader`）：把这张图按格子采样，每一格画一个不停换的伪字形，
所以这张底图只负责两件事 —— 轮廓（alpha）和大致的颜色。分辨率不用高，但要有**留白**：
着色器会往轮廓外面"漏"碎块，贴图边上没留白的话碎块会被贴图边裁掉。

取 `2d/fx/jumpscare/niulai.png`（4x4 = 16 帧、单帧 1280x800）的**第 2 帧**（下标 1）：
第 1 帧太小（头顶到脚 586 px），第 3 帧起头已经顶出画幅。第 2 帧 395x712，全身、正面、双手垂着。
四周各留 `PAD` 像素，落成 `2d/boss/niulai_core.png`（RGBA 直 alpha，跟源一样）。

改了跳杀雪碧图就重跑一次。
"""

import os
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.abspath(os.path.join(HERE, "..", ".."))
SRC = os.path.join(PROJ, "2d", "fx", "jumpscare", "niulai.png")
DST = os.path.join(PROJ, "2d", "boss", "niulai_core.png")
COLS, ROWS = 4, 4
FRAME = 1
PAD = 48


def main():
    im = Image.open(SRC).convert("RGBA")
    fw, fh = im.width // COLS, im.height // ROWS
    c, r = FRAME % COLS, FRAME // COLS
    fr = im.crop((c * fw, r * fh, (c + 1) * fw, (r + 1) * fh))
    bb = fr.getbbox()
    if bb is None:
        raise SystemExit("帧 %d 是空的" % FRAME)
    x0, y0, x1, y1 = bb
    out = Image.new("RGBA", (x1 - x0 + PAD * 2, y1 - y0 + PAD * 2), (0, 0, 0, 0))
    out.paste(fr.crop(bb), (PAD, PAD))
    os.makedirs(os.path.dirname(DST), exist_ok=True)
    out.save(DST)
    print("[boss_core] 帧 %d bbox %s -> %s  %dx%d（含四周 %d 留白）"
          % (FRAME, bb, os.path.relpath(DST, PROJ), out.width, out.height, PAD))


if __name__ == "__main__":
    main()
