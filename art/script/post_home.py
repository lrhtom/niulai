# -*- coding: utf-8 -*-
"""
post_home.py —— 把「回家」那间屋的全景从 art/render/ 搬进游戏目录

    python art/script/post_home.py

    art/render/home/room.png        ->   2d/home/room.png
    art/render/home/_hotspots.json  ->   2d/home/hotspots.json

跟 `post_b1_pano.py` / `post_f5_rooms.py` 一个路子，只有一张图，所以更短。

## 为什么要搬，不直接让游戏读 art/

`art/` 是**源**，`2d/` 是**成品**（memory/art-asset-folders）。Godot 只导入
`2d/` 下的东西 —— 让游戏去 art/ 里翻，等于把 Blender 的中间产物、
预览图、blend 文件全打进包里。

## 顺手做的两件事

1. **转成 RGB 存一遍**：Cycles 出的图带一个全 255 的 alpha 通道，
   白白多出几 MB 的无用数据。房间背景不需要透明。
2. **核对尺寸**：必须是 2880x960。不是的话 `floor2_player.gd` 的限位会按错的
   尺寸算，表现是"转到头露出图外面的黑边"—— 而且**只在贴边时露**，
   平时测不出来。所以在这儿一次卡死。

## 改完图别忘了补一次导入

Godot 以游戏模式启动**不会**重新导入改过的资源，它吃 `.godot/imported/*.ctex`
那份缓存（memory/godot-verify-loop 第 1.5 条）。所以这一步跑完还要：

    & "D:\\destop\\Godot_v4.7.1-stable_win64.exe" --headless --path "D:\\godot\\project\\exp" --import
"""

import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(os.path.dirname(HERE))
SRC_DIR = os.path.join(PROJ, "art", "render", "home")
SRC = os.path.join(SRC_DIR, "room.png")
SRC_HS = os.path.join(SRC_DIR, "_hotspots.json")
DST_DIR = os.path.join(PROJ, "2d", "home")
DST = os.path.join(DST_DIR, "room.png")
DST_HS = os.path.join(DST_DIR, "hotspots.json")

WANT = (2880, 960)


def main():
    if not os.path.isfile(SRC):
        print("!! 没有 %s，先跑：" % SRC)
        print("   D:/blender.exe -b --python art/script/headless.py -- home")
        return 1
    os.makedirs(DST_DIR, exist_ok=True)

    try:
        from PIL import Image
    except ImportError:
        shutil.copy2(SRC, DST)
        print("(没有 PIL，只做复制，不核对尺寸也不去 alpha)")
        print("   -> %s" % DST)
        return 0

    im = Image.open(SRC)
    if im.size != WANT:
        print("!! room.png 是 %s，该是 %s —— 没搬。"
              "改了 build_home.PANO_W/H 的话这儿也要跟着改。" % (im.size, WANT))
        return 1
    im.convert("RGB").save(DST, optimize=True)
    print("home/room.png  %dx%d  %.1f MB -> %s"
          % (im.size[0], im.size[1], os.path.getsize(DST) / 1e6, DST))
    _hotspots()
    print("别忘了补导入：Godot --headless --path <proj> --import")
    return 0


def _hotspots():
    """热点坐标表。**必须跟图同一趟搬** —— 图改了坐标没改，
    按钮就浮在错的地方；而这种错在游戏里是"点了没反应"，
    比图错难查得多。所以两样一起走这一个脚本。"""
    if not os.path.isfile(SRC_HS):
        print("!! 没有 %s（build_home 是不是老版本？）" % SRC_HS)
        return
    import json
    d = json.load(open(SRC_HS, encoding="utf-8"))
    if list(d.get("pano", [])) != list(WANT):
        print("!! 热点表里的 pano 是 %s，跟图 %s 对不上，没搬"
              % (d.get("pano"), list(WANT)))
        return
    shutil.copy2(SRC_HS, DST_HS)
    print("home/hotspots.json  %s -> %s"
          % (", ".join(sorted(d.get("rects", {}))), DST_HS))


if __name__ == "__main__":
    sys.exit(main())
