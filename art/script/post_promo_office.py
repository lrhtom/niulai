# -*- coding: utf-8 -*-
"""
post_promo_office.py —— 把升职恭喜页的两张底图搬进游戏

    python art/script/post_promo_office.py

    art/render/promo_office/staff.png    -> 2d/promotion/staff.png     （转正：2F 员工办公室）
    art/render/promo_office/manager.png  -> 2d/promotion/manager.png   （升经理：2F 经理办公室）

渲染在 `build_promo_office.py`。**art/ 是源、2d/ 是成品**（memory/art-asset-folders），
所以不直接渲进 2d/：以后重渲一张试构图，不会一不小心把游戏里正在用的那张盖掉。

尺寸不对就报错不搬：恭喜页按 2560x1600 铺满，一张 640x400 的预览图搬进去的话
画面糊成一片、而且不会有任何报错。
"""
import os
import shutil
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.abspath(os.path.join(HERE, "..", ".."))
SRC = os.path.join(PROJ, "art", "render", "promo_office")
DST = os.path.join(PROJ, "2d", "promotion")
WANT = (2560, 1600)


def main():
    os.makedirs(DST, exist_ok=True)
    bad = 0
    for kind in ("staff", "manager"):
        s = os.path.join(SRC, kind + ".png")
        if not os.path.isfile(s):
            print("[post_promo] !! 没有 %s —— 先跑 headless.py -- promooffice %s" % (s, kind))
            bad += 1
            continue
        size = Image.open(s).size
        if size != WANT:
            print("[post_promo] !! %s 是 %dx%d，不是 %dx%d（搬成预览图了？）" % (s, size[0], size[1], *WANT))
            bad += 1
            continue
        d = os.path.join(DST, kind + ".png")
        shutil.copyfile(s, d)
        print("[post_promo] %s -> %s  %.0f KB" % (kind, d, os.path.getsize(d) / 1024.0))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
