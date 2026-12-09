# -*- coding: utf-8 -*-
"""
post_opinion.py —— 舆论结局的报纸：Blender 渲的透明底图 -> 游戏里用的那张 + 字的摆位

    python art/script/post_opinion.py
    art/render/opinion/newspaper.png + _tex/layout.json  ->  2d/ending/opinion/newspaper.png + layout.json

做两件事：
  1. 四周各加 PAD 像素的空边，按纸的 alpha 糊出一片**落地阴影**（往右下偏一点）垫在纸下面 ——
     报纸"啪"一下落到桌上那一刻要有个影子，不然像贴在屏幕上的。
  2. 报头 / 大标题 / 副标题三块留白，从页面像素换算到这张图的像素（正交拍的，平移就行，见 build_newspaper.py）。
"""
import json
import os

from PIL import Image, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.abspath(os.path.join(HERE, "..", ".."))
SRC = os.path.join(PROJ, "art", "render", "opinion", "newspaper.png")
LAY = os.path.join(PROJ, "art", "render", "opinion", "_tex", "layout.json")
DST = os.path.join(PROJ, "2d", "ending", "opinion")
PAD = 90
SHADOW_OFF = (22, 30)
SHADOW_BLUR = 26
SHADOW_A = 0.6


def main():
    os.makedirs(DST, exist_ok=True)
    im = Image.open(SRC).convert("RGBA")
    lay = json.load(open(LAY, encoding="utf-8"))
    pw, ph = lay["page"]
    rw, rh = im.size
    mx, my = (rw - pw) / 2.0, (rh - ph) / 2.0
    out = Image.new("RGBA", (rw + PAD * 2, rh + PAD * 2), (0, 0, 0, 0))
    a = im.split()[3]
    sh = Image.new("L", out.size, 0)
    sh.paste(a, (PAD + SHADOW_OFF[0], PAD + SHADOW_OFF[1]))
    sh = sh.filter(ImageFilter.GaussianBlur(SHADOW_BLUR)).point(lambda v: int(v * SHADOW_A))
    out.paste(Image.new("RGBA", out.size, (0, 0, 0, 255)), (0, 0), sh)
    out.alpha_composite(im, (PAD, PAD))
    out.save(os.path.join(DST, "newspaper.png"))
    res = {"size": list(out.size), "page": [PAD + mx, PAD + my, PAD + mx + pw, PAD + my + ph]}
    for k in ("mast", "head", "sub"):
        x0, y0, x1, y1 = lay[k]
        res[k] = [PAD + mx + x0, PAD + my + y0, PAD + mx + x1, PAD + my + y1]
    with open(os.path.join(DST, "layout.json"), "w", encoding="utf-8") as f:
        json.dump(res, f, indent=1)
    print("[post_opinion] ->", os.path.join(DST, "newspaper.png"), out.size)


if __name__ == "__main__":
    main()
