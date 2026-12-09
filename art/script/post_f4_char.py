# -*- coding: utf-8 -*-
"""
post_f4_char.py —— 把豹拉那一堆抠图拼成雪碧图

    python art/script/post_f4_char.py

    art/render/f4_baozi/<clip>_y<朝向>_<帧>.png   ->  2d/f4/baozi_<clip>.png
                                                  +   2d/f4/baozi.json

## 排法：**一行一个朝向，一列一帧**

Godot 的 `Sprite2D` 靠 `hframes`/`vframes` 分格，`frame = 行 * hframes + 列`。
排成"行 = 朝向、列 = 帧"之后，切帧只动列（`frame % hframes`），
换朝向只动行 —— 两件事互不干扰，而且**同一朝向的一整段动画在内存里是连着的**。

反过来排（行 = 帧）也能跑，但每换一帧就要跨一整行，
读代码的人得每次现算一遍下标。

## 为什么不做成一张总表

三段动画的帧数不一样（idle/walk 6 帧，shock 4 帧）。硬塞进一张表要按最长的
补空格，shock 那两列就是白占显存。分成三张，各是各的尺寸。

## 边缘

Cycles 的透明抠图边缘是**预乘过**的直接输出，直接进 Godot 会有一圈黑边
（半透明像素的 RGB 被 alpha 乘暗了）。这里把 alpha>0 的像素做一次
**反预乘**再存，Godot 用普通的 alpha 混合就干净了。
"""

import io
import json
import os
import re
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(os.path.dirname(HERE))
SRC = os.path.join(PROJ, "art", "render", "f4_baozi")
OUT_DIR = os.path.join(PROJ, "2d", "f4")
META = os.path.join(OUT_DIR, "baozi.json")

PAT = re.compile(r"^(?P<clip>[a-z]+)_y(?P<yaw>\d{3})_(?P<fr>\d{2})\.png$")


def unpremult(im):
    """反预乘。Cycles 的透明输出是预乘的，直接混合会有一圈黑边。"""
    im = im.convert("RGBA")
    px = im.load()
    w, h = im.size
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if 0 < a < 255:
                f = 255.0 / a
                px[x, y] = (min(255, int(r * f)), min(255, int(g * f)),
                            min(255, int(b * f)), a)
    return im


def main():
    if not os.path.isdir(SRC):
        print("!! 没有 %s，先跑：" % SRC)
        print("   D:/blender.exe -b --python art/script/headless.py -- f4char")
        return 1
    mp = os.path.join(SRC, "_meta.json")
    if not os.path.isfile(mp):
        print("!! 没有 %s（渲染时应该一起写出来的）" % mp)
        return 1
    meta = json.load(io.open(mp, encoding="utf-8"))

    found = {}
    for fn in sorted(os.listdir(SRC)):
        m = PAT.match(fn)
        if m:
            found.setdefault(m.group("clip"), []).append(
                (int(m.group("yaw")), int(m.group("fr")), fn))

    os.makedirs(OUT_DIR, exist_ok=True)
    out = dict(pano_ppd=meta.get("pano_ppd", 8.0), clips={})
    for clip, items in sorted(found.items()):
        info = meta["clips"].get(clip)
        if info is None:
            print("!! %s 没有元数据，跳过" % clip)
            continue
        yaws, nfr = info["yaws"], info["frames"]
        cw, ch = info["cell"]
        sheet = Image.new("RGBA", (cw * nfr, ch * len(yaws)), (0, 0, 0, 0))
        got = 0
        for yaw, fr, fn in items:
            if yaw not in yaws or fr >= nfr:
                continue
            im = unpremult(Image.open(os.path.join(SRC, fn)))
            if im.size != (cw, ch):
                print("!! %s 尺寸 %s 跟元数据 %s 对不上" % (fn, im.size, (cw, ch)))
                continue
            sheet.paste(im, (fr * cw, yaws.index(yaw) * ch))
            got += 1
        want = len(yaws) * nfr
        if got != want:
            print("!! %s 只拼到 %d/%d 格 —— 缺的格子是透明的，跑起来会闪"
                  % (clip, got, want))
        p = os.path.join(OUT_DIR, "baozi_%s.png" % clip)
        sheet.save(p)
        # 非空包围盒：摆位和碰撞都按这个算，别按整格
        bb = sheet.getbbox()
        out["clips"][clip] = dict(
            png="res://2d/f4/baozi_%s.png" % clip,
            hframes=nfr, vframes=len(yaws), yaws=yaws,
            cell=[cw, ch], anchor=info["anchor"], vfov=info["vfov"],
            dist=info["dist"], sheet=[sheet.width, sheet.height],
            bbox=list(bb) if bb else None)
        print("-> %s  %dx%d（%d 帧 x %d 朝向，格 %dx%d）"
              % (p, sheet.width, sheet.height, nfr, len(yaws), cw, ch))

    with io.open(META, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=1)
    print("-> %s" % META)
    return 0


if __name__ == "__main__":
    sys.exit(main())
