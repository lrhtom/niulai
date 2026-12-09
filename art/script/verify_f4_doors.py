# -*- coding: utf-8 -*-
"""
verify_f4_doors.py —— 把门按钮的位置画到全景上，肉眼确认它们真的落在门洞里

    python art/script/verify_f4_doors.py            出全部 21 张
    python art/script/verify_f4_doors.py rack2      只出点名的

    ->  art/plan/f4_doors/<rid>.png

## 为什么要这一道

`2d/f4/rooms.json` 里每扇门的 `px`/`py` 是渲染时**用射线投影算出来**的，
理论上一定对。但"理论上一定对"在这条管线里已经被打脸过两次：

  · 门被家具挡住 —— 坐标没错，可那个位置上看到的是一台机器（14 扇）
  · 门被接缝切开 —— 坐标没错，可它在图的最左边和最右边各半扇

两次都是**算得出来但画面上不成立**。所以最后这一道是纯像素的：
把按钮画在图上，人眼看一遍它是不是压在门洞上。

## 怎么读这张图

    琥珀方框    按钮会摆的位置（128 px，跟 f4_doors.SIZE 一致）
    青色十字    门心（射线打的那一点）
    红色竖线    全景的接缝（图的最左和最右其实是同一个地方）

方框压在黑门洞上 = 对。压在墙上、机器上、或者贴着红线 = 不对。
"""

import io
import json
import os
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(os.path.dirname(HERE))
META = os.path.join(PROJ, "2d", "f4", "rooms.json")
SRC = os.path.join(PROJ, "art", "render", "f4")
OUT = os.path.join(PROJ, "art", "plan", "f4_doors")
CJK = os.path.join(PROJ, "2d", "ui", "font", "cjk.ttf")

## 跟 code/floor4/f4_doors.gd 的 SIZE 一致。**那边改了这儿要跟着改** ——
## 不然这张验证图验的是另一个尺寸的按钮，等于没验。
BTN = 128
AMBER = (232, 168, 92)
CYAN = (150, 205, 210)
RED = (216, 62, 58)


def main(only=None):
    if not os.path.isfile(META):
        print("!! 没有 %s，先跑 export_f4_meta.py" % META)
        return 1
    meta = json.load(io.open(META, encoding="utf-8"))
    os.makedirs(OUT, exist_ok=True)
    fo = ImageFont.truetype(CJK, 26)
    n = 0
    for rid in meta["order"]:
        if only and rid not in only:
            continue
        p = os.path.join(SRC, rid + ".png")
        if not os.path.isfile(p):
            print("   跳过 %s（还没渲）" % rid)
            continue
        im = Image.open(p).convert("RGB")
        d = ImageDraw.Draw(im)
        w, h = im.size
        # 接缝
        for x in (1, w - 2):
            d.line([(x, 0), (x, h)], fill=RED, width=3)
        r = meta["rooms"][rid]
        for door in r["doors"]:
            x, y = door["px"], door["py"]
            d.rectangle([x - BTN / 2, y - BTN / 2, x + BTN / 2, y + BTN / 2],
                        outline=AMBER, width=3)
            d.line([(x - 18, y), (x + 18, y)], fill=CYAN, width=2)
            d.line([(x, y - 18), (x, y + 18)], fill=CYAN, width=2)
            lbl = "%s  %.1fm" % (door["to"], door["dist"])
            d.text((x - BTN / 2, y + BTN / 2 + 6), lbl, font=fo, fill=AMBER)
        d.text((16, 12), "%s  %s   朝向 %+.2f°  %d 扇门"
               % (rid, r["name_cn"], r["heading"], len(r["doors"])),
               font=fo, fill=CYAN)
        q = os.path.join(OUT, rid + ".png")
        im.save(q)
        n += 1
    print("-> %s   %d 张" % (OUT, n))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:] or None))
