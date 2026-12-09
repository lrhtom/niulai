# -*- coding: utf-8 -*-
"""
post_f5_rooms.py —— 把 5F 的全景从 art/render/ 搬进游戏目录

    python art/script/post_f5_rooms.py

    art/render/f5/<rid>.png   ->   2d/f5/room/<rid>.png

跟 `post_f4_rooms.py` 一字不差，只换了楼层。**在 2026-09-05 之前这一步
是手敲 copy 干的** —— 于是"渲完了但游戏里还是旧图"这种事全靠记性防，
而且转 RGB 和尺寸核对两件事一次都没做过。补成脚本。

## 为什么要搬，不直接让游戏读 art/

`art/` 是**源**，`2d/` 是**成品**（memory/art-asset-folders）。Godot 只导入
`2d/` 下的东西 —— 让游戏去 art/ 里翻，等于把 Blender 的中间产物、
预览图、blend 文件全打进包里。

## 顺手做的两件事

1. **转成 RGB 存一遍**：Cycles 出的图带一个全 255 的 alpha 通道，
   21 张就是白白多出 21 x 2.7 MB 的无用数据。房间背景不需要透明。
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
SRC = os.path.join(PROJ, "art", "render", "f5")
DST = os.path.join(PROJ, "2d", "f5", "room")

WANT = (2880, 960)


def main():
    sys.path.insert(0, HERE)
    import floor5f_geom as G

    if not os.path.isdir(SRC):
        print("!! 没有 %s，先跑：" % SRC)
        print("   D:/blender.exe -b --python art/script/headless.py -- f5")
        return 1
    os.makedirs(DST, exist_ok=True)

    try:
        from PIL import Image
    except ImportError:
        Image = None
        print("(没有 PIL，只做复制，不核对尺寸也不去 alpha)")

    ok, miss, bad = [], [], []
    for rid in G.ROOMS:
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
