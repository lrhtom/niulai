# -*- coding: utf-8 -*-
"""
post_b1_pano.py —— 把梦境那 15 张全景从 art/render/ 搬进游戏目录

    python art/script/post_b1_pano.py

    art/render/dream/<机位>.png   ->   2d/dream/room/<机位>.png

跟 `post_f5_rooms.py` 一字不差，只换了目录和名单来源（那边是
`floor5f_geom.ROOMS`，这边是 `build_cam.ORDER + build_vent.ORDER`）。

## 为什么要搬，不直接让游戏读 art/

`art/` 是**源**，`2d/` 是**成品**（memory/art-asset-folders）。Godot 只导入
`2d/` 下的东西 —— 让游戏去 art/ 里翻，等于把 Blender 的中间产物、
预览图、blend 文件全打进包里。

## 顺手做的两件事

1. **转成 RGB 存一遍**：Cycles 出的图带一个全 255 的 alpha 通道，
   15 张就是白白多出 15 x 3 MB 的无用数据。房间背景不需要透明。
2. **核对尺寸**：全部必须是 2880x960。有一张不是，`floor2_player` 的限位
   就会按错的尺寸算，表现是"转到头露出图外面的黑边"——
   而且**只在贴边时露**，平时测不出来。所以在这儿一次卡死。
"""

import io
import json
import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(os.path.dirname(HERE))
SRC = os.path.join(PROJ, "art", "render", "dream")
DST = os.path.join(PROJ, "2d", "dream", "room")

WANT = (2880, 960)

## 17 个机位。**不 import build_cam / build_vent** —— 那两个模块顶上就
## `import bpy`，项目 Python 里跑不起来。名单本来也就是这些固定名字。
##
## 后两个（16/17）是**梦里才有的**那两段顶部干管
## （用户令 2026-09-05，见 `build_vent.DREAM_VENTS`）——
## 监控系统仍然只有 15 路，这张名单是**梦**的名单，不是监控的。
ORDER = ["cam%02d_%s" % (i, s) for i, s in enumerate(
    ["stage", "dining", "party", "backstage", "kitchen", "west_hall",
     "west_corner", "east_hall", "east_corner", "storage", "arcade"], 1)] + [
    "cam12_vent_nw", "cam13_vent_ne", "cam14_vent_sw", "cam15_vent_se",
    "cam16_vent_n_stage", "cam17_vent_n_party"]


def main():
    if not os.path.isdir(SRC):
        print("!! 没有 %s，先跑：" % SRC)
        print("   D:/blender.exe -b --python art/script/headless.py -- b1pano")
        return 1
    os.makedirs(DST, exist_ok=True)

    try:
        from PIL import Image
    except ImportError:
        Image = None
        print("(没有 PIL，只做复制，不核对尺寸也不去 alpha)")

    ok, miss, bad = [], [], []
    for rid in ORDER:
        s = os.path.join(SRC, rid + ".png")
        if not os.path.isfile(s):
            miss.append(rid)
            continue
        d = os.path.join(DST, rid + ".png")
        if Image is None:
            shutil.copy2(s, d)
            ok.append(rid)
            continue
        im = Image.open(s)
        if im.size != WANT:
            bad.append("%s 是 %s，该是 %s" % (rid, im.size, WANT))
            continue
        im.convert("RGB").save(d, optimize=True)
        ok.append(rid)

    for b in bad:
        print("   !!", b)
    if miss:
        print("   还没渲的：%s" % " ".join(miss))
    print("-> %s   搬了 %d 张%s"
          % (DST, len(ok), ("，缺 %d 张" % len(miss)) if miss else "（全齐）"))
    with io.open(os.path.join(DST, "_index.json"), "w", encoding="utf-8") as f:
        json.dump(dict(size=list(WANT), rooms=ok, missing=miss), f,
                  ensure_ascii=False, indent=1)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
